`timescale 1ns / 1ps
// Stress publication with a pixel clock faster than the audio clock. The last
// staged RAM write must commit BEFORE the request can release the snapshot.
module tb_waveform_fast;
    logic audio_clk=0,pixel_clk=0,audio_reset=1,pixel_reset=1;
    always #5 audio_clk=!audio_clk;
    always #1 pixel_clk=!pixel_clk;
    logic signed [15:0] sample_in=0,rd_data;
    logic sample_valid=0,frame_start=1,snapshot_valid;
    logic [7:0] rd_addr=255;
    waveform_buffer dut(.*);
    initial begin
        repeat(4) @(negedge audio_clk);audio_reset=0;pixel_reset=0;
        for(integer i=0;i<256;i=i+1) begin
            @(negedge audio_clk);sample_in=i;sample_valid=1;
        end
        @(negedge audio_clk);sample_valid=0;
        wait(snapshot_valid);
        repeat(2) @(negedge pixel_clk);
        if(rd_data !== 16'd255) $fatal(1,"Published before final RAM write");
        $display("PASS tb_waveform_fast");$finish;
    end
    initial begin #10000;$fatal(1,"Fast snapshot watchdog");end
endmodule
