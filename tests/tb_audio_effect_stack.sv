`timescale 1ns / 1ps
// Exact integrated reference for FIR -> Robot -> Echo on one accepted PCM stream.
module tb_audio_effect_stack;
    localparam int DELAY = 4000;
    logic clk=0, rst=1, enable=1, mute=0, clean_enable=0;
    logic noise_inject_enable=0, lms_cancel_enable=0, coeff_we=0;
    logic [2:0] mode=3'b111, playback_speed=3'd2;
    logic [7:0] volume=8'd255;
    logic [0:0] coeff_addr=0;
    logic signed [15:0] coeff_data=0;
    logic [1:0] clip_slot=0;
    logic clip_record_toggle=0, clip_play_command=0, clip_delete_command=0;
    logic mic_data=0;
    wire mic_clk, pwm_out, pcm_in_valid, pcm_out_valid, fir_busy, overrun;
    wire signed [15:0] pcm_in, pcm_out;
    wire [31:0] deadline_misses;
    wire [2:0] clip_occupied;
    wire clip_recording, clip_playing, clip_library_full;
    wire [1:0] clip_active_slot;
    wire [16:0] clip_sample_count;
    wire [9:0] clip_duration_hundredths;
    wire [29:0] clip_durations;

    always #5 clk=~clk;
    audio_pipeline #(
        .MIC_HALF_CYCLES(1000), .MIC_STARTUP_BITS(0), .BITS_PER_SAMPLE(125),
        .FIR_TAPS(1), .FIR_PES(1), .RESET_COEFF(16'sd32767),
        .USE_URBANA_CIC(0), .ENABLE_SPEECH_CLEANUP(0), .PWM_W(4)
    ) dut (
        .compress_enable(1'b0), .reverb_enable(1'b0),
        .clk(clk), .rst(rst), .mic_data(mic_data), .mic_clk(mic_clk), .pwm_out(pwm_out),
        .enable(enable), .mode(mode), .volume(volume), .playback_speed(playback_speed),
        .mute(mute), .clean_enable(clean_enable), .noise_inject_enable(noise_inject_enable),
        .lms_cancel_enable(lms_cancel_enable), .coeff_we(coeff_we), .coeff_addr(coeff_addr),
        .coeff_data(coeff_data), .clip_slot(clip_slot), .clip_record_toggle(clip_record_toggle),
        .clip_play_command(clip_play_command), .clip_delete_command(clip_delete_command),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording), .clip_playing(clip_playing),
        .clip_library_full(clip_library_full), .clip_active_slot(clip_active_slot),
        .clip_sample_count(clip_sample_count), .clip_duration_hundredths(clip_duration_hundredths),
        .clip_durations(clip_durations), .memory_ready(1'b0), .request_valid(), .request_write(),
        .request_address(), .request_data(), .request_ready(1'b0), .response_valid(1'b0),
        .response_error(1'b0), .response_data(64'd0), .pcm_in(pcm_in), .pcm_in_valid(pcm_in_valid),
        .pcm_out(pcm_out), .pcm_out_valid(pcm_out_valid), .fir_busy(fir_busy),
        .overrun(overrun), .deadline_misses(deadline_misses)
    );

    integer signed robot_dc_q=0, robot_phase=0;
    logic signed [15:0] sample_drive=0;
    integer signed robot_history [0:DELAY];
    integer output_count=0;

    task automatic send_and_check(input integer n, input logic signed [15:0] sample_value);
        integer signed fir_product, fir_value, robot_input_q, robot_error_q;
        integer signed robot_centered, robot_value, echo_value, delayed_value;
        begin
            fir_product = sample_value * 32767;
            fir_value = fir_product >>> 15;
            robot_input_q = fir_value <<< 8;
            robot_error_q = robot_input_q - robot_dc_q;
            robot_centered = robot_error_q >>> 8;
            robot_value = (robot_phase >= 80) ? -robot_centered : robot_centered;
            if (robot_value > 32767) robot_value=32767;
            else if (robot_value < -32768) robot_value=-32768;
            robot_dc_q = robot_dc_q + (robot_error_q >>> 6);
            robot_phase = (robot_phase == 159) ? 0 : robot_phase+1;
            delayed_value = (n >= DELAY) ? (robot_history[n-DELAY] >>> 1) : 0;
            echo_value = robot_value + delayed_value;
            if (echo_value > 32767) echo_value=32767;
            else if (echo_value < -32768) echo_value=-32768;
            robot_history[n] = robot_value;

            @(negedge clk); sample_drive=sample_value; force dut.live_pcm=sample_drive; force dut.live_pcm_valid=1'b1;
            @(negedge clk); force dut.live_pcm_valid=1'b0;
            do begin @(posedge clk); #1; end while (!pcm_out_valid);
            if ($signed(pcm_out) !== 16'(echo_value))
                $fatal(1,"stack sample %0d got %0d expected FIR→Robot→Echo %0d actual_phase=%0d actual_invert=%b expected_phase=%0d",n,$signed(pcm_out),echo_value,dut.robot.phase_count,dut.robot.invert_sample,robot_phase);
            output_count++;
        end
    endtask

    initial begin
        repeat(4) @(negedge clk); rst=0;
        for (int n=0;n<=DELAY;n++)
            send_and_check(n,(n==0) ? 16'sd12345 : 16'sd0);
        if (output_count != DELAY+1 || deadline_misses != 0 || overrun)
            $fatal(1,"stack path lost samples: out=%0d misses=%0d",output_count,deadline_misses);
        if ($signed(pcm_out) == 0)
            $fatal(1,"the all-effects stack did not produce the delayed echo repeat");
        $display("PASS tb_audio_effect_stack: %0d samples, exact FIR→Robot→Echo including 4000-sample repeat",output_count);
        $finish;
    end
    initial begin #5000000; $fatal(1,"stack test watchdog"); end
endmodule
