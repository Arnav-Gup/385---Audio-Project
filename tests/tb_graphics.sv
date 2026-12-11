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
    logic [2:0] mode=5, playback_speed=5;
    logic [7:0] volume=128;
    logic enable=1,mute=0,clean_enable=1,noise_inject_enable=0,lms_cancel_enable=0,compress_enable=1,reverb_enable=1,debug_source=0;
    logic [1:0] clip_slot=0;
    logic [1:0] clip_active_slot=0;
    logic [2:0] clip_occupied=3'b011;
    logic clip_recording=0,clip_playing=1,clip_library_full=0;
    logic [29:0] clip_durations={10'd0,10'd132,10'd184};
    graphics_top dut(.*);
    assign scan_vde=scanX<640 && scanY<480;
    integer f,frame_number=0,captured=0;
    integer i, visualizer_pixels=0;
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
        repeat(3) begin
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
                        if(dut.particle_on) begin
                            visualizer_pixels++;
                            if(x<24 || x>=304 || y<54 || y>=138)
                                $fatal(1,"Visualizer painted outside its panel");
                        end
                        if(x==164 && y==96 && (!dut.particle_on || dut.particles.smooth_amplitude==0))
                            $fatal(1,"PCM did not drive the shape through the HDMI snapshot");
                        if(x==24 && y==20 && dut.ui.character!==7'd86)
                            $fatal(1,"Title glyph missing");
                        if(x==440 && y==20 && dut.ui.character!==7'd67)
                            $fatal(1,"Clip playback title missing");
                        if(x==176 && y==288 && {red,green,blue}!==12'h5af)
                            $fatal(1,"Raw signed mapping/BRAM latency wrong");
                        if(x==464 && y==288 && {red,green,blue}!==12'h3da)
                            $fatal(1,"Output signed mapping/independent valid wrong");
                        if(x==200 && y==380 && {red,green,blue}!==12'h35c)
                            $fatal(1,"FIR highlight missing in stacked frame");
                        if(x==500 && y==380 && {red,green,blue}!==12'h35c)
                            $fatal(1,"Echo mode highlight missing");
                        if(x==232 && y==176 && dut.ui.character!==7'd49)
                            $fatal(1,"Stacked HDMI frame should show 1.75x clip speed");
                        if(x==198 && y==184 && {red,green,blue}!==12'h39e)
                            $fatal(1,"1.75x speed bar should show six active segments");
                        if(x==352 && y==80 && dut.ui.character!==7'd51)
                            $fatal(1,"Clip 01 row/highlight missing");
                        if(x==352 && y==80 && {red,green,blue}!==12'h35c)
                            $fatal(1,"Active clip 01 row is not highlighted");
                        if(x==24 && y==400 && dut.ui.character!==7'd80)
                            $fatal(1,"Playing status missing");
                        if(x==24 && y==432 && dut.ui.character!==7'd82)
                            $fatal(1,"R record legend glyph missing");
                        if(x==144 && y==432 && dut.ui.character!==7'd80)
                            $fatal(1,"P playback legend glyph missing");
                        if(x==200 && y==432 && dut.ui.character!==7'd83)
                            $fatal(1,"P stop legend glyph missing");
                        if(x==328 && y==432 && dut.ui.character!==7'd86)
                            $fatal(1,"V compressor legend glyph missing");
                        if(x==392 && y==432 && dut.ui.character!==7'd88)
                            $fatal(1,"X delete legend glyph missing");
                        if(x==416 && y==400 && dut.ui.character!==7'd67)
                            $fatal(1,"Clean state is missing from the independent HDMI status row");
                        if(x==440 && y==400 && dut.ui.character!==7'd78)
                            $fatal(1,"Clean ON state did not cross into the HDMI frame snapshot");
                        if(frame_number==1 && x==368 && y==400 &&
                           (dut.frame_metadata[91] !== 1'b1 || dut.ui.character !== 7'd78))
                            $fatal(1,"Compressor ON state is missing from the coherent HDMI snapshot");
                        if(frame_number==1 && x==456 && y==400 &&
                           (dut.frame_metadata[92] !== 1'b1 || dut.ui.character !== 7'd84))
                            $fatal(1,"Reverb ON state is missing from the coherent HDMI snapshot");
                        if(frame_number==2 && x==368 && y==400 &&
                           (dut.frame_metadata[91] !== 1'b0 || dut.ui.character !== 7'd70))
                            $fatal(1,"Compressor OFF state is missing from the coherent HDMI snapshot");
                    end
                    if(frame_number==2 && x==480 && y==400 &&
                       (dut.frame_metadata[92] !== 1'b0 || dut.ui.character !== 7'd70))
                        $fatal(1,"Reverb OFF state is missing from the coherent HDMI snapshot");
                end
            end
            frame_number=frame_number+1;
            if(frame_number==1) begin compress_enable=0; reverb_enable=0; end
        end
        $fclose(f);
        if(visualizer_pixels<500) $fatal(1,"Missing visualizer pixels");
        if(captured!=307200) $fatal(1,"Wrong frame size");
        $display("PASS tb_graphics");$finish;
    end
    initial begin #60000000;$fatal(1,"graphics watchdog");end
endmodule
