`timescale 1ns / 1ps
module tb_graphics;
    logic audio_clk=0,pixel_clk=0,audio_reset=1,pixel_reset=1;
    always #5 audio_clk=!audio_clk;
    always #20 pixel_clk=!pixel_clk;
    logic signed [15:0] pcm_in=0,pcm_out=0;
    logic pcm_in_valid=0,pcm_out_valid=0;
    logic [9:0] scanX=0,scanY=0;
    logic scan_hsync=1,scan_vsync=1,scan_vde;
    logic [3:0] red,green,blue;
    logic hsync,vsync,vde;
    logic [15:0] input_level=32768,output_level=16384;
    logic [1:0] mode=1;
    logic [7:0] volume=128;
    logic enable=1,mute=0,debug_source=1;
    graphics_top dut(.*);
    assign scan_vde=scanX<640 && scanY<480;
    integer f,frame_number=0,captured=0;
    integer i;
    initial begin
        repeat(5) @(negedge pixel_clk);audio_reset=0;pixel_reset=0;
        for(i=0;i<256;i=i+1) begin
            @(negedge audio_clk);pcm_in=(i-128)*256;pcm_in_valid=1;
            @(negedge audio_clk);pcm_in_valid=0;
            // Independent processed valid, opposite sign and half amplitude.
            @(negedge audio_clk);pcm_out=-(i-128)*128;pcm_out_valid=1;
            @(negedge audio_clk);pcm_out_valid=0;
        end
    end
    initial begin
        f=$fopen("graphics.ppm","w");$fwrite(f,"P3\n640 480\n255\n");
        wait(!pixel_reset);
        // Drive coordinates on negative edges; inspect registered pixel after positive.
        repeat(2) begin
            for(integer y=0;y<525;y=y+1) begin
                for(integer x=0;x<800;x=x+1) begin
                    @(negedge pixel_clk);scanX=x;scanY=y;
                    scan_hsync=!(x>=656 && x<752);scan_vsync=!(y>=490 && y<492);
                    @(posedge pixel_clk);#1;
                    if(hsync!==scan_hsync || vsync!==scan_vsync || vde!==scan_vde)
                        $fatal(1,"Timing pipeline mismatch");
                    if(!vde && {red,green,blue}!==0) $fatal(1,"Unblanked pixel");
                    if(frame_number==1 && x<640 && y<480) begin
                        $fwrite(f,"%0d %0d %0d\n",red*17,green*17,blue*17);captured=captured+1;
                        if(x==40 && y==34 && dut.ui.character!==7'd86)
                            $fatal(1,"Title glyph missing");
                        if(x==480 && y==34 && dut.ui.character!==7'd83)
                            $fatal(1,"Synthetic debug label missing");
                        if(x==176 && y==327 && {red,green,blue}!==12'h5af)
                            $fatal(1,"Raw signed mapping/BRAM latency wrong");
                        if(x==464 && y==326 && {red,green,blue}!==12'h3da)
                            $fatal(1,"Output signed mapping/independent valid wrong");
                        if(x==180 && y==389 && {red,green,blue}!==12'h35c)
                            $fatal(1,"FIR mode highlight missing");
                        if(x==550 && y==440 && {red,green,blue}!==12'h345)
                            $fatal(1,"Volume meter exceeds half scale");
                        if(x==534 && y==440 && {red,green,blue}!==12'h79f)
                            $fatal(1,"Volume meter below half scale");
                    end
                end
            end
            frame_number=frame_number+1;
        end
        $fclose(f);
        if(captured!=307200) $fatal(1,"Wrong frame size");
        $display("PASS tb_graphics");$finish;
    end
    initial begin #40000000;$fatal(1,"graphics watchdog");end
endmodule
