`timescale 1ns / 1ps
module tb_ui_renderer;
    logic [9:0] drawX=0, drawY=0;
    logic [1:0] mode=1, clip_slot=0, clip_active_slot=2;
    logic mute=0, enable=1, clip_recording=0, clip_playing=1, clip_library_full=0;
    logic [7:0] volume=128;
    logic [15:0] input_level=1000, output_level=2000;
    logic [2:0] clip_occupied=3'b101;
    logic [29:0] clip_durations={10'd0,10'd184,10'd400};
    logic debug_source=0;
    wire [11:0] background;
    wire text_on;
    ui_renderer dut(.*);
    initial begin
        drawX=440; drawY=20; #1;
        if (dut.character!==7'd67) $fatal(1,"Playing title should say CLIP PLAYBACK");
        drawX=344; drawY=380; #1;
        if (dut.character!==7'd80) $fatal(1,"Status should identify playback");
        drawX=184; drawY=368; #1;
        if (dut.character!==7'd50) $fatal(1,"FIR mode button should start on a glyph boundary");
        drawX=200; drawY=368; #1;
        if (dut.character!==7'd70) $fatal(1,"FIR mode label glyph is missing");
        drawX=352; drawY=152; #1;
        if (background!==12'h35c) $fatal(1,"Active clip row should stay highlighted despite another selection");
        drawX=432; drawY=80; #1;
        if (dut.character!==7'd52) $fatal(1,"Four-second duration seconds digit missing");
        drawX=440; drawY=80; #1;
        if (dut.character!==7'd46) $fatal(1,"Duration decimal point missing");
        drawX=456; drawY=80; #1;
        if (dut.character!==7'd48) $fatal(1,"Duration hundredths missing");
        drawX=432; drawY=112; #1;
        if (dut.character!==7'd69) $fatal(1,"Empty clip label missing");
        drawX=24; drawY=436; #1;
        if (dut.character!==7'd82) $fatal(1,"R record legend missing");
        drawX=176; drawY=436; #1;
        if (dut.character!==7'd80) $fatal(1,"P playback legend missing");
        drawX=24; drawY=452; #1;
        if (dut.character!==7'd88) $fatal(1,"X delete legend missing");
        drawX=472; drawY=80; #1;
        if (dut.character!==7'd115) $fatal(1,"Duration suffix must remain before playback marker");
        drawX=488; drawY=152; #1;
        if (dut.character!==7'd62) $fatal(1,"Playback marker should follow duration suffix");
        clip_playing=0; clip_recording=0; drawX=440; drawY=20; #1;
        if (dut.character!==7'd76) $fatal(1,"Idle live title should say LIVE AUDIO");
        $display("PASS tb_ui_renderer");
        $finish;
    end
endmodule
