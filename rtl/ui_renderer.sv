`timescale 1ns / 1ps
// Reuses the Lab 7 combinational 8x16 font_rom; no text framebuffer.
module ui_renderer (
    input logic [9:0] drawX, drawY,
    input logic [1:0] mode,
    input logic mute, enable,
    input logic [15:0] output_level,
    input logic debug_source,
    output logic [11:0] background,
    output logic text_on
);
    logic [6:0] character;
    logic [7:0] font_row;
    integer col, row, meter_segments;
    logic [255:0] text_line;
    font_rom font_rm_instance (.addr({character, drawY[3:0]}), .data(font_row));
    always_comb
    begin
        background = 12'h112;
        text_line = {32{8'd32}};
        col = (int'(drawX) - 64) >>> 3;
        row = drawY >> 4;
        meter_segments = output_level >> 10;
        if (meter_segments > 32) meter_segments = 32;
        if (drawX >= 184 && drawX < 456 &&
            ((drawY >= 88 && drawY < 232) || (drawY >= 264 && drawY < 408)))
            background = 12'h224;
        if (drawX >= 192 && drawX < 448 && (drawY == 160 || drawY == 336))
            background = 12'h445;
        if (drawY >= 416 && drawY < 440)
        begin
            if (drawX >= 64 && drawX < 176) background = (mode == 0) ? 12'h35b : 12'h334;
            if (drawX >= 192 && drawX < 304) background = (mode == 1) ? 12'h35b : 12'h334;
        end
        if (drawY >= 456 && drawY < 468 && drawX >= 192 && drawX < 448)
        begin
            background = 12'h334;
            if (((int'(drawX)-192) >> 3) < meter_segments) background = 12'h4d6;
            if (drawX[2:0] == 7) background = 12'h112;
        end
        if (drawX >= 64 && drawX < 576)
        begin
            case (row)
                1: text_line = "VOICELAB                        ";
                3: text_line = "INPUT - RAW PCM                 ";
                14: text_line = "OUTPUT - PROCESSED PCM          ";
                26: text_line = "  1 NORMAL        2 FIR         ";
                28: text_line = "LEVEL                           ";
                default: text_line = {32{8'd32}};
            endcase
            if (row == 1 && drawX >= 384)
            begin
                text_line = debug_source ? "SYNTHETIC DEBUG                 " : "LIVE AUDIO                      ";
                col = (int'(drawX)-384) >>> 3;
            end
            if (row == 26 && drawX >= 352)
            begin
                text_line = !enable ? "DISABLED                        " : mute ? "MUTED                           " : "ENABLED                         ";
                col = (int'(drawX)-352) >>> 3;
            end
        end
        character = 7'd32;
        if (col >= 0 && col < 32 && drawX >= 64 && drawX < 576)
            character = text_line[(31-col)*8 +: 8];
    end
    assign text_on = font_row[7-drawX[2:0]];
endmodule
