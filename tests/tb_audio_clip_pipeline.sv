`timescale 1ns / 1ps
// Exercises stored samples through the integrated source mux, FIR and PWM path.
module tb_audio_clip_pipeline;
    logic clk=0, rst=1;
    always #5 clk=~clk;
    logic enable=0, mute=0, coeff_we=0;
    logic [1:0] mode=1;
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
        .PWM_W(4)
    ) dut (.*);

    logic signed [15:0] recorded[0:3];
    logic signed [15:0] expected_source[0:3], expected_output[0:3];
    integer in_count=0, out_count=0;
    logic check_playback=0;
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
    always @(posedge clk) begin
        #1;
        if (check_playback && pcm_in_valid) begin
            if (in_count>=4 || $signed(pcm_in)!==expected_source[in_count])
                $fatal(1,"clip source %0d got %0d expected %0d",in_count,$signed(pcm_in),expected_source[in_count]);
            in_count=in_count+1;
        end
        if (check_playback && pcm_out_valid) begin
            if (out_count>=4 || $signed(pcm_out)!==expected_output[out_count])
                $fatal(1,"FIR replay result %0d got %0d expected %0d",out_count,$signed(pcm_out),expected_output[out_count]);
            out_count=out_count+1;
        end
    end
    task inject_live(input logic signed [15:0] sample_value);
        @(negedge clk); force dut.live_pcm=sample_value; force dut.live_pcm_valid=1'b1;
        @(negedge clk); force dut.live_pcm_valid=1'b0;
        repeat(12) @(negedge clk);
    endtask
    task automatic pulse_record;
        @(negedge clk); clip_record_toggle=1;
        @(negedge clk); clip_record_toggle=0;
    endtask

    initial begin
        recorded[0]=16'sd10000; recorded[1]=-16'sd5000;
        recorded[2]=16'sd15000; recorded[3]=-16'sd10000;
        repeat(4) @(negedge clk); rst=0;
        // Program one near-unity tap while disabled; all other taps are absent.
        coeff_we=1; coeff_addr=0;
        @(negedge clk); coeff_we=0;
        if (dut.fir.coefficients[0]!==16'sh7fff) $fatal(1,"FIR test coefficient did not load");
        pulse_record();
        for (integer i=0;i<4;i=i+1) inject_live(recorded[i]);
        pulse_record();
        repeat(3) @(negedge clk);
        if (clip_recording || !clip_occupied[0] || clip_sample_count!=4)
            $fatal(1,"Audio pipeline did not finalize the recorded clip");
        for (integer i=0;i<4;i=i+1) begin
            expected_source[i]=ref_mu_decode(ref_mu_encode(recorded[i]));
            expected_output[i]=16'(($signed(expected_source[i]) * 32767) >>> 15);
        end

        enable=1; mode=1; volume=255; mute=0;
        @(negedge clk); clip_play_command=1;
        @(negedge clk); clip_play_command=0;
        check_playback=1;
        for (integer i=0;i<4;i=i+1) inject_live(16'sd0); // Live PCM valid pulses pace playback.
        wait(in_count==4 && out_count==4);
        check_playback=0;
        repeat(20) @(negedge clk);
        if (fir_busy || deadline_misses!=0 || overrun)
            $fatal(1,"Replay/FIR pipeline did not drain cleanly");
        if (dut.playback.pending_pcm !== (expected_output[3] ^ 16'h8000))
            $fatal(1,"PWM did not receive the final FIR replay sample");
        // Replaying the same occupied slot must restart from address zero and
        // drain the FIR/PWM path again without any deadline misses.
        in_count=0; out_count=0;
        @(negedge clk); clip_play_command=1;
        @(negedge clk); clip_play_command=0; check_playback=1;
        for (integer i=0;i<4;i=i+1) inject_live(16'sd0);
        wait(in_count==4 && out_count==4);
        check_playback=0;
        repeat(20) @(negedge clk);
        if (fir_busy || deadline_misses!=0 || overrun || in_count!=4 || out_count!=4)
            $fatal(1,"Repeated clip replay did not restart and drain cleanly");
        $display("PASS tb_audio_clip_pipeline (stored PCM -> FIR -> PWM, no deadline misses)");
        $finish;
    end
    initial begin #1000000; $fatal(1,"clip pipeline watchdog"); end
endmodule
