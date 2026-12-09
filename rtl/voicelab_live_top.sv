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
);
    wire audio_clk, audio_resetn;
    wire signed [15:0] pcm_in, pcm_out, coeff_data;
    wire pcm_in_valid, pcm_out_valid;
    wire busy, enable, mute, clean_enable, coeff_we;
    wire [31:0] deadline_misses;
    wire [1:0] mode;
    wire [7:0] volume;
    wire [3:0] coeff_addr;
    wire pwm_out;
    wire [1:0] clip_slot, clip_active_slot;
    wire clip_record_toggle, clip_play_command, clip_delete_command;
    wire [2:0] clip_occupied;
    wire clip_recording, clip_playing, clip_library_full;
    wire [16:0] clip_sample_count;
    wire [29:0] clip_durations;
    (* ASYNC_REG = "TRUE" *) logic usb_miso_meta, usb_miso_sync;

    // SPI is bit-banged over AXI, leaving multiple 100 MHz cycles to settle.
    always_ff @(posedge audio_clk) begin
        usb_miso_meta <= USB_SPI_MISO;
        usb_miso_sync <= usb_miso_meta;
    end

    assign USB_RESET_B = audio_resetn;

    voicelab_bd_wrapper system_i (
        .clk_100MHz(Clk), .reset_rtl_0(!reset_rtl_0),
        .uart_rtl_0_rxd(uart_rtl_0_rxd), .uart_rtl_0_txd(uart_rtl_0_txd),
        .hdmi_clk_n(hdmi_tmds_clk_n), .hdmi_clk_p(hdmi_tmds_clk_p),
        .hdmi_tx_n(hdmi_tmds_data_n), .hdmi_tx_p(hdmi_tmds_data_p),
        .pcm_in(pcm_in), .pcm_out(pcm_out),
        .pcm_in_valid(pcm_in_valid), .pcm_out_valid(pcm_out_valid),
        .busy(busy), .deadline_misses(deadline_misses),
        .enable(enable), .mute(mute), .clean_enable(clean_enable), .mode(mode), .volume(volume),
        .coeff_we(coeff_we), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .clip_slot(clip_slot), .clip_record_toggle(clip_record_toggle),
        .clip_play_command(clip_play_command), .clip_delete_command(clip_delete_command),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording),
        .clip_playing(clip_playing), .clip_library_full(clip_library_full),
        .clip_active_slot(clip_active_slot), .clip_sample_count(clip_sample_count),
        .clip_durations(clip_durations),
        .usb_spi_out({USB_SS_B, USB_SPI_MOSI, USB_SPI_CCLK}), .usb_spi_miso(usb_miso_sync),
        .audio_clk(audio_clk), .audio_resetn(audio_resetn)
    );

    audio_pipeline #(.URBANA_HEADPHONE_OUTPUT(1), .ENABLE_CLIP_LIBRARY(1),
                     .ENABLE_SPEECH_CLEANUP(1)) audio_i (
        .clk(audio_clk), .rst(!audio_resetn), .mic_data(MIC_DATA), .mic_clk(MIC_CLK),
        .enable(enable), .mute(mute), .clean_enable(clean_enable), .mode(mode), .volume(volume),
        .coeff_we(coeff_we), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .clip_slot(clip_slot), .clip_record_toggle(clip_record_toggle),
        .clip_play_command(clip_play_command), .clip_delete_command(clip_delete_command),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording),
        .clip_playing(clip_playing), .clip_library_full(clip_library_full),
        .clip_active_slot(clip_active_slot), .clip_sample_count(clip_sample_count),
        .clip_durations(clip_durations),
        .pcm_in(pcm_in), .pcm_in_valid(pcm_in_valid),
        .pcm_out(pcm_out), .pcm_out_valid(pcm_out_valid),
        .fir_busy(busy), .deadline_misses(deadline_misses), .overrun(), .pwm_out(pwm_out)
    );

    assign SPKL = pwm_out;
    assign SPKR = pwm_out;
endmodule
