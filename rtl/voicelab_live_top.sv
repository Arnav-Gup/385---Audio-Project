`timescale 1ns / 1ps
// Urbana live baseline. The MicroBlaze BD owns the shared audio/AXI clock
// and reset. Graphics taps observe audio without applying backpressure.
module voicelab_live_top (
    input logic Clk, reset_rtl_0,
    input logic uart_rtl_0_rxd,
    output wire uart_rtl_0_txd,
    input logic MIC_DATA,
    output wire MIC_CLK, SPKL, SPKR,
    input logic USB_SPI_MISO,
    output wire USB_SPI_MOSI, USB_SPI_CCLK, USB_SS_B, USB_RESET_B,
    output wire hdmi_tmds_clk_n, hdmi_tmds_clk_p,
    output wire [2:0] hdmi_tmds_data_n, hdmi_tmds_data_p
`ifdef VOICELAB_DDR3
    , output wire [12:0] ddr3_addr,
    output wire [2:0] ddr3_ba,
    output wire ddr3_cas_n, ddr3_ras_n, ddr3_we_n, ddr3_reset_n,
    output wire [0:0] ddr3_ck_n, ddr3_ck_p, ddr3_cke, ddr3_odt,
    output wire [1:0] ddr3_dm,
    inout wire [15:0] ddr3_dq,
    inout wire [1:0] ddr3_dqs_n, ddr3_dqs_p
`endif
);
    wire audio_clk, audio_resetn;
    wire signed [15:0] pcm_in, pcm_out, coeff_data;
    wire pcm_in_valid, pcm_out_valid;
    wire busy, enable, mute, clean_enable, compress_enable, noise_inject_enable, lms_cancel_enable, reverb_enable, coeff_we;
    wire [31:0] deadline_misses;
    wire [2:0] mode, playback_speed;
    wire [7:0] volume;
    wire [3:0] coeff_addr;
    wire pwm_out;
    wire [1:0] clip_slot, clip_active_slot;
    wire clip_record_toggle, clip_play_command, clip_delete_command;
    wire [2:0] clip_occupied;
    wire clip_recording, clip_playing, clip_library_full;
    wire [16:0] clip_sample_count;
    wire [29:0] clip_durations;
    wire [9:0] clip_duration_hundredths;
    (* ASYNC_REG = "TRUE" *) logic usb_miso_meta, usb_miso_sync;

    // SPI is bit-banged over AXI, leaving multiple 100 MHz cycles to settle.
    always_ff @(posedge audio_clk) begin
        usb_miso_meta <= USB_SPI_MISO;
        usb_miso_sync <= usb_miso_meta;
    end

    assign USB_RESET_B = audio_resetn;

`ifdef VOICELAB_DDR3
    localparam bit DDR_CLIPS = 1;
    wire ddr_calibrated, request_valid, request_write, request_ready;
    wire response_valid, response_error;
    wire [26:0] request_address;
    wire [63:0] request_data, response_data;
    (* ASYNC_REG = "TRUE" *) logic ddr_calib_meta, ddr_calib_sync;
    always_ff @(posedge audio_clk) begin
        if (!audio_resetn) begin
            ddr_calib_meta <= 0;
            ddr_calib_sync <= 0;
        end else begin
            ddr_calib_meta <= ddr_calibrated;
            ddr_calib_sync <= ddr_calib_meta;
        end
    end
`else
    localparam bit DDR_CLIPS = 0;
`endif

    voicelab_bd_wrapper system_i (
        .clk_100MHz(Clk), .reset_rtl_0(!reset_rtl_0),
        .uart_rtl_0_rxd(uart_rtl_0_rxd), .uart_rtl_0_txd(uart_rtl_0_txd),
        .hdmi_clk_n(hdmi_tmds_clk_n), .hdmi_clk_p(hdmi_tmds_clk_p),
        .hdmi_tx_n(hdmi_tmds_data_n), .hdmi_tx_p(hdmi_tmds_data_p),
        .pcm_in(pcm_in), .pcm_out(pcm_out),
        .pcm_in_valid(pcm_in_valid), .pcm_out_valid(pcm_out_valid),
        .busy(busy), .deadline_misses(deadline_misses),
        .enable(enable), .mute(mute), .clean_enable(clean_enable), .compress_enable(compress_enable), .mode(mode), .volume(volume),
        .playback_speed(playback_speed),
        .noise_inject_enable(noise_inject_enable), .lms_cancel_enable(lms_cancel_enable),
        .reverb_enable(reverb_enable),
        .coeff_we(coeff_we), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .clip_slot(clip_slot), .clip_record_toggle(clip_record_toggle),
        .clip_play_command(clip_play_command), .clip_delete_command(clip_delete_command),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording),
        .clip_playing(clip_playing), .clip_library_full(clip_library_full),
        .clip_active_slot(clip_active_slot), .clip_sample_count(clip_sample_count),
        .clip_durations(clip_durations), .clip_duration_hundredths(clip_duration_hundredths),
        .usb_spi_out({USB_SS_B, USB_SPI_MOSI, USB_SPI_CCLK}), .usb_spi_miso(usb_miso_sync),
`ifdef VOICELAB_DDR3
        .ddr3_addr(ddr3_addr), .ddr3_ba(ddr3_ba),
        .ddr3_cas_n(ddr3_cas_n), .ddr3_ras_n(ddr3_ras_n), .ddr3_we_n(ddr3_we_n),
        .ddr3_reset_n(ddr3_reset_n), .ddr3_ck_n(ddr3_ck_n), .ddr3_ck_p(ddr3_ck_p),
        .ddr3_cke(ddr3_cke), .ddr3_odt(ddr3_odt), .ddr3_dm(ddr3_dm),
        .ddr3_dq(ddr3_dq), .ddr3_dqs_n(ddr3_dqs_n), .ddr3_dqs_p(ddr3_dqs_p),
        .ddr_calibrated(ddr_calibrated),
        .request_valid(request_valid), .request_write(request_write),
        .request_address(request_address), .request_data(request_data),
        .request_ready(request_ready), .response_valid(response_valid),
        .response_error(response_error), .response_data(response_data),
`endif
        .audio_clk(audio_clk), .audio_resetn(audio_resetn)
    );

    audio_pipeline #(.URBANA_HEADPHONE_OUTPUT(1), .ENABLE_CLIP_LIBRARY(1), .DDR_CLIPS(DDR_CLIPS),
                     .ENABLE_SPEECH_CLEANUP(1), .ENABLE_SPECTRUM(1),
                     .ENABLE_LMS_DEMO(DDR_CLIPS)) audio_i (
        .clk(audio_clk), .rst(!audio_resetn), .mic_data(MIC_DATA), .mic_clk(MIC_CLK),
        .enable(enable), .mute(mute), .clean_enable(clean_enable), .compress_enable(compress_enable), .mode(mode), .volume(volume),
        .playback_speed(playback_speed),
        .noise_inject_enable(noise_inject_enable), .lms_cancel_enable(lms_cancel_enable),
        .reverb_enable(reverb_enable),
        .coeff_we(coeff_we), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .clip_slot(clip_slot), .clip_record_toggle(clip_record_toggle),
        .clip_play_command(clip_play_command), .clip_delete_command(clip_delete_command),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording),
        .clip_playing(clip_playing), .clip_library_full(clip_library_full),
        .clip_active_slot(clip_active_slot), .clip_sample_count(clip_sample_count),
        .clip_durations(clip_durations), .clip_duration_hundredths(clip_duration_hundredths),
`ifdef VOICELAB_DDR3
        .memory_ready(ddr_calib_sync), .request_valid(request_valid),
        .request_write(request_write), .request_address(request_address),
        .request_data(request_data), .request_ready(request_ready),
        .response_valid(response_valid), .response_error(response_error), .response_data(response_data),
`else
        .memory_ready(1'b0), .request_valid(), .request_write(), .request_address(),
        .request_data(), .request_ready(1'b0), .response_valid(1'b0), .response_error(1'b0),
        .response_data(64'd0),
`endif
        .pcm_in(pcm_in), .pcm_in_valid(pcm_in_valid),
        .pcm_out(pcm_out), .pcm_out_valid(pcm_out_valid),
        .fir_busy(busy), .deadline_misses(deadline_misses), .overrun(), .pwm_out(pwm_out)
    );

    assign SPKL = pwm_out;
    assign SPKR = pwm_out;
endmodule
