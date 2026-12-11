`timescale 1ns / 1ps
// Exercises the control boundary with a deliberately slow one-PE FIR.
module tb_audio_pipeline_control;
    logic clk = 0;
    always #5 clk = ~clk;

    logic rst = 1, enable = 0, mute = 0, clean_enable = 0;
    logic noise_inject_enable = 0, lms_cancel_enable = 0, coeff_we = 0;
    logic [2:0] mode = 1;
    logic [2:0] playback_speed = 2;
    logic [7:0] volume = 255;
    logic [3:0] coeff_addr = 0;
    logic signed [15:0] coeff_data = -4096;
    logic [1:0] clip_slot = 0;
    logic clip_record_toggle=0, clip_play_command=0, clip_delete_command=0;
    wire [2:0] clip_occupied;
    wire clip_recording, clip_playing, clip_library_full;
    wire [1:0] clip_active_slot;
    wire [16:0] clip_sample_count;
    wire [9:0] clip_duration_hundredths;
    wire [29:0] clip_durations;
    wire mic_clk, pwm_out, fir_busy, overrun, pcm_in_valid, pcm_out_valid;
    wire [31:0] deadline_misses;
    wire signed [15:0] pcm_in, pcm_out;

    audio_pipeline #(.MIC_STARTUP_BITS(0), .BITS_PER_SAMPLE(1), .FIR_PES(1)) dut (
        .compress_enable(1'b0), .reverb_enable(1'b0),
        .mic_data(1'b1), .memory_ready(1'b0), .request_valid(), .request_write(),
        .request_address(), .request_data(), .request_ready(1'b0), .response_valid(1'b0),
        .response_error(1'b0), .response_data(64'd0), .*
    );

    initial begin : TEST_VECTORS
        repeat (2) @(negedge clk);
        rst = 0;
        coeff_we = 1;
        @(negedge clk);
        coeff_we = 0;
        assert (dut.fir.coefficients[0] === -16'sd4096)
            else $fatal(1, "Disabled/idle write did not reach the FIR");

        repeat (3) begin
            @(posedge pcm_in_valid);
            @(negedge clk);
            assert (!fir_busy && deadline_misses == 0)
                else $fatal(1, "Disabled capture started work or counted a deadline miss");
        end

        @(negedge clk);
        enable = 1;
        coeff_we = 1;
        coeff_data = 1234;
        @(negedge clk);
        coeff_we = 0;
        assert (dut.fir.coefficients[0] === -16'sd4096)
            else $fatal(1, "Enabled write changed the FIR coefficient bank");

        @(posedge fir_busy);
        @(negedge clk);
        enable = 0;
        @(posedge clk); #1;
        assert (fir_busy && pcm_out_valid && pcm_out == 0)
            else $fatal(1, "Disable failed to mute output or keep busy during drain");
        wait (!fir_busy);

        repeat (2) begin
            @(posedge pcm_in_valid);
            @(posedge clk); #1;
            assert (!fir_busy && pcm_out_valid && pcm_out == 0 && !overrun)
                else $fatal(1, "Disabled PCM did not remain silent and continue");
        end

        @(negedge clk);
        enable = 1;
        wait (deadline_misses >= 2);
        assert (overrun) else $fatal(1, "Missed samples did not raise overrun");
        @(negedge clk);
        rst = 1;
        @(posedge clk); #1;
        assert (!overrun && deadline_misses == 0 && !fir_busy)
            else $fatal(1, "Reset failed to clear deadline state");

        $display("PASS: tb_audio_pipeline_control");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Control test timed out");
    end
endmodule
