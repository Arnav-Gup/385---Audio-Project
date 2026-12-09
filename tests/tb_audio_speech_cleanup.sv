`timescale 1ns / 1ps
module tb_audio_speech_cleanup;
    logic clk=0, rst=1, clean_enable=0, sample_valid=0;
    logic signed [15:0] sample_in=0;
    wire signed [15:0] sample_out;
    wire output_valid;
    always #5 clk=~clk;

    audio_speech_cleanup dut(.*);

    task automatic send_and_check(input logic signed [15:0] value,
                                  input logic clean, input logic compare_exact,
                                  input logic signed [15:0] expected);
        @(negedge clk); sample_in=value; clean_enable=clean; sample_valid=1;
        @(posedge clk); #1;
        if (output_valid) $fatal(1,"Cleanup output arrived too early");
        sample_valid=0;
        repeat (2) begin
            @(posedge clk); #1;
            if (output_valid) $fatal(1,"Cleanup output arrived before three-cycle latency");
        end
        @(posedge clk); #1;
        if (!output_valid || (compare_exact && sample_out !== expected))
            $fatal(1,"Cleanup value=%0d clean=%0b got %0d expected %0d",value,clean,sample_out,expected);
        @(posedge clk); #1;
        if (output_valid) $fatal(1,"Cleanup output_valid was not a single-cycle pulse");
    endtask

    integer signed last_clean;
    initial begin
        repeat (3) @(negedge clk); rst=0;
        // Dry mode must preserve every signed PCM code, including both limits.
        send_and_check(-16'sd32768,0,1,-16'sd32768);
        send_and_check(16'sd32767,0,1,16'sd32767);
        send_and_check(-16'sd12345,0,1,-16'sd12345);
        send_and_check(16'sd23456,0,1,16'sd23456);

        // Constant offset should decay toward zero after the DC tracker settles.
        for (int i=0;i<260;i++) send_and_check(16'sd10000,1,0,16'sd0);
        last_clean=$signed(sample_out);
        if (last_clean < -20 || last_clean > 20)
            $fatal(1,"DC offset was not substantially removed: %0d",last_clean);

        // A Nyquist-rate alternation should be attenuated by the -6 dB shelf.
        for (int i=0;i<400;i++) begin
            if ((i & 1)==0) send_and_check(16'sd12000,1,0,16'sd0);
            else send_and_check(-16'sd12000,1,0,16'sd0);
        end
        last_clean=$signed(sample_out);
        if (last_clean < -8000 || last_clean > -4000)
            $fatal(1,"Treble shelf gain outside expected range: %0d",last_clean);

        // A fast full-scale step after the DC tracker settles must saturate
        // instead of wrapping on the signed 16-bit output conversion.
        for (int i=0;i<400;i++) send_and_check(-16'sd32768,1,0,16'sd0);
        send_and_check(16'sd32767,1,0,16'sd0);
        if ($signed(sample_out) !== 16'sd32767)
            $fatal(1,"Positive cleanup transient did not saturate");
        for (int i=0;i<400;i++) send_and_check(16'sd32767,1,0,16'sd0);
        send_and_check(-16'sd32768,1,0,16'sd0);
        if ($signed(sample_out) !== -16'sd32768)
            $fatal(1,"Negative cleanup transient did not saturate");
        $display("PASS tb_audio_speech_cleanup (dry exact, latency, DC and treble behavior)");
        $finish;
    end
    initial begin #1000000; $fatal(1,"Cleanup test watchdog"); end
endmodule
