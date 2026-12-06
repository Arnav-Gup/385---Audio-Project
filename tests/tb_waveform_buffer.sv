`timescale 1ns / 1ps
module tb_waveform_buffer;
    logic audio_clk=0, pixel_clk=0, audio_reset=1, pixel_reset=1;
    always #5 audio_clk=!audio_clk;
    always #17 pixel_clk=!pixel_clk;
    logic signed [15:0] sample_in=0, rd_data;
    logic sample_valid=0, frame_start=0, snapshot_valid;
    logic [7:0] rd_addr=0;
    waveform_buffer dut(.*);
    task automatic sample(input integer value);
        @(negedge audio_clk); sample_in=value; sample_valid=1;
        @(negedge audio_clk); sample_valid=0;
        repeat(value & 3) @(negedge audio_clk);
    endtask
    task automatic frame;
        repeat(5) @(negedge pixel_clk);
        frame_start=1; @(negedge pixel_clk); frame_start=0;
        repeat(5) @(negedge audio_clk);
    endtask
    task automatic check_bank(input integer offset);
        for(integer i=0;i<256;i=i+1) begin
            @(negedge pixel_clk); rd_addr=i;
            @(negedge pixel_clk);
            if(rd_data !== 16'(offset+i)) $fatal(1,"Snapshot i=%0d got=%0d expected=%0d",i,rd_data,offset+i);
        end
    endtask
    initial begin
        repeat(4) @(negedge pixel_clk); audio_reset=0; pixel_reset=0;
        if(snapshot_valid) $fatal(1,"Uninitialized snapshot marked valid");
        for(integer i=0;i<256;i=i+1) sample(i-128);
        // No frame acknowledgement: all these visualization samples must drop.
        for(integer i=0;i<300;i=i+1) sample(12345);
        if(snapshot_valid) $fatal(1,"Snapshot changed before frame boundary");
        frame(); if(!snapshot_valid) $fatal(1,"No snapshot published");
        check_bank(-128);
        // Filling bank 1 must not change bank 0 displayed pixels.
        for(integer i=0;i<256;i=i+1) sample(i+1000);
        check_bank(-128);
        frame(); check_bank(1000);
        for(integer i=0;i<256;i=i+1) sample(i-2000);
        check_bank(1000); frame(); check_bank(-2000);
        audio_reset=1; pixel_reset=1;
        repeat(5) @(negedge pixel_clk);
        if(snapshot_valid) $fatal(1,"Reset did not invalidate display");
        audio_reset=0; pixel_reset=0;
        for(integer i=0;i<256;i=i+1) sample(i+2000);
        frame(); check_bank(2000);
        $display("PASS tb_waveform_buffer"); $finish;
    end
    initial begin #1000000; $fatal(1,"snapshot watchdog"); end
endmodule
