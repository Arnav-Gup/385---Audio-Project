`timescale 1ns / 1ps
// SYNTHETIC HDMI/UART BUILD ONLY. No microphone, FIR or physical audio output.
module voicelab_debug_top (
    input logic Clk, reset_rtl_0,
    input logic uart_rtl_0_rxd,
    output logic uart_rtl_0_txd,
    output logic hdmi_tmds_clk_n, hdmi_tmds_clk_p,
    output logic [2:0] hdmi_tmds_data_n, hdmi_tmds_data_p
);
    voicelab_bd_wrapper system_i (
        .clk_100MHz(Clk), .reset_rtl_0(!reset_rtl_0),
        .uart_rtl_0_rxd(uart_rtl_0_rxd), .uart_rtl_0_txd(uart_rtl_0_txd),
        .hdmi_clk_n(hdmi_tmds_clk_n), .hdmi_clk_p(hdmi_tmds_clk_p),
        .hdmi_tx_n(hdmi_tmds_data_n), .hdmi_tx_p(hdmi_tmds_data_p),
        .pcm_in(16'd0), .pcm_out(16'd0), .pcm_in_valid(1'b0), .pcm_out_valid(1'b0),
        .busy(1'b0), .deadline_misses(32'd0),
        .enable(), .mute(), .clean_enable(), .compress_enable(), .reverb_enable(), .mode(), .volume(), .playback_speed(), .coeff_we(), .coeff_addr(), .coeff_data(),
        .clip_slot(), .clip_record_toggle(), .clip_play_command(), .clip_delete_command(),
        .clip_occupied(3'b000), .clip_recording(1'b0), .clip_playing(1'b0),
        .clip_library_full(1'b0), .clip_active_slot(2'b00), .clip_sample_count(17'd0),
        .clip_durations(30'd0), .clip_duration_hundredths(10'd0),
        .audio_clk(), .audio_resetn()
    );
endmodule
