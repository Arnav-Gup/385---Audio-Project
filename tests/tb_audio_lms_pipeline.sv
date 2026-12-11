`timescale 1ns / 1ps

module tb_audio_lms_pipeline;
    localparam int SAMPLE_CYCLES = 2500;
    localparam int INPUT_COUNT = 384;
    logic clk = 0, rst = 1, mic_data = 0;
    wire mic_clk, pcm_in_valid, pcm_out_valid;
    wire signed [15:0] pcm_out;
    wire [31:0] deadline_misses;
    wire overrun, arbiter_checked;
    logic noise_inject_enable=0, lms_cancel_enable=0;

    always #5 clk = ~clk;
    always @(negedge mic_clk) mic_data <= ~mic_data; // Real 2 MHz PDM ingress.

    audio_pipeline #(
        .MIC_STARTUP_BITS(0), .DDR_CLIPS(1), .ENABLE_SPEECH_CLEANUP(1),
        .ENABLE_SPECTRUM(1), .ENABLE_LMS_DEMO(1)
    ) dut (
        .compress_enable(1'b1), .reverb_enable(1'b0),
        .clk(clk), .rst(rst), .mic_data(mic_data), .mic_clk(mic_clk), .pwm_out(),
        .enable(1'b1), .mode(3'd1), .volume(8'd128), .playback_speed(3'd2), .mute(1'b0), .clean_enable(1'b0),
        .noise_inject_enable(noise_inject_enable), .lms_cancel_enable(lms_cancel_enable),
        .coeff_we(1'b0), .coeff_addr(4'd0), .coeff_data(16'sd0),
        .clip_slot(2'd0), .clip_record_toggle(1'b0), .clip_play_command(1'b0), .clip_delete_command(1'b0),
        .clip_occupied(), .clip_recording(), .clip_playing(), .clip_library_full(),
        .clip_active_slot(), .clip_sample_count(), .clip_duration_hundredths(), .clip_durations(),
        .memory_ready(1'b1), .request_valid(), .request_write(), .request_address(), .request_data(),
        .request_ready(1'b0), .response_valid(1'b0), .response_error(1'b0), .response_data(64'd0),
        .pcm_in(), .pcm_in_valid(pcm_in_valid), .pcm_out(pcm_out), .pcm_out_valid(pcm_out_valid),
        .fir_busy(), .overrun(overrun), .deadline_misses(deadline_misses)
    );

    three_way_priority arbiter_test (.clk(clk), .rst(rst), .passed(arbiter_checked));

    int cycles = 0, in_cycle = 0, count_in = 0, count_out = 0, lms_count = 0, windows = 0;
    int count_capture_mac = 0, count_gain_mac = 0;
    int count_fir_mac = 0, count_lms_mac = 0, count_spectrum_mac = 0;
    int input_noise_abs_sum = 0, residual_noise_abs_sum = 0, adapted_error_count = 0;
    int tag_checks = 0;
    int worst_latency = 0;
    int history [0:15] = '{default: 0};
    int signed expected;
    bit pending = 0;
    bit source_tag_pending = 0, expected_clip_start = 0;

    always @(posedge clk) if (!rst) begin
        cycles++;
        if (overrun || deadline_misses != 0) $fatal(1, "40 kHz audio missed sample: overrun=%b misses=%0d in=%0d out=%0d firbusy=%b pending=%b lmsmiss=%b", overrun,deadline_misses,count_in,count_out,dut.fir_busy,dut.transaction_pending,dut.lms_miss);
        if (pcm_in_valid) begin
            if (count_in != 0 && cycles - in_cycle != SAMPLE_CYCLES)
                $fatal(1, "Expected 40 kHz PCM cadence");
            in_cycle = cycles;
            count_in++;
            if (!noise_inject_enable && $signed(dut.pcm_in) != $signed(dut.source_pcm))
                $fatal(1, "Noise-disabled demo changed the source PCM");
            if (noise_inject_enable && $signed(dut.pcm_in) != $signed(dut.lms_noisy))
                $fatal(1, "Noise-enabled input trace disagrees with injected PCM");
            if (dut.source_is_clip) begin
                source_tag_pending = 1'b1;
                expected_clip_start = dut.source_clip_start;
            end
        end
        if (dut.conditioned_valid && source_tag_pending) begin
            if (dut.conditioned_is_clip !== 1'b1 ||
                dut.conditioned_clip_start !== expected_clip_start)
                $fatal(1, "LMS/Clean source tag did not stay aligned with its PCM sample");
            source_tag_pending = 1'b0;
            tag_checks++;
        end
        if (dut.lms_valid) begin
            int signed noisy_error, residual_error;
            int noisy_magnitude, residual_magnitude;
            lms_count++;
            if (lms_count > 192) begin
                noisy_error = $signed(dut.lms_noisy) - $signed(dut.source_pcm);
                residual_error = $signed(dut.lms_residual) - $signed(dut.source_pcm);
                noisy_magnitude = (noisy_error < 0) ? -noisy_error : noisy_error;
                residual_magnitude = (residual_error < 0) ? -residual_error : residual_error;
                input_noise_abs_sum += noisy_magnitude;
                residual_noise_abs_sum += residual_magnitude;
                adapted_error_count++;
            end
        end
        if (dut.fir.mac.launch_capture) count_capture_mac++;
        if (dut.fir.mac.launch_gain) count_gain_mac++;
        if (dut.fir.mac.launch_fir) count_fir_mac++;
        if (dut.fir.mac.launch_lms) count_lms_mac++;
        if (dut.fir.mac.launch_spectrum) count_spectrum_mac++;
        if (dut.fir.g_spectrum.bin_valid) begin
            if ($isunknown({dut.fir.g_spectrum.bin_real, dut.fir.g_spectrum.bin_imag}))
                $fatal(1, "Spectrum bin is unknown");
            windows++;
        end

        // Check all FIR sums on the actual aligned LMS residual stream.
        if (dut.fir.sample_accept) begin
            if (pending) $fatal(1, "Accepted another FIR sample before previous output");
            for (int i=15; i>0; i--) history[i] = history[i-1];
            history[0] = $signed(dut.conditioned_pcm);
            expected = 0;
            for (int i=0; i<16; i++) expected += history[i];
            expected = (expected >>> 4) >>> 1; // Below compressor threshold, then 128/256 volume.
            pending = 1;
        end
        if (pcm_out_valid) begin
            if (!pending || pcm_out !== 16'(expected))
                $fatal(1, "Wrong FIR output %d, expected %d", pcm_out, expected);
            pending = 0;
            count_out++;
            if (cycles - in_cycle > worst_latency) worst_latency = cycles - in_cycle;
        end
    end

    initial begin
        repeat (4) @(negedge clk); rst = 0;
        wait (count_out == INPUT_COUNT && windows == 3 && dut.lms_ready && arbiter_checked);
        @(negedge clk);
        if (count_in != INPUT_COUNT || lms_count != INPUT_COUNT-128 ||
            count_fir_mac != INPUT_COUNT*4 || count_lms_mac != (INPUT_COUNT-128)*20 ||
            count_capture_mac != INPUT_COUNT*33 || count_gain_mac != INPUT_COUNT ||
            count_spectrum_mac != 3*64 || worst_latency >= SAMPLE_CYCLES ||
            adapted_error_count == 0 || residual_noise_abs_sum >= input_noise_abs_sum || tag_checks != 1)
            $fatal(1, "A client lost work or exceeded the sample period");
        $display("PASS tb_audio_lms_pipeline: %0d PCM, %0d bins, LMS noise %0d -> %0d, worst latency %0d clocks",
                 count_out, windows, input_noise_abs_sum, residual_noise_abs_sum, worst_latency);
        $finish;
    end
    initial begin #15000000; $fatal(1, "LMS pipeline timeout"); end
    always @(negedge clk) begin
        if (!rst && count_in == 64) noise_inject_enable = 1'b1; // Noise-only A/B phase.
        if (!rst && count_in == 128) lms_cancel_enable = 1'b1;
        if (!rst && count_in == 159) begin
            force dut.source_is_clip = 1'b1;
            force dut.source_clip_start = 1'b1;
        end
        if (!rst && count_in == 160) begin
            release dut.source_is_clip;
            release dut.source_clip_start;
        end
    end
endmodule

// Force the competition that the normally sparse audio cadence can avoid.
module three_way_priority(input logic clk, rst, output bit passed);
    logic fir_req=0, lms_req=0, spectrum_req=0;
    wire fir_ready, lms_ready, spectrum_ready, fir_done, lms_done, spectrum_done;
    wire signed [15:0] zeros [0:3];
    wire signed [38:0] result;
    for (genvar i=0;i<4;i++) assign zeros[i] = 16'sd0;

    shared_dot_product mac (
        .clk(clk), .reset(rst), .fir_reserved(1'b0), .lms_reserved(1'b0),
        .fir_request(fir_req), .lms_request(lms_req), .spectrum_request(spectrum_req),
        .fir_ready(fir_ready), .lms_ready(lms_ready), .spectrum_ready(spectrum_ready),
        .fir_samples(zeros), .fir_coeffs(zeros), .fir_seed(39'sd11),
        .lms_samples(zeros), .lms_coeffs(zeros), .lms_seed(39'sd22),
        .spectrum_samples(zeros), .spectrum_coeffs(zeros), .spectrum_seed(39'sd33),
        .reverb_request(1'b0), .reverb_reserved(1'b0), .reverb_sample(16'sd0), .reverb_coefficient(16'sd0),
        .result(result), .fir_done(fir_done), .lms_done(lms_done), .spectrum_done(spectrum_done)
    );

    task automatic check_done(input logic [2:0] which_client, input int expected);
        wait(fir_done || lms_done || spectrum_done);
        #1;
        if ({fir_done,lms_done,spectrum_done} !== which_client || result !== 39'(expected))
            $fatal(1, "Incorrect owner or result under contention");
        @(negedge clk);
    endtask

    initial begin
        wait(!rst);
        @(negedge clk); spectrum_req=1;
        @(negedge clk); spectrum_req=0; fir_req=1; lms_req=1;
        check_done(3'b001,33); // New high-priority requests must not steal the in-flight bin.
        spectrum_req=1;
        @(posedge clk);
        @(posedge clk);
        @(negedge clk); fir_req=0; // FIR was accepted ahead of both waiting clients.
        check_done(3'b100,11);
        @(posedge clk);
        @(posedge clk);
        @(negedge clk); lms_req=0;
        check_done(3'b010,22);
        @(posedge clk);
        @(posedge clk);
        @(negedge clk); spectrum_req=0;
        check_done(3'b001,33);
        passed=1;
    end
endmodule
