`timescale 1ns / 1ps
module tb_video_timing;
    logic pixel_clk=0,reset=1,hs,vs,active_nblank,sync;
    logic [9:0] drawX,drawY;
    integer visible=0,low_hs=0,low_vs=0;
    always #20 pixel_clk=!pixel_clk;
    voicelab_vga_controller dut(.*);
    initial begin
        repeat(3) @(negedge pixel_clk);reset=0;
        for(integer y=0;y<525;y=y+1) begin
            for(integer x=0;x<800;x=x+1) begin
                if(drawX!==x || drawY!==y) $fatal(1,"Video counter position");
                if(active_nblank !== (x<640 && y<480)) $fatal(1,"Active video bounds");
                if(hs !== !(x>=656 && x<752) || vs !== !(y>=490 && y<492)) $fatal(1,"Sync position");
                visible=visible+active_nblank;low_hs=low_hs+!hs;low_vs=low_vs+!vs;
                @(negedge pixel_clk);
            end
        end
        if(drawX!==0 || drawY!==0 || visible!=307200 || low_hs!=50400 || low_vs!=1600)
            $fatal(1,"Frame count/wrap");
        $display("PASS tb_video_timing");$finish;
    end
endmodule
