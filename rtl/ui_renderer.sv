`timescale 1ns / 1ps
// 640x480 VoiceLab clip dashboard using the reused Lab 7 8x16 glyph ROM.
module ui_renderer #(parameter bit CLIP_SECONDS_DISPLAY = 0) (
    input logic [9:0] drawX, drawY,
    input logic [1:0] mode, clip_slot, clip_active_slot,
    input logic mute, enable, clean_enable, clip_recording, clip_playing, clip_library_full,
    input logic [7:0] volume,
    input logic [15:0] input_level, output_level,
    input logic [2:0] clip_occupied,
    input logic [29:0] clip_durations,
    input logic debug_source,
    output logic [11:0] background,
    output logic text_on
);
    logic [6:0] character;
    logic [7:0] font_row;
    logic [255:0] text_line;
    integer col, dx, dy, radius_metric, input_radius, output_radius;
    integer slot_row, seconds, hundredths, meter_index, level_segments, volume_segments;

    font_rom font_rm_instance (.addr({character, drawY[3:0]}), .data(font_row));

    function automatic [255:0] make_clip_line(
        input integer slot_id, input logic occupied_flag, input logic selected_flag,
        input logic recording_flag, input logic playing_flag, input logic [9:0] duration
    );
        reg [255:0] line;
        integer s, h;
        begin
            // Fill exact glyph cells. Short packed string literals can be
            // left-padded, shifting every field on some simulators.
            line = {32{8'h20}};
            line[(31-0)*8 +: 8] = 8'd51 + slot_id;
            line[(31-5)*8 +: 32] = "CLIP";
            line[(31-7)*8 +: 8] = 8'd48;
            line[(31-8)*8 +: 8] = 8'd49 + slot_id;
            if (!occupied_flag) begin
                line[(31-14)*8 +: 40] = "EMPTY";
            end else if (CLIP_SECONDS_DISPLAY) begin
                line[(31-10)*8 +: 8] = 8'd48 + (duration / 100);
                line[(31-11)*8 +: 8] = 8'd48 + ((duration / 10) % 10);
                line[(31-12)*8 +: 8] = 8'd48 + (duration % 10);
                line[(31-14)*8 +: 8] = 8'd115;
            end else begin
                s = duration / 100;
                h = duration % 100;
                line[(31-10)*8 +: 8] = 8'd48 + s;
                line[(31-11)*8 +: 8] = 8'd46;
                line[(31-12)*8 +: 8] = 8'd48 + (h / 10);
                line[(31-13)*8 +: 8] = 8'd48 + (h % 10);
                line[(31-15)*8 +: 8] = 8'd115; // s suffix
            end
            if (selected_flag) line[(31-17)*8 +: 8] = 8'd62; // selected row marker
            if (recording_flag) line[(31-17)*8 +: 8] = 8'd82; // R marker
            if (playing_flag) line[(31-17)*8 +: 8] = 8'd62; // playback marker
            return line;
        end
    endfunction

    // Panel positions follow the supplied screenshot: level rings and clips
    // share the upper half; raw/processed traces occupy the two lower panels.
    always_comb begin
        dx = (drawX >= 178) ? int'(drawX)-178 : 178-int'(drawX);
        dy = (drawY >= 112) ? int'(drawY)-112 : 112-int'(drawY);
        radius_metric = (dx > dy) ? dx+(dy>>1) : dy+(dx>>1);
        input_radius = 16 + ((input_level >= 8192) ? 30 : int'(input_level >> 8));
        output_radius = 22 + ((output_level >= 8192) ? 30 : int'(output_level >> 8));
        background = 12'h111;
        if (drawX >= 16 && drawX < 624 && drawY >= 8 && drawY < 472)
            background = 12'h112;

        // Upper left peak-ring panel and right-side clip library.
        if (drawX >= 16 && drawX < 312 && drawY >= 48 && drawY < 176)
            background = 12'h123;
        if (drawX >= 328 && drawX < 624 && drawY >= 48 && drawY < 176)
            background = 12'h123;
        if ((drawX == 16 || drawX == 311) && drawY >= 48 && drawY < 176) background = 12'h789;
        if ((drawY == 48 || drawY == 175) && drawX >= 16 && drawX < 312) background = 12'h789;
        if ((drawX == 328 || drawX == 623) && drawY >= 48 && drawY < 176) background = 12'h789;
        if ((drawY == 48 || drawY == 175) && drawX >= 328 && drawX < 624) background = 12'h789;
        if (drawX >= 344 && drawX < 608 &&
            (drawY == 104 || drawY == 136 || drawY == 168))
            background = 12'h789;
        if (drawX >= 344 && drawX < 608 && drawY >= 80 && drawY < 176) begin
            slot_row = (int'(drawY)-80) / 32;
            if (slot_row >= 0 && slot_row < 3 &&
                ((clip_recording || clip_playing) ? clip_active_slot : clip_slot) == slot_row &&
                ((int'(drawY)-80) % 32) < 28)
                background = 12'h35c;
        end
        // Distinct cyan input and violet output peak rings.
        if (drawX < 312 && drawY < 176) begin
            if (radius_metric >= input_radius && radius_metric < input_radius+3)
                background = 12'h39e;
            if (radius_metric >= output_radius && radius_metric < output_radius+3)
                background = 12'hb7d;
        end

        // Two side-by-side waveform windows with a fine grid.
        if (((drawX >= 16 && drawX < 312) || (drawX >= 328 && drawX < 624)) &&
            drawY >= 176 && drawY < 360) background = 12'h123;
        if (((drawX >= 16 && drawX < 312) || (drawX >= 328 && drawX < 624)) &&
            (drawY == 176 || drawY == 359 || drawX == 16 || drawX == 311 || drawX == 328 || drawX == 623))
            background = 12'h789;
        if (((drawX >= 32 && drawX < 304) || (drawX >= 344 && drawX < 616)) &&
            drawY >= 224 && drawY < 352) begin
            if (drawY == 256 || drawY == 288 || drawY == 320) background = 12'h345;
            if (drawX[5:0] == 32) background = 12'h345;
        end
        // Mode buttons, playback/record state, and keyboard legend.
        if (drawY >= 368 && drawY < 408) begin
            if (drawX >= 16 && drawX < 164) background = (mode == 0) ? 12'h35c : 12'h345;
            if (drawX >= 172 && drawX < 320) background = (mode == 1) ? 12'h35c : 12'h345;
            if (drawX >= 328 && drawX < 624) background = 12'h234;
        end
        if (drawY >= 424 && drawY < 464) begin
            if (drawX >= 16 && drawX < 624) background = 12'h234;
            if ((drawX == 16 || drawX == 623 || drawY == 424 || drawY == 463) && drawX >= 16 && drawX < 624)
                background = 12'h789;
        end
        level_segments = (int'(output_level)*3 + 1023) >> 10;
        volume_segments = (int'(volume) + 15) >> 4;

        col = -1;
        text_line = {32{8'h20}};
        if (drawY[9:4] == 1) begin
            if (drawX < 320) begin col = (int'(drawX)-24) >>> 3; text_line = "VOICE LAB                       "; end
            else begin
                col = (int'(drawX)-440) >>> 3;
                text_line = clip_playing ? "CLIP PLAYBACK                   " :
                            debug_source ? "SYNTHETIC DEBUG                 " : "LIVE AUDIO                      ";
            end
        end
        if (drawY[9:4] == 4) begin
            if (drawX < 312) begin col = (int'(drawX)-32) >>> 3; text_line = "PEAK LEVEL                      "; end
            else begin col = (int'(drawX)-344) >>> 3; text_line = "CLIP LIBRARY                    "; end
        end
        if (drawY[9:4] == 12) begin
            if (drawX < 320) begin col = (int'(drawX)-32) >>> 3; text_line = "INPUT WAVEFORM                  "; end
            else begin col = (int'(drawX)-344) >>> 3; text_line = "OUTPUT WAVEFORM                 "; end
        end
        if (drawY[9:4] == 23) begin
            if (drawX < 176) begin col = (int'(drawX)-24) >>> 3; text_line = "1 NORMAL                        "; end
            else if (drawX < 328) begin col = (int'(drawX)-184) >>> 3; text_line = "2 FIR                           "; end
            else begin
                col = (int'(drawX)-344) >>> 3;
                text_line = clip_recording ? "RECORDING CLIP 01               " :
                            clip_playing ? "PLAYING CLIP 01                 " :
                            clip_library_full ? "LIBRARY FULL                    " :
                            !enable ? "DISABLED - PRESS E              " :
                            mute ? "MUTED                           " :
                            clean_enable ? "CLEAN ON                        " : "CLEAN OFF                       ";
            end
        end
        if (drawY[9:4] == 27) begin
            col = (int'(drawX)-24) >>> 3;
            text_line = "R RECORD / STOP    P PLAY       ";
        end
        if (drawY[9:4] == 28) begin
            col = (int'(drawX)-24) >>> 3;
            text_line = clean_enable ? "C CLEAN ON  X DELETE 3-5 SLOTS  " :
                                       "C CLEAN OFF X DELETE 3-5 SLOTS  ";
        end
        if (drawY >= 80 && drawY < 176 && drawX >= 344 && drawX < 608) begin
            slot_row = (int'(drawY)-80) / 32;
            if (slot_row >= 0 && slot_row < 3 && ((int'(drawY)-80) % 32) < 16) begin
                text_line = make_clip_line(slot_row, clip_occupied[slot_row],
                    ((clip_recording || clip_playing) ? clip_active_slot : clip_slot) == slot_row,
                    clip_recording && clip_active_slot == slot_row, clip_playing && clip_active_slot == slot_row,
                    clip_durations[slot_row*10 +: 10]);
                col = (int'(drawX)-352) >>> 3;
            end
        end
        if (drawY[9:4] == 23 && drawX >= 328) begin
            col = (int'(drawX)-344) >>> 3;
            if (clip_active_slot == 0) begin
                if (clip_recording) text_line = "RECORDING CLIP 01               ";
                else if (clip_playing) text_line = "PLAYING CLIP 01                 ";
            end else if (clip_active_slot == 1) begin
                if (clip_recording) text_line = "RECORDING CLIP 02               ";
                else if (clip_playing) text_line = "PLAYING CLIP 02                 ";
            end else begin
                if (clip_recording) text_line = "RECORDING CLIP 03               ";
                else if (clip_playing) text_line = "PLAYING CLIP 03                 ";
            end
        end
        character = 7'd32;
        if (col >= 0 && col < 32) character = text_line[(31-col)*8 +: 8];
        text_on = font_row[7-drawX[2:0]];
    end
endmodule
