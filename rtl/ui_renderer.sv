`timescale 1ns / 1ps
// 640x480 VoiceLab clip dashboard using the reused Lab 7 8x16 glyph ROM.
module ui_renderer #(parameter bit CLIP_SECONDS_DISPLAY = 0) (
    input logic [9:0] drawX, drawY,
    input logic [2:0] mode, playback_speed,
    input logic [1:0] clip_slot, clip_active_slot,
    input logic mute, enable, clean_enable, noise_inject_enable, lms_cancel_enable, compress_enable, reverb_enable,
    input logic clip_recording, clip_playing, clip_library_full,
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
    integer slot_row, seconds, hundredths, meter_index, level_segments, volume_segments, speed_segments;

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
                line[(31-11)*8 +: 8] = 8'd46;
                line[(31-12)*8 +: 8] = 8'd48 + ((duration / 10) % 10);
                line[(31-13)*8 +: 8] = 8'd48 + (duration % 10);
                line[(31-15)*8 +: 8] = 8'd115;
            end else begin
                s = duration / 100;
                h = duration % 100;
                line[(31-10)*8 +: 8] = 8'd48 + s;
                line[(31-11)*8 +: 8] = 8'd46;
                line[(31-12)*8 +: 8] = 8'd48 + (h / 10);
                line[(31-13)*8 +: 8] = 8'd48 + (h % 10);
                line[(31-15)*8 +: 8] = 8'd115; // s suffix
            end
            if (selected_flag) line[(31-30)*8 +: 8] = 8'd62; // selected marker at far right
            if (recording_flag) line[(31-30)*8 +: 8] = 8'd82; // R marker
            if (playing_flag) line[(31-30)*8 +: 8] = 8'd62; // playback marker
            return line;
        end
    endfunction

    // Shift a short text literal into the leftmost glyph cells. SV otherwise
    // right-aligns a short packed string when assigning it to 256 bits.
    function automatic [255:0] line_prefix(input logic [255:0] text, input integer chars);
        return text << ((32-chars)*8);
    endfunction

    function automatic [255:0] active_clip_status(input logic is_recording);
        logic [255:0] line;
        begin
            line = is_recording ? line_prefix("RECORDING CLIP 01", 17) : line_prefix("PLAYING CLIP 01", 15);
            line[(31-(is_recording ? 15 : 13))*8 +: 8] = 8'd48 + ((clip_active_slot + 1) / 10);
            line[(31-(is_recording ? 16 : 14))*8 +: 8] = 8'd48 + ((clip_active_slot + 1) % 10);
            return line;
        end
    endfunction

    // Panel positions follow the supplied screenshot: level rings and clips
    // share the upper half; raw/processed traces occupy the two lower panels.
    always_comb begin
        dx = (drawX >= 78) ? int'(drawX)-78 : 78-int'(drawX);
        dy = (drawY >= 98) ? int'(drawY)-98 : 98-int'(drawY);
        radius_metric = (dx > dy) ? dx+(dy>>1) : dy+(dx>>1);
        input_radius = 12 + ((input_level >= 65536) ? 28 : int'(input_level >> 11));
        output_radius = 16 + ((output_level >= 65536) ? 28 : int'(output_level >> 11));
        background = 12'h111;
        if (drawX >= 16 && drawX < 624 && drawY >= 8 && drawY < 472)
            background = 12'h112;

        // Upper left peak-ring panel and right-side clip library.
        if (drawX >= 16 && drawX < 312 && drawY >= 48 && drawY < 192)
            background = 12'h123;
        if (drawX >= 328 && drawX < 624 && drawY >= 48 && drawY < 192)
            background = 12'h123;
        if ((drawX == 16 || drawX == 311) && drawY >= 48 && drawY < 192) background = 12'h789;
        if ((drawY == 48 || drawY == 191) && drawX >= 16 && drawX < 312) background = 12'h789;
        if ((drawX == 328 || drawX == 623) && drawY >= 48 && drawY < 192) background = 12'h789;
        if ((drawY == 48 || drawY == 191) && drawX >= 328 && drawX < 624) background = 12'h789;
        if (drawX >= 344 && drawX < 608 &&
            (drawY == 104 || drawY == 136 || drawY == 168 || drawY == 184))
            background = 12'h789;
        if (drawX >= 344 && drawX < 608 && drawY >= 80 && drawY < 176) begin
            slot_row = (int'(drawY)-80) / 32;
            if (slot_row >= 0 && slot_row < 3 &&
                ((clip_recording || clip_playing) ? clip_active_slot : clip_slot) == slot_row &&
                ((int'(drawY)-80) % 32) < 28)
                background = 12'h35c;
        end
        // Distinct cyan input and violet output peak rings.
        if (drawX < 312 && drawY < 144) begin
            if (radius_metric >= input_radius && radius_metric < input_radius+3)
                background = 12'h39e;
            if (radius_metric >= output_radius && radius_metric < output_radius+3)
                background = 12'hb7d;
        end
        if (drawX >= 128 && drawX < 140 && drawY >= 68 && drawY < 80) background = 12'h39e;
        if (drawX >= 128 && drawX < 140 && drawY >= 100 && drawY < 112) background = 12'hb7d;

        // Eight-segment level and volume bars; active segments use green/blue.
        level_segments = (int'(output_level)*8 + 32767) >> 15;
        if (level_segments > 8) level_segments = 8;
        volume_segments = (int'(volume)*8 + 254) / 255;
        if (drawX >= 136 && drawX < 264 && drawY >= 140 && drawY < 150) begin
            meter_index = (int'(drawX)-136) / 16;
            if ((int'(drawX)-136) % 16 >= 2 && meter_index < 8)
                background = (meter_index < level_segments) ? 12'h4e8 : 12'h345;
        end
        if (drawX >= 136 && drawX < 264 && drawY >= 160 && drawY < 170) begin
            meter_index = (int'(drawX)-136) / 16;
            if ((int'(drawX)-136) % 16 >= 2 && meter_index < 8)
                background = (meter_index < volume_segments) ? 12'h39e : 12'h345;
        end
        speed_segments = int'(playback_speed) + 1;
        if (drawX >= 136 && drawX < 220 && drawY >= 180 && drawY < 189) begin
            meter_index = (int'(drawX)-136) / 12;
            if ((int'(drawX)-136) % 12 >= 2 && meter_index < 7)
                background = (meter_index < speed_segments) ? 12'h39e : 12'h345;
        end

        // Two side-by-side waveform windows with a fine grid.
        if (((drawX >= 16 && drawX < 312) || (drawX >= 328 && drawX < 624)) &&
            drawY >= 192 && drawY < 360) background = 12'h123;
        if (((drawX >= 16 && drawX < 312) || (drawX >= 328 && drawX < 624)) &&
            (drawY == 192 || drawY == 359 || drawX == 16 || drawX == 311 || drawX == 328 || drawX == 623))
            background = 12'h789;
        if (((drawX >= 32 && drawX < 304) || (drawX >= 344 && drawX < 616)) &&
            drawY >= 224 && drawY < 352) begin
            if (drawY == 256 || drawY == 288 || drawY == 320) background = 12'h345;
            if (drawX[4:0] == 0) background = 12'h345;
        end
        // Mode buttons, playback/record state, and keyboard legend.
        if (drawY >= 368 && drawY < 400) begin
            if (drawX >= 16 && drawX < 164) background = ((mode == 0) && !clean_enable && !lms_cancel_enable) ? 12'h35c : 12'h345;
            if (drawX >= 172 && drawX < 320) background = mode[0] ? 12'h35c : 12'h345;
            if (drawX >= 328 && drawX < 476) background = mode[1] ? 12'h35c : 12'h345;
            if (drawX >= 484 && drawX < 624) background = mode[2] ? 12'h35c : 12'h345;
        end
        if (drawY >= 400 && drawY < 424) begin
            if (drawX >= 16 && drawX < 624) background = 12'h234;
        end
        if (drawY >= 424 && drawY < 464) begin
            if (drawX >= 16 && drawX < 624) background = 12'h234;
            if ((drawX == 16 || drawX == 623 || drawY == 424 || drawY == 463) && drawX >= 16 && drawX < 624)
                background = 12'h789;
        end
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
            if (drawX >= 152 && drawX < 312) begin col = (int'(drawX)-152) >>> 3; text_line = "INPUT PEAK                      "; end
            else begin col = (int'(drawX)-344) >>> 3; text_line = "CLIP LIBRARY                    "; end
        end
        if (drawY[9:4] == 6 && drawX >= 152 && drawX < 312) begin
            col = (int'(drawX)-152) >>> 3;
            text_line = "OUTPUT PEAK                     ";
        end
        if (drawY[9:4] == 9 && drawX >= 32 && drawX < 136) begin
            col = (int'(drawX)-32) >>> 3;
            text_line = {32{8'h20}};
            text_line[255 -: 96] = "OUTPUT LEVEL";
        end
        if (drawY[9:4] == 10 && drawX >= 32 && drawX < 136) begin
            col = (int'(drawX)-32) >>> 3;
            text_line = {32{8'h20}};
            text_line[255 -: 48] = "VOLUME";
        end
        if (drawY[9:4] == 10 && drawX >= 272 && drawX < 296) begin
            col = (int'(drawX)-272) >>> 3;
            text_line = {32{8'h20}};
            text_line[248 +: 8] = 8'd48 + (int'(volume) / 100);
            text_line[240 +: 8] = 8'd48 + ((int'(volume) / 10) % 10);
            text_line[232 +: 8] = 8'd48 + (int'(volume) % 10);
        end
        if (drawY[9:4] == 11) begin
            if (drawX >= 32 && drawX < 136) begin
                col = (int'(drawX)-32) >>> 3;
                text_line = line_prefix("SPEED", 5);
            end else if (drawX >= 232 && drawX < 296) begin
                col = (int'(drawX)-232) >>> 3;
                case (playback_speed)
                    3'd0: text_line = line_prefix("0.50x", 5);
                    3'd1: text_line = line_prefix("0.75x", 5);
                    3'd2: text_line = line_prefix("1.00x", 5);
                    3'd3: text_line = line_prefix("1.25x", 5);
                    3'd4: text_line = line_prefix("1.50x", 5);
                    3'd5: text_line = line_prefix("1.75x", 5);
                    3'd6: text_line = line_prefix("2.00x", 5);
                    default: text_line = line_prefix("1.00x", 5);
                endcase
            end
        end
        if (drawY[9:4] == 12) begin
            if (drawX < 320) begin col = (int'(drawX)-32) >>> 3; text_line = "INPUT WAVEFORM                  "; end
            else begin col = (int'(drawX)-344) >>> 3; text_line = "OUTPUT WAVEFORM                 "; end
        end
        if (drawY[9:4] == 23) begin
            if (drawX >= 24 && drawX < 160) begin
                col = (int'(drawX)-24) >>> 3;
                text_line = line_prefix("1 CLEAR FX", 10);
            end
            else if (drawX >= 176 && drawX < 320) begin col = (int'(drawX)-176) >>> 3; text_line = line_prefix("2 FIR", 5); end
            else if (drawX >= 328 && drawX < 472) begin col = (int'(drawX)-328) >>> 3; text_line = line_prefix("6 ROBOT", 7); end
            else if (drawX >= 488 && drawX < 616) begin col = (int'(drawX)-488) >>> 3; text_line = line_prefix("7 ECHO", 6); end
        end
        if (drawY[9:4] == 25) begin
            if (drawX >= 24 && drawX < 216) begin
                col = (int'(drawX)-24) >>> 3;
                text_line = clip_playing ? active_clip_status(1'b0) :
                            clip_recording ? active_clip_status(1'b1) :
                            clip_library_full ? line_prefix("LIBRARY FULL", 12) : "LIVE AUDIO                      ";
            end else if (drawX >= 232 && drawX < 416) begin
                col = (int'(drawX)-232) >>> 3;
                if (!enable)
                    text_line = compress_enable ? line_prefix("AUDIO OFF V COMP ON", 19) :
                                                  line_prefix("AUDIO OFF V COMP OFF", 20);
                else if (mute)
                    text_line = compress_enable ? line_prefix("AUDIO MUTED V COMP ON", 21) :
                                                  line_prefix("AUDIO MUTED V COMP OFF", 22);
                else
                    text_line = compress_enable ? line_prefix("AUDIO ON V COMP ON", 18) :
                                                  line_prefix("AUDIO ON V COMP OFF", 19);
            end else if (drawX >= 416 && drawX < 616) begin
                col = (int'(drawX)-416) >>> 3;
                if (!CLIP_SECONDS_DISPLAY)
                    text_line = clean_enable ? (reverb_enable ? line_prefix("C ON T ON", 9) : line_prefix("C ON T OFF", 10)) :
                                               (reverb_enable ? line_prefix("C OFF T ON", 10) : line_prefix("C OFF T OFF", 11));
                else if (!noise_inject_enable && lms_cancel_enable)
                    text_line = clean_enable ? (reverb_enable ? line_prefix("C ON N OFF A NOREF T ON", 23) : line_prefix("C ON N OFF A NOREF T OFF", 24)) :
                                                (reverb_enable ? line_prefix("C OFF N OFF A NOREF T ON", 24) : line_prefix("C OFF N OFF A NOREF T OFF", 25));
                else if (noise_inject_enable && lms_cancel_enable)
                    text_line = clean_enable ? (reverb_enable ? line_prefix("C ON N ON A ON T ON", 18) : line_prefix("C ON N ON A ON T OFF", 19)) :
                                                (reverb_enable ? line_prefix("C OFF N ON A ON T ON", 19) : line_prefix("C OFF N ON A ON T OFF", 20));
                else if (noise_inject_enable)
                    text_line = clean_enable ? (reverb_enable ? line_prefix("C ON N ON A OFF T ON", 20) : line_prefix("C ON N ON A OFF T OFF", 21)) :
                                                (reverb_enable ? line_prefix("C OFF N ON A OFF T ON", 21) : line_prefix("C OFF N ON A OFF T OFF", 22));
                else
                    text_line = clean_enable ? (reverb_enable ? line_prefix("C ON N OFF A OFF T ON", 21) : line_prefix("C ON N OFF A OFF T OFF", 22)) :
                                                (reverb_enable ? line_prefix("C OFF N OFF A OFF T ON", 22) : line_prefix("C OFF N OFF A OFF T OFF", 23));
            end
        end
        if (drawY[9:4] == 27) begin
            if (drawX >= 24 && drawX < 312) begin
                col = (int'(drawX)-24) >>> 3;
                text_line = "R RECORD/STOP  P PLAY/STOP      ";
            end else if (drawX >= 328 && drawX < 616) begin
                col = (int'(drawX)-328) >>> 3;
                text_line = "V COMP  X DELETE  +/- VOLUME    ";
            end
        end
        if (drawY[9:4] == 28 && CLIP_SECONDS_DISPLAY) begin
            col = (int'(drawX)-24) >>> 3;
            text_line = line_prefix("M MUTE C CLEAN N/A LMS T REV", 29);
        end
        if (drawY[9:4] == 28 && !CLIP_SECONDS_DISPLAY) begin
            col = (int'(drawX)-24) >>> 3;
            text_line = line_prefix("M MUTE C CLEAN T REVERB", 23);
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
        character = 7'd32;
        if (col >= 0 && col < 32) character = text_line[(31-col)*8 +: 8];
        text_on = font_row[7-drawX[2:0]];
    end
endmodule
