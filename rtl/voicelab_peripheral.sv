`timescale 1ns / 1ps
// New VoiceLab peripheral. DEBUG_SYNTHETIC defaults OFF for real integration.
module voicelab_peripheral #(parameter integer DEBUG_SYNTHETIC = 0,
    parameter CLIP_SECONDS_DISPLAY = 0) (

    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF S_AXI, ASSOCIATED_RESET S_AXI_ARESETN" *)
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 S_AXI_ACLK CLK" *)
    input logic S_AXI_ACLK,
    (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 S_AXI_ARESETN RST" *)
    input logic S_AXI_ARESETN,
    input logic [11:0] S_AXI_AWADDR,
    input logic [2:0] S_AXI_AWPROT,
    input logic S_AXI_AWVALID,
    output logic S_AXI_AWREADY,
    input logic [31:0] S_AXI_WDATA,
    input logic [3:0] S_AXI_WSTRB,
    input logic S_AXI_WVALID,
    output logic S_AXI_WREADY,
    output logic [1:0] S_AXI_BRESP,
    output logic S_AXI_BVALID,
    input logic S_AXI_BREADY,
    input logic [11:0] S_AXI_ARADDR,
    input logic [2:0] S_AXI_ARPROT,
    input logic S_AXI_ARVALID,
    output logic S_AXI_ARREADY,
    output logic [31:0] S_AXI_RDATA,
    output logic [1:0] S_AXI_RRESP,
    output logic S_AXI_RVALID,
    input logic S_AXI_RREADY,
    input logic busy,
    input logic [31:0] deadline_misses,

    output logic enable, mute, clean_enable, compress_enable, noise_inject_enable, lms_cancel_enable, reverb_enable,
    output logic [2:0] mode,
    output logic [7:0] volume,
    output logic [2:0] playback_speed,
    output logic coeff_we,
    output logic [3:0] coeff_addr,
    output logic signed [15:0] coeff_data
,
    input logic signed [15:0] pcm_in, pcm_out,
    input logic pcm_in_valid, pcm_out_valid,
    output logic [1:0] clip_slot,
    output logic clip_record_toggle, clip_play_command, clip_delete_command,
    input logic [2:0] clip_occupied,
    input logic clip_recording, clip_playing, clip_library_full,
    input logic [1:0] clip_active_slot,
    input logic [16:0] clip_sample_count,
    input logic [9:0] clip_duration_hundredths,
    input logic [29:0] clip_durations,
    (* X_INTERFACE_PARAMETER = "FREQ_HZ 25000000" *)
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 hdmi_clk_n CLK" *) output logic hdmi_clk_n,
    (* X_INTERFACE_PARAMETER = "FREQ_HZ 25000000" *)
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 hdmi_clk_p CLK" *) output logic hdmi_clk_p,
    output logic [2:0] hdmi_tx_n, hdmi_tx_p
);

    logic [15:0] input_level, output_level;
    logic signed [15:0] raw_sample, processed_sample;
    logic raw_valid, processed_valid;
    logic signed [15:0] input_meter_sample_q;
    logic input_meter_valid_q;
    logic signed [15:0] debug_in, debug_out;
    logic debug_in_valid, debug_out_valid;
    logic clk_25MHz, clk_125MHz, locked, audio_reset, pixel_reset, capture_reset;
    logic bridge_reset_request;
    logic [9:0] scanX, scanY;
    logic scan_hsync, scan_vsync, scan_vde, hsync, vsync, vde;
    logic [3:0] red, green, blue;
    // AXI, levels and Krishna's audio must share this exact clock/reset.
    assign audio_reset = !S_AXI_ARESETN;
    // Register the reset-source combination before crossing into the pixel
    // reset synchronizer. Both bridges see the same held reset request.
    always_ff @(posedge S_AXI_ACLK)
        bridge_reset_request <= audio_reset || !locked;
    reset_sync video_reset (.clk(clk_25MHz), .async_reset(bridge_reset_request), .reset(pixel_reset));
    reset_sync capture_reset_sync (.clk(S_AXI_ACLK), .async_reset(bridge_reset_request), .reset(capture_reset));
    audio_axi #(.DDR_CLIPS(CLIP_SECONDS_DISPLAY)) control (
        .S_AXI_ACLK(S_AXI_ACLK), .S_AXI_ARESETN(S_AXI_ARESETN),
        .S_AXI_AWADDR(S_AXI_AWADDR), .S_AXI_AWPROT(S_AXI_AWPROT),
        .S_AXI_AWVALID(S_AXI_AWVALID), .S_AXI_AWREADY(S_AXI_AWREADY),
        .S_AXI_WDATA(S_AXI_WDATA), .S_AXI_WSTRB(S_AXI_WSTRB),
        .S_AXI_WVALID(S_AXI_WVALID), .S_AXI_WREADY(S_AXI_WREADY),
        .S_AXI_BRESP(S_AXI_BRESP), .S_AXI_BVALID(S_AXI_BVALID), .S_AXI_BREADY(S_AXI_BREADY),
        .S_AXI_ARADDR(S_AXI_ARADDR), .S_AXI_ARPROT(S_AXI_ARPROT),
        .S_AXI_ARVALID(S_AXI_ARVALID), .S_AXI_ARREADY(S_AXI_ARREADY),
        .S_AXI_RDATA(S_AXI_RDATA), .S_AXI_RRESP(S_AXI_RRESP), .S_AXI_RVALID(S_AXI_RVALID),
        .S_AXI_RREADY(S_AXI_RREADY), .busy(busy), .deadline_misses(deadline_misses),
        .input_level(input_level), .output_level(output_level),
        .enable(enable), .mute(mute), .clean_enable(clean_enable), .compress_enable(compress_enable),
        .noise_inject_enable(noise_inject_enable), .lms_cancel_enable(lms_cancel_enable),
        .reverb_enable(reverb_enable),
        .mode(mode), .volume(volume), .playback_speed(playback_speed),
        .coeff_we(coeff_we), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .clip_slot(clip_slot), .clip_record_toggle(clip_record_toggle),
        .clip_play_command(clip_play_command), .clip_delete_command(clip_delete_command),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording),
        .clip_playing(clip_playing), .clip_library_full(clip_library_full),
        .clip_active_slot(clip_active_slot), .clip_sample_count(clip_sample_count),
        .clip_duration_hundredths(clip_duration_hundredths), .clip_durations(clip_durations)
    );
    generate
        if (DEBUG_SYNTHETIC) begin : debug_source
            synthetic_pcm source (
                .clk(S_AXI_ACLK), .reset(audio_reset), .enable(enable), .mute(mute),
                .volume(volume), .mode({1'b0, mode[0]}), .pcm_in(debug_in), .pcm_out(debug_out),
                .pcm_in_valid(debug_in_valid), .pcm_out_valid(debug_out_valid)
            );
            assign raw_sample = debug_in;
            assign processed_sample = debug_out;
            assign raw_valid = debug_in_valid;
            assign processed_valid = debug_out_valid;
        end else begin : live_source
            assign raw_sample = pcm_in;
            assign processed_sample = pcm_out;
            assign raw_valid = pcm_in_valid;
            assign processed_valid = pcm_out_valid;
        end
    endgenerate
    // Isolate the display-only input peak meter from control and audio source
    // combinational paths. PCM and valid are delayed together by one AXI clock.
    always_ff @(posedge S_AXI_ACLK) begin
        if (capture_reset) begin
            input_meter_sample_q <= '0;
            input_meter_valid_q <= 1'b0;
        end else begin
            input_meter_sample_q <= raw_sample;
            input_meter_valid_q <= raw_valid;
        end
    end
    audio_level input_meter (.clk(S_AXI_ACLK), .reset(capture_reset), .sample_in(input_meter_sample_q), .sample_valid(input_meter_valid_q), .level(input_level));
    audio_level output_meter (.clk(S_AXI_ACLK), .reset(capture_reset), .sample_in(processed_sample), .sample_valid(processed_valid), .level(output_level));
    clk_wiz_0 clk_wiz (
        .clk_out1(clk_25MHz), .clk_out2(clk_125MHz), .reset(audio_reset), .locked(locked), .clk_in1(S_AXI_ACLK)
    );
    voicelab_vga_controller vga (
        .pixel_clk(clk_25MHz), .reset(pixel_reset), .hs(scan_hsync), .vs(scan_vsync),
        .active_nblank(scan_vde), .sync(), .drawX(scanX), .drawY(scanY)
    );
    graphics_top #(.CLIP_SECONDS_DISPLAY(CLIP_SECONDS_DISPLAY)) graphics (
        .audio_clk(S_AXI_ACLK), .audio_reset(capture_reset),
        .pcm_in(raw_sample), .pcm_out(processed_sample), .pcm_in_valid(raw_valid), .pcm_out_valid(processed_valid),
        .mode(mode), .volume(volume), .playback_speed(playback_speed), .enable(enable), .mute(mute), .clean_enable(clean_enable),
        .noise_inject_enable(noise_inject_enable), .lms_cancel_enable(lms_cancel_enable),
        .compress_enable(compress_enable),
        .reverb_enable(reverb_enable),
        .debug_source(DEBUG_SYNTHETIC != 0),
        .input_level(input_level), .output_level(output_level),
        .clip_slot(clip_slot), .clip_active_slot(clip_active_slot),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording),
        .clip_playing(clip_playing), .clip_library_full(clip_library_full), .clip_durations(clip_durations),
        .pixel_clk(clk_25MHz), .pixel_reset(pixel_reset),
        .scanX(scanX), .scanY(scanY), .scan_hsync(scan_hsync), .scan_vsync(scan_vsync), .scan_vde(scan_vde),
        .red(red), .green(green), .blue(blue), .hsync(hsync), .vsync(vsync), .vde(vde)
    );
    hdmi_tx_0 vga_to_hdmi (
        .pix_clk(clk_25MHz), .pix_clkx5(clk_125MHz), .pix_clk_locked(locked), .rst(pixel_reset),
        .red(red), .green(green), .blue(blue), .hsync(hsync), .vsync(vsync), .vde(vde),
        .aux0_din(4'b0), .aux1_din(4'b0), .aux2_din(4'b0), .ade(1'b0),
        .TMDS_CLK_P(hdmi_clk_p), .TMDS_CLK_N(hdmi_clk_n), .TMDS_DATA_P(hdmi_tx_p), .TMDS_DATA_N(hdmi_tx_n)
    );
endmodule
