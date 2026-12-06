`timescale 1ns / 1ps
module tb_audio_level;
    logic clk=0,reset=1,sample_valid=0;
    logic signed [15:0] sample_in=0;
    logic [15:0] level;
    always #5 clk=!clk;
    audio_level #(.WINDOW_SAMPLES(4)) dut(.*);
    task automatic sample(input integer value);
        @(negedge clk); sample_in=value; sample_valid=1;
        @(negedge clk); sample_valid=0;
        repeat(2) @(negedge clk);
    endtask
    initial begin
        repeat(3) @(negedge clk); reset=0;
        sample(0);sample(12);sample(-12);
        if(level !== 0) $fatal(1,"Early window update");
        sample(-32768); if(level !== 32768) $fatal(1,"Last/min-negative peak lost");
        sample(0);sample(0);sample(0);sample(0);
        if(level !== 0) $fatal(1,"Stale peak");
        sample(-42);sample(42);sample(1);sample(2);
        if(level !== 42) $fatal(1,"Signed peak mismatch");
        $display("PASS tb_audio_level");$finish;
    end
endmodule
