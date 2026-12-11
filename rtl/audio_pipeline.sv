`timescale 1ns / 1ps

// Connects the microphone, PCM decimator, programmable FIR and PWM output.
// MODE is a stackable mask: bit 0 FIR, bit 1 Robot, bit 2 Echo. The clean/LMS
// controls are separate. Every accepted sample still advances FIR history.
// PCM arrives every 6,250 clocks at 16 kHz or every 2,500 clocks at 40 kHz. An
// unexpected arrival while enabled and busy increments the deadline counter.
module audio_pipeline #(
    parameter int DATA_W          = 16,    // Signed PCM word width
    parameter int PWM_W           = 10,    // PWM counter width
    parameter int MIC_HALF_CYCLES = 25,    // System clocks per microphone half-period
    parameter int MIC_STARTUP_BITS = 40000, // Discarded microphone periods after reset
    parameter int BITS_PER_SAMPLE = 125,   // Valid microphone bits per PCM word
    parameter int FIR_TAPS        = 16,    // Total FIR taps
    parameter int FIR_PES         = 4,     // Number of physically instantiated PEs
    parameter int COEFF_W         = 16,    // Coefficient word width
    parameter int COEFF_FRAC      = 15,    // Fractional bits in each coefficient
    parameter logic signed [COEFF_W-1:0] RESET_COEFF = 2048, // Default tap weight
    parameter bit USE_URBANA_CIC = (DATA_W == 16 && BITS_PER_SAMPLE == 125),
    parameter bit DDR_CLIPS = 0,
    parameter bit ENABLE_CLIP_LIBRARY = 0, // Opt in only on the fully integrated live design
    parameter bit ENABLE_SPEECH_CLEANUP = 0, // Opt in to the shared live/replay conditioner
    parameter bit URBANA_HEADPHONE_OUTPUT = 0, // Center PCM and apply safe listening gain
    parameter bit ENABLE_SPECTRUM = 0, // Analyze accepted FIR input PCM in the background
    parameter bit ENABLE_LMS_DEMO = 0 // Opt in to a synthetic DDR3 noise reference
)(
    input logic clk,       // Shared system clock (100 MHz on Urbana)
    input logic rst,       // Synchronous active-high reset
    input logic mic_data,  // Physical microphone data input
    output wire mic_clk,   // Physical microphone clock output
    output wire pwm_out,   // Mono PWM for either or both audio channels

    input logic enable,         // Starts new FIR jobs when high; low drains and silences playback.
    input logic [2:0] mode,     // Stack mask: bit 0=FIR, bit 1=Robot, bit 2=Echo
    input logic [7:0] volume,   // 0=silent, 255=unity, intermediate values scale by volume/256
    input logic [2:0] playback_speed, // 0..6 select 0.50x..2.00x clip source stepping; 2=1.00x
    input logic mute,           // Send zero PCM for a sample accepted while mute is high
    input logic compress_enable, // Optional peak-envelope compression after the selected effects.
    input logic reverb_enable,   // Optional Schroeder tail after the selected effects.
    input logic clean_enable,   // Enable optional cleanup before Normal/FIR selection
    input logic noise_inject_enable, // Demo-only deterministic noise source, reset off
    input logic lms_cancel_enable,   // LMS cancellation request, reset off
    input logic coeff_we,       // FIR write strobe, accepted only while disabled and idle
    input logic [((FIR_TAPS > 1) ? $clog2(FIR_TAPS) : 1)-1:0] coeff_addr, // Tap index
    input logic signed [COEFF_W-1:0] coeff_data, // Encoded FIR coefficient
    input logic [1:0] clip_slot,
    input logic clip_record_toggle, clip_play_command, clip_delete_command,
    output logic [2:0] clip_occupied,
    output logic clip_recording, clip_playing, clip_library_full,
    output logic [1:0] clip_active_slot,
    output logic [16:0] clip_sample_count,
    output logic [9:0] clip_duration_hundredths,
    output logic [29:0] clip_durations,

    input logic memory_ready,
    output wire request_valid, request_write,
    output wire [26:0] request_address,
    output wire [63:0] request_data,
    input logic request_ready, response_valid, response_error,
    input logic [63:0] response_data,

    output wire signed [DATA_W-1:0] pcm_in,  // Latest raw microphone PCM for graphics
    output wire pcm_in_valid,               // One-clock pulse for each new raw sample
    output logic signed [DATA_W-1:0] pcm_out, // Selected, volume-adjusted PCM sent to PWM
    output logic pcm_out_valid,              // One-clock pulse when pcm_out is published
    output wire fir_busy,                   // FIR is processing an accepted sample
    output wire overrun,                   // Sticky until reset if a PCM sample was missed
    output logic [31:0] deadline_misses    // Saturating missed-sample count
);
    wire pdm_bit, pdm_valid; // Captured microphone data and one-clock capture strobe
    wire signed [DATA_W-1:0] live_pcm, source_pcm;
    wire live_pcm_valid, source_pcm_valid;
    wire source_is_clip, source_clip_start;
    wire signed [DATA_W-1:0] frontend_pcm;
    wire frontend_valid, frontend_is_clip, frontend_clip_start;
    localparam bit LMS_ENABLED = ENABLE_LMS_DEMO && DDR_CLIPS && DATA_W == 16 && COEFF_W == 16;
    wire signed [15:0] lms_noisy, lms_reference, lms_residual;
    wire lms_ready, lms_valid, lms_miss;
    wire lms_path_requested = LMS_ENABLED && noise_inject_enable && lms_cancel_enable;
    wire lms_input_valid = lms_path_requested && source_pcm_valid;
    wire signed [DATA_W-1:0] fir_sample; // Filtered PCM before volume adjustment
    wire signed [DATA_W-1:0] conditioned_pcm; // Optional cleanup result; raw source is displayed/recorded
    wire conditioned_valid; // Cleanup latency-aligned sample strobe
    logic [3:0] clip_kind_delay, clip_start_delay;
    wire conditioned_is_clip, conditioned_clip_start;
    wire core_busy;                    // FIR core still computing
    wire fir_valid;                     // FIR completion for the saved input sample
    wire signed [DATA_W-1:0] robot_sample, echo_sample;
    wire robot_valid, echo_valid;

    logic signed [DATA_W-1:0] saved_sample; // Clean/LMS-conditioned dry PCM for this transaction
    logic [2:0] saved_mode;                // Stack mask captured with the in-flight PCM sample
    logic saved_is_clip, saved_clip_start; // Source metadata captured with that exact PCM word
    logic saved_echo_restart, echo_restart_pending, echo_selection_q;
    wire echo_selection_now = enable && mode[2];
    wire echo_selection_changed = echo_selection_now != echo_selection_q;
    logic transaction_pending;             // Owns one sample until its last selected effect finishes
    logic previous_echo_mode, previous_echo_source_clip;
    logic [7:0] saved_volume;              // Held gain for the in-flight sample
    logic was_enabled;                    // Detect a disable edge even between PCM samples.
    logic playback_silent;              // Mute state aligned with pcm_out_valid
    logic saved_mute;                      // Held mute for the in-flight sample
    logic signed [DATA_W-1:0] fir_selected_sample;
    wire signed [DATA_W-1:0] robot_bypass_sample;
    wire robot_bypass_valid;
    wire signed [DATA_W-1:0] after_robot_sample;
    wire after_robot_valid;
    logic signed [DATA_W-1:0] selected_sample; // Final selected echo or no-echo amplitude
    wire selected_valid;
    logic saved_compress, keep_result; // Snapshot compression and discard output after disable.
    logic saved_reverb;
    wire signed [DATA_W-1:0] reverb_sample, post_reverb_sample;
    wire reverb_valid, post_reverb_valid, reverb_busy, reverb_mac_valid, reverb_mac_ready, reverb_mac_done;
    wire signed [15:0] reverb_mac_sample;
    wire signed [17:0] reverb_mac_coefficient;
    wire capture_request, capture_ready, capture_done;
    wire signed [15:0] capture_samples [0:FIR_PES-1];
    wire signed [17:0] capture_coeffs [0:FIR_PES-1];
    wire signed [41:0] capture_seed, io_result;
    wire gain_request, gain_ready, gain_done, gain_valid;
    wire signed [DATA_W-1:0] gain_sample, gained_pcm;
    wire signed [15:0] gain_coeff;

    assign fir_busy = core_busy || transaction_pending || reverb_busy;
    assign overrun = (deadline_misses != 0);
    wire accept_sample = conditioned_valid && enable && !fir_busy;
    assign fir_selected_sample = saved_mode[0] ? fir_sample : saved_sample;
    assign after_robot_sample = robot_valid ? robot_sample : robot_bypass_sample;
    assign after_robot_valid = robot_valid || robot_bypass_valid;
    assign robot_bypass_sample = fir_selected_sample;
    assign robot_bypass_valid = fir_valid && !saved_mode[1];
    assign selected_sample = saved_mode[2] ? echo_sample : after_robot_sample;
    assign selected_valid = saved_mode[2] ? echo_valid : after_robot_valid;

    // Reverb follows the selected FIR/Robot/Echo signal and precedes the
    // compression/volume/mute stage. Its delay RAM is cleared on bypass.
    assign post_reverb_sample = saved_reverb ? reverb_sample : selected_sample;
    assign post_reverb_valid = saved_reverb ? reverb_valid : selected_valid;
    if (DATA_W == 16) begin : g_reverb
        schroeder_reverb #(.RATE_40K(DDR_CLIPS), .COEFF_W(18), .ACC_W(42)) reverb (
            .clk(clk), .rst(rst), .clear(!enable || !saved_reverb),
            .sample_valid(selected_valid && saved_reverb && keep_result && enable),
            .sample_in(selected_sample), .sample_out(reverb_sample), .output_valid(reverb_valid),
            .busy(reverb_busy), .mac_valid(reverb_mac_valid), .mac_ready(reverb_mac_ready),
            .mac_done(reverb_mac_done), .mac_sample(reverb_mac_sample),
            .mac_coefficient(reverb_mac_coefficient), .mac_result(io_result)
        );
    end else begin : g_no_reverb
        assign reverb_sample = selected_sample;
        assign reverb_valid = 1'b0;
        assign reverb_busy = 1'b0;
        assign reverb_mac_valid = 1'b0;
        assign reverb_mac_sample = '0;
        assign reverb_mac_coefficient = '0;
    end
    audio_output_gain #(.DATA_W(DATA_W), .COEFF_W(16), .ACC_W(42),
                        .RELEASE_SHIFT(DDR_CLIPS ? 11 : 10)) output_gain (
        .clk(clk), .rst(rst), .sample_valid(post_reverb_valid && keep_result && enable),
        .compress(saved_compress), .clear_envelope(!enable), .mute(saved_mute),
        .sample_in(post_reverb_sample), .volume(saved_volume), .busy(),
        .output_valid(gain_valid), .sample_out(gained_pcm),
        .mac_valid(gain_request), .mac_ready(gain_ready), .mac_done(gain_done),
        .mac_sample(gain_sample), .mac_coefficient(gain_coeff), .mac_result(io_result)
    );

    pdm_capture #(
        .HALF_PERIOD_CYCLES(MIC_HALF_CYCLES), .STARTUP_BITS(MIC_STARTUP_BITS)
    ) capture (
        .clk(clk), .rst(rst), .mic_data(mic_data), .mic_clk(mic_clk),
        .pdm_bit(pdm_bit), .pdm_valid(pdm_valid)
    );

    if (USE_URBANA_CIC && DATA_W == 16 && BITS_PER_SAMPLE == 125) begin : g_urbana_cic
        pdm_decimator_two_stage #(.OUTPUT_DECIMATION(DDR_CLIPS ? 2 : 5),
                                  .NUM_PE(FIR_PES), .EXTERNAL_ARRAY(1)) decimator (
            .clk(clk), .rst(rst), .pdm_bit(pdm_bit), .pdm_valid(pdm_valid),
            .sample(live_pcm), .sample_valid(live_pcm_valid),
            .mac_valid(capture_request), .mac_ready(capture_ready), .mac_done(capture_done),
            .mac_samples(capture_samples), .mac_coefficients(capture_coeffs),
            .mac_initial_sum(capture_seed), .mac_result(io_result)
        );
    end else begin : g_boxcar
        assign capture_request = 1'b0;
        assign capture_seed = '0;
        for (genvar i = 0; i < FIR_PES; i++) begin : unused_capture
            assign capture_samples[i] = '0;
            assign capture_coeffs[i] = '0;
        end
        pdm_decimator #(.DATA_W(DATA_W), .BITS_PER_SAMPLE(BITS_PER_SAMPLE)) decimator (
            .clk(clk), .rst(rst), .pdm_bit(pdm_bit), .pdm_valid(pdm_valid),
            .sample_out(live_pcm), .sample_valid(live_pcm_valid)
        );
    end

    if (DDR_CLIPS) begin : g_ddr_clips
        wire [7:0] active_seconds;
        wire storage_error;
        ddr_clip_library clips (
            .clk(clk), .reset(rst), .memory_ready(memory_ready), .selected_slot(clip_slot),
            .playback_speed(playback_speed),
            .record_toggle(clip_record_toggle), .play_command(clip_play_command),
            .delete_command(clip_delete_command), .live_sample(live_pcm),
            .live_valid(live_pcm_valid), .source_sample(source_pcm),
            .source_valid(source_pcm_valid), .source_is_clip(source_is_clip),
            .source_clip_start(source_clip_start), .occupied(clip_occupied),
            .recording(clip_recording), .playing(clip_playing), .library_full(clip_library_full),
            .active_slot(clip_active_slot), .sample_count(clip_sample_count),
            .slot_durations(clip_durations), .active_seconds(active_seconds),
            .storage_error(storage_error),
            .request_valid(request_valid),
            .request_write(request_write), .request_address(request_address),
            .request_data(request_data), .request_ready(request_ready),
            .response_valid(response_valid), .response_error(response_error),
            .response_data(response_data)
        );
        assign clip_duration_hundredths = {memory_ready, storage_error, active_seconds};
    end else if (ENABLE_CLIP_LIBRARY && DATA_W == 16 && BITS_PER_SAMPLE == 125) begin : g_clip_library
        audio_clip_library clips (
            .clk(clk), .reset(rst), .selected_slot(clip_slot),
            .playback_speed(playback_speed),
            .record_toggle(clip_record_toggle), .play_command(clip_play_command),
            .delete_command(clip_delete_command), .live_sample(live_pcm),
            .live_valid(live_pcm_valid), .source_sample(source_pcm),
            .source_valid(source_pcm_valid), .occupied(clip_occupied),
            .source_is_clip(source_is_clip), .source_clip_start(source_clip_start),
            .recording(clip_recording), .playing(clip_playing), .library_full(clip_library_full),
            .active_slot(clip_active_slot), .sample_count(clip_sample_count),
            .duration_hundredths(clip_duration_hundredths), .slot_durations(clip_durations)
        );
    end else begin : g_live_source_only
        assign source_pcm = live_pcm;
        assign source_pcm_valid = live_pcm_valid;
        assign source_is_clip = 1'b0;
        assign source_clip_start = 1'b0;
        assign clip_occupied = '0;
        assign clip_recording = 1'b0;
        assign clip_playing = 1'b0;
        assign clip_library_full = 1'b0;
        assign clip_active_slot = '0;
        assign clip_sample_count = '0;
        assign clip_duration_hundredths = '0;
        assign clip_durations = '0;
    end
    if (!DDR_CLIPS) begin : g_no_ddr
        assign request_valid = 0;
        assign request_write = 0;
        assign request_address = '0;
        assign request_data = '0;
    end
    assign pcm_in_valid = source_pcm_valid;
    if (LMS_ENABLED) begin : g_lms_demo
        logic [15:0] noise_lfsr;
        logic signed [15:0] delayed_noise_q;
        logic signed [15:0] bypass_sample_q;
        logic bypass_valid_q, bypass_is_clip_q, bypass_clip_start_q;
        logic lms_is_clip_q, lms_clip_start_q;
        wire signed [15:0] noise_sample = noise_lfsr[0] ? 16'sd8192 : -16'sd8192;
        wire signed [16:0] reference_mix = $signed(source_pcm) +
                                          (noise_inject_enable ? ($signed(delayed_noise_q) >>> 1) : 17'sd0);
        assign lms_reference = noise_sample;
        assign lms_noisy = (reference_mix > 17'sd32767) ? 16'sh7fff :
                           (reference_mix < -17'sd32768) ? 16'sh8000 : reference_mix[15:0];

        // Advance the deterministic reference for every valid PCM input, even
        // while noise or LMS is bypassed, so toggling A/B does not pause it.
        always_ff @(posedge clk) begin
            if (rst) begin
                noise_lfsr <= 16'hc7f1;
                delayed_noise_q <= '0;
            end else if (source_pcm_valid) begin
                noise_lfsr <= {noise_lfsr[14:0],
                    noise_lfsr[15] ^ noise_lfsr[13] ^ noise_lfsr[12] ^ noise_lfsr[10]};
                delayed_noise_q <= noise_sample;
            end
        end

        // Either accept the pair into LMS, or publish the injected/bypass PCM
        // one cycle later. The pending LMS result retains its input tags if a
        // control toggle occurs while the MAC work is in flight.
        always_ff @(posedge clk) begin
            if (rst) begin
                bypass_sample_q <= '0;
                bypass_valid_q <= 1'b0;
                bypass_is_clip_q <= 1'b0;
                bypass_clip_start_q <= 1'b0;
                lms_is_clip_q <= 1'b0;
                lms_clip_start_q <= 1'b0;
            end else begin
                bypass_valid_q <= 1'b0;
                if (source_pcm_valid) begin
                    if (lms_path_requested && lms_ready) begin
                        lms_is_clip_q <= source_is_clip;
                        lms_clip_start_q <= source_clip_start;
                    end else begin
                        bypass_sample_q <= lms_noisy;
                        bypass_valid_q <= 1'b1;
                        bypass_is_clip_q <= source_is_clip;
                        bypass_clip_start_q <= source_clip_start;
                    end
                end
            end
        end

        assign pcm_in = lms_noisy; // HDMI input trace shows optional injected noise.
        assign frontend_pcm = lms_valid ? lms_residual : bypass_sample_q;
        assign frontend_valid = lms_valid || bypass_valid_q;
        assign frontend_is_clip = lms_valid ? lms_is_clip_q : bypass_is_clip_q;
        assign frontend_clip_start = lms_valid ? lms_clip_start_q : bypass_clip_start_q;
        assign lms_miss = (lms_input_valid && !lms_ready) || (lms_valid && bypass_valid_q);
    end else begin : g_no_lms
        assign pcm_in = source_pcm;
        assign frontend_pcm = source_pcm;
        assign frontend_valid = source_pcm_valid;
        assign frontend_is_clip = source_is_clip;
        assign frontend_clip_start = source_clip_start;
        assign lms_noisy = '0;
        assign lms_reference = '0;
        assign lms_miss = 1'b0;
    end

    if (ENABLE_SPEECH_CLEANUP && DATA_W == 16) begin : g_speech_cleanup
        audio_speech_cleanup #(.DC_SHIFT(DDR_CLIPS ? 6 : 5)) cleanup (
            .clk(clk), .rst(rst), .clean_enable(clean_enable),
            .sample_in(frontend_pcm), .sample_valid(frontend_valid),
            .sample_out(conditioned_pcm), .output_valid(conditioned_valid)
        );
    end else begin : g_no_speech_cleanup
        assign conditioned_pcm = frontend_pcm;
        assign conditioned_valid = frontend_valid;
    end

    // Carry the replay/source markers through the same three cycles as Clean.
    // A tag is acted on only with conditioned_valid, so idle clocks are harmless.
    always_ff @(posedge clk) begin
        if (rst) begin
            clip_kind_delay <= '0;
            clip_start_delay <= '0;
        end else begin
            clip_kind_delay <= {clip_kind_delay[2:0], frontend_is_clip};
            clip_start_delay <= {clip_start_delay[2:0], frontend_clip_start};
        end
    end
    assign conditioned_is_clip = (ENABLE_SPEECH_CLEANUP && DATA_W == 16) ? clip_kind_delay[3] : frontend_is_clip;
    assign conditioned_clip_start = (ENABLE_SPEECH_CLEANUP && DATA_W == 16) ? clip_start_delay[3] : frontend_clip_start;

    robot_effect #(.DATA_W(DATA_W),
                   .HALF_PERIOD_SAMPLES(DDR_CLIPS ? 200 : 80),
                   .DC_SHIFT(DDR_CLIPS ? 7 : 6)) robot (
        .clk(clk), .rst(rst), .sample_in(fir_selected_sample),
        .sample_valid(fir_valid && saved_mode[1]),
        .sample_out(robot_sample), .output_valid(robot_valid)
    );

    // Echo state is retained only across consecutive Echo samples from one
    // source. Re-entry, live/replay changes, and each replay start clear its
    // validity bookkeeping; the RAM itself is not reset.
    wire echo_sample_valid = after_robot_valid && saved_mode[2];
    wire echo_clear = echo_sample_valid &&
        (!previous_echo_mode || saved_echo_restart ||
         (saved_is_clip != previous_echo_source_clip) || saved_clip_start);
    always_ff @(posedge clk) begin
        if (rst) begin
            previous_echo_mode <= 1'b0;
            previous_echo_source_clip <= 1'b0;
            echo_restart_pending <= 1'b0;
            echo_selection_q <= 1'b0;
        end else begin
            // Keep a restart request until the next accepted Echo sample. An
            // already-accepted transaction keeps the settings/tags it captured.
            echo_selection_q <= echo_selection_now;
            if (echo_selection_changed) echo_restart_pending <= 1'b1;
            if (accept_sample && mode[2]) echo_restart_pending <= 1'b0;
            if (after_robot_valid) begin
                previous_echo_mode <= saved_mode[2];
                if (saved_mode[2]) begin
                    previous_echo_source_clip <= saved_is_clip;
                end
            end
        end
    end
    echo_effect #(.DATA_W(DATA_W),
                  .BUFFER_DEPTH(DDR_CLIPS ? 16384 : 4096),
                  .DELAY_SAMPLES(DDR_CLIPS ? 10000 : 4000)) echo (
        .clk(clk), .rst(rst), .clear_history(echo_clear),
        .sample_in(after_robot_sample), .sample_valid(echo_sample_valid),
        .sample_out(echo_sample), .output_valid(echo_valid)
    );

    fir_top #(
        .NUM_TAPS(FIR_TAPS), .NUM_PE(FIR_PES), .DATA_W(DATA_W),
        .COEFF_W(COEFF_W), .COEFF_FRAC(COEFF_FRAC), .RESET_COEFF(RESET_COEFF),
        .ENABLE_SPECTRUM(ENABLE_SPECTRUM), .ENABLE_LMS(LMS_ENABLED), .ENABLE_IO_CLIENTS(1)
    ) fir (
        .clk(clk), .reset(rst), .sample_in(conditioned_pcm), .sample_valid(accept_sample),
        .coeff_we(coeff_we && !enable && !fir_busy), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .sample_out(fir_sample), .output_valid(fir_valid), .busy(core_busy),
        .lms_noisy_sample(lms_noisy), .lms_reference_sample(lms_reference),
        .lms_sample_valid(lms_input_valid),
        .lms_adapt_enable(enable && noise_inject_enable && lms_cancel_enable),
        .lms_sample_ready(lms_ready), .lms_cleaned_sample(lms_residual), .lms_output_valid(lms_valid),
        .capture_request(capture_request), .capture_ready(capture_ready), .capture_done(capture_done),
        .capture_samples(capture_samples), .capture_coeffs(capture_coeffs), .capture_seed(capture_seed),
        .gain_request(gain_request), .gain_ready(gain_ready), .gain_done(gain_done),
        .gain_sample(gain_sample), .gain_coeff(gain_coeff), .io_result(io_result),
        .reverb_request(reverb_mac_valid), .reverb_reserved(reverb_busy),
        .reverb_sample(reverb_mac_sample), .reverb_coefficient(reverb_mac_coefficient),
        .reverb_ready(reverb_mac_ready), .reverb_done(reverb_mac_done)
    );

    wire signed [DATA_W-1:0] playback_sample;
    if (URBANA_HEADPHONE_OUTPUT && DATA_W == 16) begin : g_headphone_output
        // Preserve raw and processed PCM for the graphics and meter outputs.
        urbana_headphone_level headphone_level (
            .clk(clk), .rst(rst), .silence(playback_silent),
            .pcm_in(pcm_out), .pcm_valid(pcm_out_valid), .headphone_pcm(playback_sample)
        );
    end else begin : g_direct_pwm
        assign playback_sample = pcm_out;
    end

    audio_pwm #(
        .DATA_W(DATA_W), .PWM_W(PWM_W), .FRACTIONAL_DUTY(URBANA_HEADPHONE_OUTPUT)
    ) playback (
        .clk(clk), .rst(rst), .sample_in(playback_sample),
        .sample_valid(pcm_out_valid), .pwm_out(pwm_out)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            saved_sample  <= '0;
            saved_mode    <= 3'd0;
            saved_is_clip <= 1'b0;
            saved_clip_start <= 1'b0;
            saved_echo_restart <= 1'b0;
            transaction_pending <= 1'b0;
            saved_volume  <= '0;
            saved_mute    <= 1'b0;
            saved_compress <= 1'b0;
            saved_reverb <= 1'b0;
            keep_result <= 1'b0;
            playback_silent <= 1'b1;
            pcm_out       <= '0;
            pcm_out_valid <= 1'b0;
            was_enabled     <= 1'b0;
            deadline_misses <= '0;
        end else begin
            was_enabled   <= enable;
            pcm_out_valid <= 1'b0;
            if (gain_valid || (selected_valid && (!keep_result || !enable)) ||
                (!enable && saved_reverb && (reverb_busy || reverb_valid)))
                transaction_pending <= 1'b0;

            if (!enable) begin
                // Capture continues for graphics. A disable also queues PWM midpoint
                // immediately, even if the next microphone sample is far away.
                pcm_out       <= '0;
                pcm_out_valid <= was_enabled || pcm_in_valid;
                keep_result <= 1'b0;
                playback_silent <= 1'b1;
            end else begin
                if ((lms_miss || (conditioned_valid && fir_busy)) && !(&deadline_misses))
                    deadline_misses <= deadline_misses + 1'b1;

                if (accept_sample) begin
                    saved_sample <= conditioned_pcm;
                    saved_mode   <= mode;
                    saved_volume <= volume;
                    saved_mute   <= mute;
                    saved_compress <= compress_enable;
                    saved_reverb <= reverb_enable && (DATA_W == 16);
                    keep_result <= 1'b1;
                    saved_is_clip <= conditioned_is_clip;
                    saved_clip_start <= conditioned_clip_start;
                    saved_echo_restart <= echo_restart_pending || echo_selection_changed;
                    transaction_pending <= 1'b1;
                end

                if (gain_valid && keep_result) begin
                    pcm_out_valid <= 1'b1;
                    playback_silent <= saved_mute || (saved_volume == 0);
                    pcm_out <= gained_pcm;
                end
            end
        end
    end
endmodule
