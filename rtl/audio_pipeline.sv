`timescale 1ns / 1ps

// Connects the microphone, PCM decimator, programmable FIR and PWM output.
// Mode 0 is passthrough and mode 1 is FIR. Both modes pass accepted samples
// through the FIR to keep its history current. The capture filter, programmable
// FIR, reverb, compression and volume share one systolic MAC array. Settings are
// captured per sample. At 40 kHz a new PCM word arrives every 2500 clocks. An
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
    parameter bit URBANA_HEADPHONE_OUTPUT = 0 // Center PCM and apply safe listening gain
)(
    input logic clk,       // Shared system clock (100 MHz on Urbana)
    input logic rst,       // Synchronous active-high reset
    input logic mic_data,  // Physical microphone data input
    output wire mic_clk,   // Physical microphone clock output
    output wire pwm_out,   // Mono PWM for either or both audio channels

    input logic enable,         // Starts new FIR jobs when high; low drains and silences playback.
    input logic [1:0] mode,     // 0=passthrough, 1=FIR, other values use passthrough
    input logic [7:0] volume,   // 0=silent, 255=unity, intermediate values scale by volume/256
    input logic mute,           // Send zero PCM for a sample accepted while mute is high
    input logic reverb_enable,
    input logic compress_enable, // Enable peak-envelope dynamic range compression
    input logic clean_enable,   // Enable optional cleanup before Normal/FIR selection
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
    output wire fir_busy,                   // FIR or output gain is processing an accepted sample
    output wire overrun,                   // Sticky until reset if a PCM sample was missed
    output logic [31:0] deadline_misses    // Saturating missed-sample count
);
    wire pdm_bit, pdm_valid; // Captured microphone data and one-clock capture strobe
    wire signed [DATA_W-1:0] live_pcm, source_pcm;
    wire live_pcm_valid, source_pcm_valid;
    wire signed [DATA_W-1:0] fir_sample; // Filtered PCM before volume adjustment
    wire signed [DATA_W-1:0] conditioned_pcm; // Optional cleanup result; raw source is displayed/recorded
    wire conditioned_valid; // Cleanup latency-aligned sample strobe
    wire core_busy;                    // FIR core still computing
    wire fir_valid;                     // FIR completion for the saved input sample

    logic signed [DATA_W-1:0] saved_sample; // Original PCM for the passthrough result
    logic use_fir;                         // Held mode for the in-flight sample
    logic [7:0] saved_volume;              // Held gain for the in-flight sample
    logic was_enabled;                    // Detect a disable edge even between PCM samples.
    logic playback_silent;              // Mute state aligned with pcm_out_valid
    logic saved_mute;                      // Held mute for the in-flight sample
    wire signed [DATA_W-1:0] selected_sample; // Matched FIR or raw amplitude
    logic saved_compress, saved_reverb, keep_result;
    wire gain_busy, gain_valid;
    wire reverb_busy, reverb_valid;
    wire signed [15:0] reverb_sample, reverb_mac_sample;
    wire use_reverb = DATA_W == 16 && saved_reverb;
    wire signed [DATA_W-1:0] gained_sample;

    localparam int MAC_COEFF_W = COEFF_W > 18 ? COEFF_W : 18;
    localparam int FIR_ACC_W = DATA_W + MAC_COEFF_W + $clog2(FIR_TAPS);
    localparam int MAC_ACC_W = FIR_ACC_W > 42 ? FIR_ACC_W : 42;
    wire [3:0] mac_valid, mac_ready, mac_done;
    wire signed [DATA_W-1:0] mac_samples [0:3][0:FIR_PES-1];
    wire signed [MAC_COEFF_W-1:0] mac_coefficients [0:3][0:FIR_PES-1];
    wire signed [MAC_ACC_W-1:0] mac_initial_sum [0:3];
    wire signed [MAC_ACC_W-1:0] mac_result;

    wire signed [15:0] capture_samples [0:FIR_PES-1];
    wire signed [17:0] capture_coefficients [0:FIR_PES-1];
    wire signed [41:0] capture_sum;
    wire signed [DATA_W-1:0] fir_samples [0:FIR_PES-1], gain_sample;
    wire signed [COEFF_W-1:0] fir_coefficients [0:FIR_PES-1];
    wire signed [MAC_COEFF_W-1:0] gain_coefficient;

    wire signed [MAC_COEFF_W-1:0] reverb_mac_coefficient;

    assign fir_busy = core_busy || fir_valid || reverb_busy || reverb_valid || gain_busy || gain_valid;
    assign overrun = (deadline_misses != 0);

    assign selected_sample = use_fir ? fir_sample : saved_sample;
    assign mac_initial_sum[0] = MAC_ACC_W'(capture_sum);
    assign mac_initial_sum[2] = '0;
    assign mac_initial_sum[3] = '0;
    for (genvar lane = 0; lane < FIR_PES; lane++) begin : g_mac_lanes
        assign mac_samples[0][lane] = DATA_W'(capture_samples[lane]);
        assign mac_coefficients[0][lane] = MAC_COEFF_W'(capture_coefficients[lane]);
        assign mac_samples[1][lane] = fir_samples[lane];
        assign mac_coefficients[1][lane] = MAC_COEFF_W'(fir_coefficients[lane]);
        assign mac_samples[2][lane] = lane == 0 ? gain_sample : '0;
        assign mac_coefficients[2][lane] = lane == 0 ? gain_coefficient : '0;
        assign mac_samples[3][lane] = lane == 0 ? DATA_W'(reverb_mac_sample) : '0;
        assign mac_coefficients[3][lane] = lane == 0 ? reverb_mac_coefficient : '0;
    end

    audio_mac_scheduler #(
        .CLIENTS(4), .NUM_PE(FIR_PES), .DATA_W(DATA_W), .COEFF_W(MAC_COEFF_W), .ACC_W(MAC_ACC_W)
    ) shared_mac (
        .clk(clk), .rst(rst), .valid(mac_valid), .ready(mac_ready), .done(mac_done),
        .samples(mac_samples), .coefficients(mac_coefficients),
        .initial_sum(mac_initial_sum), .result(mac_result)
    );

    pdm_capture #(
        .HALF_PERIOD_CYCLES(MIC_HALF_CYCLES), .STARTUP_BITS(MIC_STARTUP_BITS)
    ) capture (
        .clk(clk), .rst(rst), .mic_data(mic_data), .mic_clk(mic_clk),
        .pdm_bit(pdm_bit), .pdm_valid(pdm_valid)
    );

    if (USE_URBANA_CIC && DATA_W == 16 && BITS_PER_SAMPLE == 125) begin : g_urbana_cic
        pdm_decimator_two_stage #(
            .OUTPUT_DECIMATION(DDR_CLIPS ? 2 : 5), .NUM_PE(FIR_PES), .EXTERNAL_ARRAY(1)
        ) decimator (
            .clk(clk), .rst(rst), .pdm_bit(pdm_bit), .pdm_valid(pdm_valid),
            .sample(live_pcm), .sample_valid(live_pcm_valid),
            .mac_valid(mac_valid[0]), .mac_ready(mac_ready[0]), .mac_done(mac_done[0]),
            .mac_samples(capture_samples), .mac_coefficients(capture_coefficients),
            .mac_initial_sum(capture_sum), .mac_result(mac_result[41:0])
        );
    end else begin : g_boxcar
        assign mac_valid[0] = 1'b0;
        assign capture_sum = '0;
        for (genvar lane = 0; lane < FIR_PES; lane++) begin : g_unused_capture
            assign capture_samples[lane] = '0;
            assign capture_coefficients[lane] = '0;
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
            .record_toggle(clip_record_toggle), .play_command(clip_play_command),
            .delete_command(clip_delete_command), .live_sample(live_pcm),
            .live_valid(live_pcm_valid), .source_sample(source_pcm),
            .source_valid(source_pcm_valid), .occupied(clip_occupied),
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
            .record_toggle(clip_record_toggle), .play_command(clip_play_command),
            .delete_command(clip_delete_command), .live_sample(live_pcm),
            .live_valid(live_pcm_valid), .source_sample(source_pcm),
            .source_valid(source_pcm_valid), .occupied(clip_occupied),
            .recording(clip_recording), .playing(clip_playing), .library_full(clip_library_full),
            .active_slot(clip_active_slot), .sample_count(clip_sample_count),
            .duration_hundredths(clip_duration_hundredths), .slot_durations(clip_durations)
        );
    end else begin : g_live_source_only
        assign source_pcm = live_pcm;
        assign source_pcm_valid = live_pcm_valid;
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
    assign pcm_in = source_pcm;
    assign pcm_in_valid = source_pcm_valid;

    if (ENABLE_SPEECH_CLEANUP && DATA_W == 16) begin : g_speech_cleanup
        audio_speech_cleanup cleanup (
            .clk(clk), .rst(rst), .clean_enable(clean_enable),
            .sample_in(source_pcm), .sample_valid(source_pcm_valid),
            .sample_out(conditioned_pcm), .output_valid(conditioned_valid)
        );
    end else begin : g_no_speech_cleanup
        assign conditioned_pcm = source_pcm;
        assign conditioned_valid = source_pcm_valid;
    end

    fir_top #(
        .NUM_TAPS(FIR_TAPS), .NUM_PE(FIR_PES), .DATA_W(DATA_W),
        .COEFF_W(COEFF_W), .COEFF_FRAC(COEFF_FRAC), .RESET_COEFF(RESET_COEFF),
        .EXTERNAL_ARRAY(1), .ARRAY_ACC_W(MAC_ACC_W)
    ) fir (
        .clk(clk), .reset(rst), .sample_in(conditioned_pcm), .sample_valid(conditioned_valid && enable && !fir_busy),
        .coeff_we(coeff_we && !enable && !fir_busy), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .sample_out(fir_sample), .output_valid(fir_valid), .busy(core_busy),
        .mac_valid(mac_valid[1]), .mac_ready(mac_ready[1]), .mac_done(mac_done[1]),
        .mac_samples(fir_samples), .mac_coefficients(fir_coefficients),
        .mac_initial_sum(mac_initial_sum[1]), .mac_result(mac_result)
    );

    if (DATA_W == 16) begin : g_reverb
        schroeder_reverb #(.RATE_40K(DDR_CLIPS), .COEFF_W(MAC_COEFF_W), .ACC_W(MAC_ACC_W)) reverb (
            .clk(clk), .rst(rst), .clear(!enable || !keep_result || !use_reverb),
            .sample_in(selected_sample), .sample_valid(fir_valid && use_reverb),
            .sample_out(reverb_sample), .output_valid(reverb_valid), .busy(reverb_busy),
            .mac_valid(mac_valid[3]), .mac_ready(mac_ready[3]), .mac_done(mac_done[3]),
            .mac_sample(reverb_mac_sample), .mac_coefficient(reverb_mac_coefficient),
            .mac_result(mac_result)
        );
    end else begin : g_no_reverb
        assign reverb_sample = '0;
        assign reverb_valid = 1'b0;
        assign reverb_busy = 1'b0;
        assign mac_valid[3] = 1'b0;
        assign reverb_mac_sample = '0;
        assign reverb_mac_coefficient = '0;
    end

    audio_output_gain #(
        .DATA_W(DATA_W), .COEFF_W(MAC_COEFF_W), .ACC_W(MAC_ACC_W),
        .RELEASE_SHIFT(DDR_CLIPS ? 11 : 10)
    ) output_gain (
        .clk(clk), .rst(rst), .sample_valid((use_reverb ? reverb_valid : fir_valid) && enable && keep_result),
        .compress(saved_compress), .clear_envelope(!enable || !keep_result), .mute(saved_mute),
        .sample_in(use_reverb ? DATA_W'(reverb_sample) : selected_sample), .volume(saved_volume), .busy(gain_busy),
        .output_valid(gain_valid), .sample_out(gained_sample),
        .mac_valid(mac_valid[2]), .mac_ready(mac_ready[2]), .mac_done(mac_done[2]),
        .mac_sample(gain_sample), .mac_coefficient(gain_coefficient), .mac_result(mac_result)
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
            use_fir       <= 1'b0;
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

            if (!enable) begin
                // Capture continues for graphics. A disable also queues PWM midpoint
                // immediately, even if the next microphone sample is far away.
                pcm_out       <= '0;
                pcm_out_valid <= was_enabled || pcm_in_valid;
                keep_result   <= 1'b0;
                playback_silent <= 1'b1;
            end else begin
                if (conditioned_valid && fir_busy && !(&deadline_misses))
                    deadline_misses <= deadline_misses + 1'b1;

                if (conditioned_valid && !fir_busy) begin
                    saved_sample <= conditioned_pcm;
                    use_fir      <= (mode == 2'd1);
                    saved_volume <= volume;
                    saved_mute   <= mute;
                    saved_compress <= compress_enable;
                    saved_reverb   <= reverb_enable;
                    keep_result  <= 1'b1;
                end

                if (gain_valid && keep_result) begin
                    pcm_out_valid <= 1'b1;
                    playback_silent <= saved_mute || (saved_volume == 0);
                    pcm_out <= gained_sample;
                end
            end
        end
    end
endmodule
