`timescale 1ns / 1ps
// 640x480 VoiceLab dashboard, using the Lab 7 8x16 glyph ROM.
module ui_renderer (
    input logic [9:0] drawX, drawY,
    input logic [1:0] mode,
    input logic mute, enable,
    input logic [7:0] volume,
    input logic [15:0] input_level, output_level,
    input logic debug_source,
    output logic [11:0] background,
    output logic text_on
);
    logic [6:0] character;
    logic [7:0] font_row;
    logic [255:0] text_line;
    integer col, dx, dy, radius_metric, inner_radius, outer_radius;
    integer level_segments, volume_segments, meter_index;

    font_rom font_rm_instance (.addr({character, drawY[3:0]}), .data(font_row));

    // Approximate a circle with an octagon. Both radii follow real peak PCM.
    always_comb
    begin
        dx = (drawX >= 320) ? int'(drawX)-320 : 320-int'(drawX);
        dy = (drawY >= 145) ? int'(drawY)-145 : 145-int'(drawY);
        radius_metric = (dx > dy) ? dx+(dy>>1) : dy+(dx>>1);
        inner_radius = 18 + ((input_level >= 8192) ? 32 : int'(input_level >> 8));
        outer_radius = 56 + ((output_level >= 8192) ? 32 : int'(output_level >> 8));

        background = 12'h111;
        if (drawX >= 16 && drawX < 624 && drawY >= 12 && drawY < 468)
            background = 12'h112;
        if (drawX >= 32 && drawX < 608 && drawY >= 54 && drawY < 236)
        begin
            background = 12'h123;
            if (radius_metric >= inner_radius && radius_metric < inner_radius+3)
                background = 12'h79f;
            if (radius_metric >= outer_radius && radius_metric < outer_radius+3)
                background = 12'hb7d;
        end
        if (((drawX >= 32 && drawX < 312) || (drawX >= 328 && drawX < 608)) &&
            drawY >= 244 && drawY < 376)
            background = 12'h234;
        if (((drawX >= 48 && drawX < 304) || (drawX >= 336 && drawX < 592)) &&
            drawY >= 282 && drawY <= 370)
        begin
            if (drawY == 326) background = 12'h456;
            else if (drawY == 294 || drawY == 358 || drawX[5:0] == 48)
                background = 12'h345;
        end
        if (drawY >= 386 && drawY < 420)
        begin
            if (drawX >= 32 && drawX < 168) background = (mode == 0) ? 12'h35c : 12'h345;
            if (drawX >= 176 && drawX < 312) background = (mode == 1) ? 12'h35c : 12'h345;
            if (drawX >= 328 && drawX < 608) background = 12'h234;
        end

        // Peak is expanded for speech: all 24 bars at 8192 (/4 full scale).
        // Ceiling makes the first bar usable even with quiet microphone input.
        level_segments = (int'(output_level)*3 + 1023) >> 10;
        volume_segments = (int'(volume) + 15) >> 4;
        meter_index = (int'(drawX)-160) >> 3;
        if (drawY >= 439 && drawY < 450)
        begin
            if (drawX >= 160 && drawX < 352 && drawX[2:0] != 7)
                background = (meter_index < level_segments) ? 12'h3da : 12'h345;
            if (drawX >= 480 && drawX < 608 && drawX[2:0] != 7)
                background = ((int'(drawX)-480)/8 < volume_segments) ? 12'h79f : 12'h345;
        end

        col = -1;
        text_line = {32{8'h20}};
        if (drawY[9:4] == 2)
        begin
            if (drawX < 256)
            begin col = (int'(drawX)-40) >>> 3; text_line = "VOICE LAB                       "; end
            else
            begin
                col = (int'(drawX)-480) >>> 3;
                text_line = debug_source ? "SYNTHETIC DEBUG                 " : "LIVE AUDIO                      ";
            end
        end
        if (drawY[9:4] == 16)
        begin
            if (drawX < 320)
            begin col = (int'(drawX)-48) >>> 3; text_line = "INPUT WAVEFORM                  "; end
            else
            begin col = (int'(drawX)-344) >>> 3; text_line = "OUTPUT WAVEFORM                 "; end
        end
        if (drawY[9:4] == 5)
        begin
            if (drawX < 176)
            begin col = (int'(drawX)-48) >>> 3; text_line = "INPUT PEAK                      "; end
            else if (drawX >= 496)
            begin col = (int'(drawX)-496) >>> 3; text_line = "OUTPUT PEAK                     "; end
        end
        if (drawY[9:4] == 25)
        begin
            if (drawX < 176)
            begin col = (int'(drawX)-64) >>> 3; text_line = "1 NORMAL                        "; end
            else if (drawX < 328)
            begin col = (int'(drawX)-216) >>> 3; text_line = "2 FIR                           "; end
            else
            begin
                col = (int'(drawX)-352) >>> 3;
                text_line = !enable ? "PLAYBACK DISABLED               " :
                            mute ? "PLAYBACK MUTED                  " : "PLAYBACK ENABLED                ";
            end
        end
        if (drawY[9:4] == 27)
        begin
            if (drawX < 160)
            begin col = (int'(drawX)-40) >>> 3; text_line = "OUTPUT LEVEL                    "; end
            else if (drawX >= 400 && drawX < 480)
            begin col = (int'(drawX)-408) >>> 3; text_line = "VOLUME                          "; end
        end
        character = 7'd32;
        if (col >= 0 && col < 32) character = text_line[(31-col)*8 +: 8];
    end
    assign text_on = font_row[7-drawX[2:0]];
endmodule
