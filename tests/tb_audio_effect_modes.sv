`timescale 1ns / 1ps
// Integrated live-source test for per-sample effect selection and BRAM Echo delay.
module tb_audio_effect_modes;
    logic clk=0, rst=1;
    always #5 clk=~clk;
    logic enable=1, mute=0, clean_enable=0, noise_inject_enable=0, lms_cancel_enable=0, coeff_we=0;
    logic [2:0] mode=2;
    logic [2:0] playback_speed=2;
    logic [7:0] volume=255;
    logic coeff_addr=0;
    logic signed [15:0] coeff_data=0;
    logic [1:0] clip_slot=0;
    logic clip_record_toggle=0, clip_play_command=0, clip_delete_command=0;
    logic mic_data=0;
    wire request_valid, request_write;
    wire [26:0] request_address;
    wire [63:0] request_data;
    wire mic_clk, pwm_out, pcm_in_valid, pcm_out_valid, fir_busy, overrun;
    wire signed [15:0] pcm_in, pcm_out;
    wire [31:0] deadline_misses;
    wire [2:0] clip_occupied;
    wire clip_recording, clip_playing, clip_library_full;
    wire [1:0] clip_active_slot;
    wire [16:0] clip_sample_count;
    wire [9:0] clip_duration_hundredths;
    wire [29:0] clip_durations;
    logic signed [15:0] injected_sample=0;

    audio_pipeline #(
        .MIC_HALF_CYCLES(2), .MIC_STARTUP_BITS(0), .BITS_PER_SAMPLE(125),
        .FIR_TAPS(1), .FIR_PES(1), .USE_URBANA_CIC(0),
        .ENABLE_SPEECH_CLEANUP(1), .PWM_W(4)
    ) dut (.compress_enable(1'b0), .reverb_enable(1'b0), .memory_ready(1'b0), .request_ready(1'b0), .response_valid(1'b0),
        .response_error(1'b0), .response_data(64'd0), .*);

    int robot_index=0, robot_outputs=0;
    int echo_index=0, echo_outputs=0;
    logic check_robot=0, check_echo=0;

    always @(posedge clk) begin
        #1;
        if (check_robot && pcm_out_valid) begin
            logic expected_positive;
            expected_positive = (((robot_index / 80) % 2) == 0) == ((robot_index % 2) == 0);
            if (($signed(pcm_out) > 0) !== expected_positive)
                $fatal(1,"Robot polarity sample %0d got %0d",robot_index,$signed(pcm_out));
            robot_index++;
            robot_outputs++;
        end
        if (check_echo && pcm_out_valid) begin
            logic signed [15:0] expected_echo;
            expected_echo = (echo_index == 0) ? 16'sd20000 :
                            (echo_index == 4000) ? 16'sd10000 : 16'sd0;
            if ($signed(pcm_out) !== expected_echo)
                $fatal(1,"Echo sample %0d got %0d expected %0d",echo_index,$signed(pcm_out),expected_echo);
            echo_index++;
            echo_outputs++;
        end
    end

    task automatic inject(input logic signed [15:0] value);
        @(negedge clk);
        injected_sample=value;
        force dut.live_pcm=injected_sample;
        force dut.live_pcm_valid=1'b1;
        @(negedge clk); force dut.live_pcm_valid=1'b0;
        repeat(34) @(negedge clk); // Longer than FIR busy; well below the 6250-clock board cadence.
        if (deadline_misses != 0) $fatal(1,"Unexpected effect-path deadline miss");
    endtask

    initial begin
        repeat(4) @(negedge clk); rst=0;
        check_robot=1;
        // Change mode, gain, and mute after capture but before Robot publishes.
        @(negedge clk); injected_sample=16'sd1000; force dut.live_pcm=injected_sample; force dut.live_pcm_valid=1'b1;
        @(negedge clk); force dut.live_pcm_valid=1'b0;
        wait(dut.conditioned_valid); @(posedge clk); #1;
        @(negedge clk); mode=0; volume=0; mute=1;
        begin
            int wait_cycles;
            wait_cycles = 0;
            while (robot_outputs == 0 && wait_cycles < 100) begin
                @(negedge clk);
                wait_cycles++;
            end
        end
        if (robot_outputs != 1) $fatal(1,"Robot result was lost on a mode change");
        mode=2; volume=255; mute=0;
        for (int i=1;i<160;i++) inject((i%2) ? -16'sd1000 : 16'sd1000);
        check_robot=0;
        if (robot_outputs != 160) $fatal(1,"Robot valid count %0d",robot_outputs);

        mode=4;
        check_echo=1;
        // The accepted Echo word must keep its mode, gain, and mute as controls change.
        @(negedge clk); injected_sample=16'sd20000; force dut.live_pcm=injected_sample; force dut.live_pcm_valid=1'b1;
        @(negedge clk); force dut.live_pcm_valid=1'b0;
        wait(dut.conditioned_valid); @(posedge clk); #1;
        @(negedge clk); mode=0; volume=0; mute=1;
        wait (echo_outputs == 1); // Wait for FIR→Robot-bypass→Echo pipeline completion.
        mode=4; volume=255; mute=0;
        echo_index=0; echo_outputs=0;
        for (int i=0;i<=4000;i++) inject((i==0) ? 16'sd20000 : 16'sd0);
        check_echo=0;
        if (echo_outputs != 4001) $fatal(1,"Echo valid count %0d",echo_outputs);
        if (overrun || deadline_misses != 0) $fatal(1,"Effect modes missed their PCM schedule");
        $display("PASS tb_audio_effect_modes (Robot phase, in-flight mode hold, Echo 4000-sample path)");
        $finish;
    end
    initial begin #30000000; $fatal(1,"Effect-mode test watchdog"); end
endmodule
