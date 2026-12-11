`timescale 1ns / 1ps
// Stored/replayed source -> optional cleanup -> four effect modes -> gain/PWM.
module tb_audio_clip_pipeline;
    logic clk=0, rst=1;
    always #5 clk=~clk;
    logic enable=0, mute=0, clean_enable=0, noise_inject_enable=0, lms_cancel_enable=0, coeff_we=0;
    logic [2:0] mode=1;
    logic [2:0] playback_speed=2;
    logic [7:0] volume=255;
    logic coeff_addr=0;
    logic signed [15:0] coeff_data=16'sh7fff;
    logic [1:0] clip_slot=0;
    logic clip_record_toggle=0, clip_play_command=0, clip_delete_command=0;
    wire [2:0] clip_occupied;
    wire clip_recording, clip_playing, clip_library_full;
    wire [1:0] clip_active_slot;
    wire [16:0] clip_sample_count;
    wire [9:0] clip_duration_hundredths;
    wire [29:0] clip_durations;
    logic mic_data=0;
    wire mic_clk, pwm_out, pcm_in_valid, pcm_out_valid, fir_busy, overrun;
    wire [31:0] deadline_misses;
    wire signed [15:0] pcm_in, pcm_out;
    audio_pipeline #(
        .MIC_HALF_CYCLES(2), .MIC_STARTUP_BITS(0), .BITS_PER_SAMPLE(125),
        .FIR_TAPS(1), .FIR_PES(1), .USE_URBANA_CIC(0), .ENABLE_CLIP_LIBRARY(1),
        .ENABLE_SPEECH_CLEANUP(1), .PWM_W(4)
    ) dut (.compress_enable(1'b0), .reverb_enable(1'b0), .memory_ready(1'b0), .request_valid(), .request_write(),
        .request_address(), .request_data(), .request_ready(1'b0), .response_valid(1'b0),
        .response_error(1'b0), .response_data(64'd0), .*);

    logic signed [15:0] recorded[0:3];
    logic signed [15:0] forced_live_sample;
    logic signed [15:0] expected_source[0:3], expected_output[0:3];
    integer in_count=0, out_count=0;
    logic check_playback=0;
    integer signed ref_dc_q=0, ref_previous_centered=0;
    integer signed robot_dc_q=0;
    integer robot_phase=0, conditioned_count=0;
    integer replay_tags=0, clean_tags=0;

    function automatic logic [7:0] ref_mu_encode(input logic signed [15:0] pcm);
        integer magnitude, exponent, mantissa;
        begin
            magnitude=pcm; if(magnitude<0) magnitude=-magnitude;
            if(magnitude>32635) magnitude=32635;
            magnitude=magnitude+132; exponent=0;
            if(magnitude>=16384) exponent=7;
            else if(magnitude>=8192) exponent=6;
            else if(magnitude>=4096) exponent=5;
            else if(magnitude>=2048) exponent=4;
            else if(magnitude>=1024) exponent=3;
            else if(magnitude>=512) exponent=2;
            else if(magnitude>=256) exponent=1;
            mantissa=(magnitude>>(exponent+3))&15;
            return ~{(pcm<0),exponent[2:0],mantissa[3:0]};
        end
    endfunction
    function automatic logic signed [15:0] ref_mu_decode(input logic [7:0] code);
        logic [7:0] value;
        integer magnitude;
        begin
            value=~code;
            magnitude=(((value&15)<<3)+132)<<((value>>4)&7);
            magnitude=magnitude-132;
            return value[7] ? -16'(magnitude) : 16'(magnitude);
        end
    endfunction

    // Independent integer reference for the cleanup recurrence and selected path.
    always @(posedge clk) begin : SCOREBOARD
        integer signed raw_value, centered, shelf, conditioned, selected;
        integer signed robot_input_q, robot_error_q, robot_centered, robot_value;
        longint signed product;
        #1;
        if (pcm_in_valid) begin
            raw_value=$signed(pcm_in);
            centered=(raw_value <<< 8)-ref_dc_q;
            ref_dc_q=ref_dc_q+(centered >>> 5);
            shelf=centered-((centered-ref_previous_centered) >>> 2);
            ref_previous_centered=centered;
            if (shelf > (32767 <<< 8)) conditioned=32767;
            else if (shelf < (-32768 <<< 8)) conditioned=-32768;
            else conditioned=shelf >>> 8;
            if (check_playback) begin
                if (in_count>=4 || $signed(pcm_in)!==expected_source[in_count])
                    $fatal(1,"clip source %0d got %0d expected %0d",in_count,$signed(pcm_in),expected_source[in_count]);
                if (dut.source_is_clip !== 1'b1 || dut.source_clip_start !== (in_count == 0))
                    $fatal(1,"clip source marker misaligned on replay sample %0d",in_count);
                replay_tags++;
                in_count=in_count+1;
            end
        end
        if (check_playback && dut.conditioned_valid) begin
            if (dut.conditioned_is_clip !== 1'b1 || dut.conditioned_clip_start !== (clean_tags == 0))
                $fatal(1,"clip source marker did not align with Clean output at sample %0d",clean_tags);
            selected=$signed(dut.conditioned_pcm);
            if (mode[0]) begin
                product=selected * 32767;
                selected=product >>> 15;
            end
            if (mode[1]) begin
                robot_input_q=selected <<< 8;
                robot_error_q=robot_input_q-robot_dc_q;
                robot_centered=robot_error_q >>> 8;
                robot_value=(robot_phase >= 80) ? -robot_centered : robot_centered;
                if (robot_value > 32767) robot_value=32767;
                else if (robot_value < -32768) robot_value=-32768;
                expected_output[conditioned_count]=16'(robot_value);
                robot_dc_q=robot_dc_q+(robot_error_q >>> 6);
                robot_phase=(robot_phase == 79) ? 0 : robot_phase+1;
            end else begin
                expected_output[conditioned_count]=16'(selected);
            end
            if (conditioned_count >= 4) $fatal(1,"too many conditioned samples");
            conditioned_count++;
            clean_tags++;
        end
        if (check_playback && pcm_out_valid) begin
            if (out_count>=4 || $signed(pcm_out)!==expected_output[out_count])
                $fatal(1,"playback mode=%0d clean=%0d sample=%0d got %0d expected %0d",
                    mode,clean_enable,out_count,$signed(pcm_out),expected_output[out_count]);
            out_count=out_count+1;
        end
    end

    logic signed [15:0] injected_sample;
    task automatic inject_live(input logic signed [15:0] sample_value);
        @(negedge clk); injected_sample=sample_value;
        force dut.live_pcm=injected_sample; force dut.live_pcm_valid=1'b1;
        @(negedge clk); force dut.live_pcm_valid=1'b0;
        repeat(12) @(negedge clk);
    endtask
    task automatic pulse_record;
        @(negedge clk); clip_record_toggle=1;
        @(negedge clk); clip_record_toggle=0;
    endtask
    task automatic play_and_check(input logic [2:0] selected_mode, input logic cleanup_mode);
        @(negedge clk);
        mode=selected_mode;
        clean_enable=cleanup_mode;
        in_count=0; out_count=0; replay_tags=0; clean_tags=0; conditioned_count=0; check_playback=0;
        clip_play_command=1;
        @(negedge clk); clip_play_command=0; check_playback=1;
        for (integer i=0;i<4;i=i+1) inject_live(16'sd0); // Live PCM paces stored replay.
        wait(in_count==4 && out_count==4);
        check_playback=0;
        repeat(20) @(negedge clk);
        if (fir_busy || deadline_misses!=0 || overrun)
            $fatal(1,"Replay mode=%0d clean=%0d failed to drain",selected_mode,cleanup_mode);
        if (dut.playback.pending_pcm !== (expected_output[3] ^ 16'h8000))
            $fatal(1,"PWM did not receive final replay output");
    endtask

    initial begin
        recorded[0]=16'sd10000; recorded[1]=-16'sd5000;
        recorded[2]=16'sd15000; recorded[3]=-16'sd10000;
        repeat(4) @(negedge clk); rst=0;
        coeff_we=1; coeff_addr=0;
        @(negedge clk); coeff_we=0;
        if (dut.fir.coefficients[0]!==16'sh7fff) $fatal(1,"FIR test coefficient did not load");
        pulse_record();
        for (integer i=0;i<4;i=i+1) inject_live(recorded[i]);
        pulse_record();
        repeat(3) @(negedge clk);
        if (clip_recording || !clip_occupied[0] || clip_sample_count!=4)
            $fatal(1,"Audio pipeline did not finalize the recorded clip");
        for (integer i=0;i<4;i=i+1)
            expected_source[i]=ref_mu_decode(ref_mu_encode(recorded[i]));

        enable=1; volume=255; mute=0;
        play_and_check(0,0); // Normal, Clean off: exact decoded PCM.
        play_and_check(1,0); // FIR, Clean off: near-unity one-tap result.
        play_and_check(0,1); // Normal, Clean on: reference-checked cleanup.
        play_and_check(1,1); // FIR, Clean on: same cleanup feeds the FIR.
        play_and_check(2,0); // Robot selection uses the captured sample and independent output valid.
        play_and_check(4,0); // Echo starts dry until its delayed history becomes valid.
        play_and_check(4,0); // Back-to-back replay restarts with a fresh history marker.
        play_and_check(4,1); // Clean's delayed source marker still clears the first Echo sample.
        play_and_check(3,0); // FIR then Robot, checked against an ordered arithmetic model.
        play_and_check(7,0); // FIR→Robot→Echo; first four samples have no delayed contribution.

        $display("PASS tb_audio_clip_pipeline (stacked FIR/Robot/Echo, Clean, clip tags and replay restart)");
        $finish;
    end
    initial begin #1000000; $fatal(1,"clip pipeline watchdog"); end
endmodule
