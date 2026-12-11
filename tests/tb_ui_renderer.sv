`timescale 1ns / 1ps
module tb_ui_renderer;
    logic [9:0] drawX=0, drawY=0;
    logic [2:0] mode=1, playback_speed=2;
    logic [1:0] clip_slot=0, clip_active_slot=2;
    logic mute=0, enable=1, clean_enable=0, noise_inject_enable=0, lms_cancel_enable=0, compress_enable=0, reverb_enable=0;
    logic clip_recording=0, clip_playing=1, clip_library_full=0;
    logic [7:0] volume=128;
    logic [15:0] input_level=1000, output_level=2000;
    logic [2:0] clip_occupied=3'b101;
    logic [29:0] clip_durations={10'd0,10'd184,10'd400};
    logic debug_source=0;
    wire [11:0] background;
    wire text_on;
    ui_renderer #(.CLIP_SECONDS_DISPLAY(1)) dut(.*);
    wire [11:0] legacy_background;
    wire legacy_text_on;
    ui_renderer #(.CLIP_SECONDS_DISPLAY(0)) legacy_ui (
        .drawX(drawX), .drawY(drawY), .mode(mode), .playback_speed(playback_speed), .clip_slot(clip_slot), .clip_active_slot(clip_active_slot),
        .mute(mute), .enable(enable), .clean_enable(clean_enable), .noise_inject_enable(noise_inject_enable),
        .lms_cancel_enable(lms_cancel_enable), .compress_enable(compress_enable), .reverb_enable(reverb_enable),
        .clip_recording(clip_recording), .clip_playing(clip_playing),
        .clip_library_full(clip_library_full), .volume(volume), .input_level(input_level), .output_level(output_level),
        .clip_occupied(clip_occupied), .clip_durations(clip_durations), .debug_source(debug_source),
        .background(legacy_background), .text_on(legacy_text_on)
    );
    initial begin
        drawX=440; drawY=20; #1;
        if (dut.character!==7'd67) $fatal(1,"Playing title should say CLIP PLAYBACK");
        drawX=24; drawY=400; #1;
        if (dut.character!==7'd80) $fatal(1,"Status should identify playback");
        drawX=368; #1;
        if (dut.character!==7'd70) $fatal(1,"V COMP OFF should be visible when compression is disabled");
        compress_enable=1; drawX=368; #1;
        if (dut.character!==7'd78) $fatal(1,"V COMP ON should be visible when compression is enabled");
        compress_enable=0;
        clean_enable=0; noise_inject_enable=1; lms_cancel_enable=1; drawX=456; drawY=400; #1;
        if (dut.character!==7'd78) $fatal(1,"Noise status must show N when demo noise is enabled");
        drawX=496; #1;
        if (dut.character!==7'd65) $fatal(1,"LMS status must show A when cancellation is requested");
        noise_inject_enable=0; lms_cancel_enable=1; drawX=512; #1;
        if (dut.character!==7'd65) $fatal(1,"LMS no-reference state must remain visible when noise is disabled");
        reverb_enable=1; drawX=576; #1;
        if (dut.character!==7'd84) $fatal(1,"Reverb state must be visible in the status strip");
        drawX=416; #1; if (legacy_ui.character!==7'd67) $fatal(1,"16 kHz UI must retain its Clean-only status");
        noise_inject_enable=0; lms_cancel_enable=0;
        drawX=176; drawY=368; #1;
        if (dut.character!==7'd50) $fatal(1,"FIR mode button should start on a glyph boundary");
        drawX=192; drawY=368; #1;
        if (dut.character!==7'd70) $fatal(1,"FIR mode label glyph is missing");
        drawX=180; drawY=380; #1;
        if (background!==12'h35c) $fatal(1,"FIR highlight missing");
        mode=2; drawX=328; drawY=368; #1;
        if (dut.character!==7'd54) $fatal(1,"Robot mode label glyph is missing");
        drawX=340; drawY=380; #1;
        if (background!==12'h35c) $fatal(1,"Robot highlight missing");
        mode=4; drawX=488; drawY=368; #1;
        if (dut.character!==7'd55) $fatal(1,"Echo mode label glyph is missing");
        drawX=500; drawY=380; #1;
        if (background!==12'h35c) $fatal(1,"Echo highlight missing");
        mode=1;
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
        drawX=24; drawY=432; #1;
        if (dut.character!==7'd82) $fatal(1,"R record legend missing");
        drawX=144; drawY=432; #1;
        if (dut.character!==7'd80) $fatal(1,"P playback legend missing");
        drawX=200; #1;
        if (dut.character!==7'd83) $fatal(1,"P stop legend missing");
        drawX=144; drawY=448; #1;
        if (legacy_ui.character!==7'd84) $fatal(1,"16 kHz footer should advertise the T reverb toggle, got %0d", legacy_ui.character);
        drawX=416; drawY=400; #1;
        if (dut.character!==7'd67) $fatal(1,"Clean state must appear independently in the status row");
        drawX=440; drawY=400; #1;
        if (dut.character!==7'd70) $fatal(1,"Clean OFF state missing during playback");
        clean_enable=1; drawX=440; drawY=400; #1;
        if (dut.character!==7'd78) $fatal(1,"Clean ON state missing during playback");
        drawX=328; drawY=432; #1;
        if (dut.character!==7'd86) $fatal(1,"V compressor key hint missing");
        drawX=392; #1;
        if (dut.character!==7'd88) $fatal(1,"X delete legend missing");
        drawX=472; drawY=80; #1;
        if (dut.character!==7'd115) $fatal(1,"Duration suffix must remain before playback marker");
        drawX=592; drawY=152; #1;
        if (dut.character!==7'd62) $fatal(1,"Playback marker should follow duration suffix");
        clip_playing=0; clip_recording=0; drawX=440; drawY=20; #1;
        if (dut.character!==7'd76) $fatal(1,"Idle live title should say LIVE AUDIO");
        drawX=152; drawY=64; #1;
        if (dut.character!==7'd73) $fatal(1,"Distinct INPUT PEAK label missing");
        drawX=152; drawY=96; #1;
        if (dut.character!==7'd79) $fatal(1,"Distinct OUTPUT PEAK label missing");
        output_level=32768; volume=128; drawX=138; drawY=145; #1;
        if (background!==12'h4e8) $fatal(1,"Output level meter should be green and full-scale");
        drawX=280; drawY=160; #1;
        if (dut.character!==7'd50) $fatal(1,"Volume number should show 128");
        drawX=32; drawY=176; #1; if (dut.character!==7'd83) $fatal(1,"Speed label missing");
        drawX=232; drawY=176; #1; if (dut.character!==7'd49) $fatal(1,"Default speed must display 1.00x");
        playback_speed=0; drawX=232; drawY=176; #1;
        if (dut.character!==7'd48) $fatal(1,"0.50x speed label missing");
        playback_speed=6; drawX=232; drawY=176; #1;
        if (dut.character!==7'd50) $fatal(1,"2.00x speed label missing");
        drawX=288; drawY=160; #1;
        if (dut.character!==7'd56) $fatal(1,"Volume number should end in 8");
        volume=0; drawX=272; drawY=160; #1;
        if (dut.character!==7'd48) $fatal(1,"Volume zero value missing");
        drawX=280; drawY=160; #1;
        if (dut.character!==7'd48) $fatal(1,"Volume zero tens digit missing");
        drawX=288; drawY=160; #1;
        if (dut.character!==7'd48) $fatal(1,"Volume zero units digit missing");
        volume=255; drawX=272; drawY=160; #1;
        if (dut.character!==7'd50) $fatal(1,"Volume 255 value missing");
        drawX=280; drawY=160; #1;
        if (dut.character!==7'd53) $fatal(1,"Volume 255 tens digit missing");
        drawX=288; drawY=160; #1;
        if (dut.character!==7'd53) $fatal(1,"Volume 255 units digit missing");
        $display("PASS tb_ui_renderer");
        $finish;
    end
endmodule
