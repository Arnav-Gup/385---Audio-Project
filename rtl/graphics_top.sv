`timescale 1ns / 1ps
module graphics_top #(parameter bit CLIP_SECONDS_DISPLAY = 0) (
    input logic audio_clk, audio_reset,
    input logic signed [15:0] pcm_in, pcm_out,
    input logic pcm_in_valid, pcm_out_valid,
    input logic [2:0] mode,
    input logic [7:0] volume,
    input logic [2:0] playback_speed,
    input logic enable, mute, clean_enable, noise_inject_enable, lms_cancel_enable, compress_enable, reverb_enable, debug_source,
    input logic [15:0] input_level, output_level,
    input logic [1:0] clip_slot,
    input logic [1:0] clip_active_slot,
    input logic [2:0] clip_occupied,
    input logic clip_recording, clip_playing, clip_library_full,
    input logic [29:0] clip_durations,
    input logic pixel_clk, pixel_reset,
    input logic [9:0] scanX, scanY,
    input logic scan_hsync, scan_vsync, scan_vde,
    output logic [3:0] red, green, blue,
    output logic hsync, vsync, vde
);
    logic [7:0] rd_addr;
    logic signed [15:0] input_sample, output_sample;
    logic signed [15:0] previous_input, previous_output;
    logic input_valid, output_valid, frame_start;
    logic [9:0] drawX, drawY;
    logic [92:0] latest_metadata, frame_metadata;
    logic wave_on, text_on, particle_on;
    logic [7:0] particle_amplitude, particle_bass, particle_mid, particle_treble, particle_beat;
    logic [55:0] particle_contour;
    logic [95:0] particle_audio;
    logic [11:0] particle_color;
    logic [11:0] wave_color, background, pixel_color;
    // Switch during vertical blank; subsequent visible pixels use the new bank.
    assign frame_start = (scanX == 0 && scanY == 480);
    assign rd_addr = (scanX < 320) ? 8'(scanX-10'd48) : 8'(scanX-10'd336);
    waveform_buffer raw_buffer (
        .audio_clk(audio_clk), .audio_reset(audio_reset), .sample_in(pcm_in), .sample_valid(pcm_in_valid),
        .pixel_clk(pixel_clk), .pixel_reset(pixel_reset), .frame_start(frame_start),
        .rd_addr(rd_addr), .rd_data(input_sample), .snapshot_valid(input_valid)
    );
    waveform_buffer processed_buffer (
        .audio_clk(audio_clk), .audio_reset(audio_reset), .sample_in(pcm_out), .sample_valid(pcm_out_valid),
        .pixel_clk(pixel_clk), .pixel_reset(pixel_reset), .frame_start(frame_start),
        .rd_addr(rd_addr), .rd_data(output_sample), .snapshot_valid(output_valid)
    );
    particle_audio_features #(.RATE_40K(CLIP_SECONDS_DISPLAY)) particle_features (
        .clk(audio_clk), .reset(audio_reset), .sample_valid(pcm_out_valid), .sample_in(pcm_out),
        .amplitude(particle_amplitude), .bass(particle_bass), .mid(particle_mid),
        .treble(particle_treble), .beat(particle_beat), .contour(particle_contour)
    );
    cdc_snapshot #(.WIDTH(96)) particle_snapshot (
        .src_clk(audio_clk), .src_reset(audio_reset),
        .src_data(enable && !mute ?
                  {particle_amplitude,particle_bass,particle_mid,particle_treble,particle_beat,particle_contour}
                  : 96'd0),
        .dst_clk(pixel_clk), .dst_reset(pixel_reset), .dst_data(particle_audio)
    );
    particle_engine particles (
        .clk(pixel_clk), .reset(pixel_reset), .frame_start(frame_start),
        .amplitude(particle_audio[95:88]), .bass(particle_audio[87:80]),
        .mid(particle_audio[79:72]), .treble(particle_audio[71:64]),
        .beat(particle_audio[63:56]), .contour(particle_audio[55:0]),
        .drawX(drawX), .drawY(drawY), .visible(particle_on), .color(particle_color)
    );
    cdc_snapshot #(.WIDTH(93)) metadata (
        .src_clk(audio_clk), .src_reset(audio_reset),
        .src_data({reverb_enable, compress_enable, lms_cancel_enable, noise_inject_enable, clean_enable, playback_speed, mode, volume, enable, mute, input_level, output_level,
                   clip_slot, clip_occupied, clip_recording, clip_playing, clip_library_full,
                   clip_active_slot, clip_durations}),
        .dst_clk(pixel_clk), .dst_reset(pixel_reset), .dst_data(latest_metadata)
    );
    // BRAM data and all matching coordinates/HDMI timing share ONE pixel latency.
    always_ff @(posedge pixel_clk)
    begin
        if (pixel_reset)
        begin
            drawX <= 0; drawY <= 0; hsync <= 0; vsync <= 0; vde <= 0; frame_metadata <= 0;
            previous_input <= 0; previous_output <= 0;
        end
        else
        begin
            drawX <= scanX; drawY <= scanY;
            hsync <= scan_hsync; vsync <= scan_vsync; vde <= scan_vde;
            previous_input <= input_sample; previous_output <= output_sample;
            if (frame_start) frame_metadata <= latest_metadata;
        end
    end
    waveform_renderer waves (
        .drawX(drawX), .drawY(drawY), .input_sample(input_sample), .output_sample(output_sample),
        .previous_input(previous_input), .previous_output(previous_output),
        .input_valid(input_valid), .output_valid(output_valid), .wave_on(wave_on), .wave_color(wave_color)
    );
    ui_renderer #(.CLIP_SECONDS_DISPLAY(CLIP_SECONDS_DISPLAY)) ui (
        .drawX(drawX), .drawY(drawY), .mode(frame_metadata[84:82]), .playback_speed(frame_metadata[87:85]),
        .enable(frame_metadata[73]), .mute(frame_metadata[72]), .volume(frame_metadata[81:74]),
        .clean_enable(frame_metadata[88]), .noise_inject_enable(frame_metadata[89]),
        .lms_cancel_enable(frame_metadata[90]), .compress_enable(frame_metadata[91]), .reverb_enable(frame_metadata[92]),
        .input_level(frame_metadata[71:56]), .output_level(frame_metadata[55:40]),
        .clip_slot(frame_metadata[39:38]), .clip_occupied(frame_metadata[37:35]),
        .clip_recording(frame_metadata[34]), .clip_playing(frame_metadata[33]),
        .clip_library_full(frame_metadata[32]), .clip_active_slot(frame_metadata[31:30]),
        .clip_durations(frame_metadata[29:0]),
        .debug_source(debug_source), .background(background), .text_on(text_on)
    );
    // Keep the narrow peak meters legible when particles travel past them.
    wire peak_meter_pixel = drawX >= 216 && drawX < 280 &&
                            ((drawY >= 81 && drawY < 85) || (drawY >= 113 && drawY < 117));
    always_comb
    begin
        pixel_color = background;
        if (particle_on && !peak_meter_pixel) pixel_color = particle_color;
        if (wave_on) pixel_color = wave_color;
        if (text_on) pixel_color = 12'heef;
        if (!vde) pixel_color = 0;
        red = pixel_color[11:8]; green = pixel_color[7:4]; blue = pixel_color[3:0];
    end
endmodule
