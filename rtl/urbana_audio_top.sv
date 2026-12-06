`timescale 1ns / 1ps

// Standalone Urbana audio check before AXI and HDMI integration.
// BTN0 resets the pipeline. SW0 selects bypass (0) or FIR (1).
// Both stereo outputs receive the same mono PWM signal.
module urbana_audio_top (
    input  logic clk,        // Board's 100 MHz oscillator
    input  logic reset_btn,  // Active-high pushbutton
    input  logic fir_switch, // Slide switch selecting the effect
    input  logic mic_data,   // PDM from the onboard T3902 microphone
    output wire mic_clk,     // 2 MHz clock sent to the microphone
    output wire audio_left,  // PWM sent to the left output filter
    output wire audio_right  // PWM sent to the right output filter
);
    // Initialize reset high so the pipeline starts cleanly after configuration.
    (* ASYNC_REG = "TRUE" *) logic reset_meta = 1'b1, reset_sync = 1'b1;
    (* ASYNC_REG = "TRUE" *) logic switch_meta = 1'b0, switch_sync = 1'b0;
    wire mono_pwm; // Single digital stream replicated to both audio pins

    always_ff @(posedge clk) begin
        reset_meta  <= reset_btn;
        reset_sync  <= reset_meta;
        switch_meta <= fir_switch;
        switch_sync <= switch_meta;
    end

    assign audio_left  = mono_pwm;
    assign audio_right = mono_pwm;

    // Use the reset moving-average preset and half gain for initial playback.
    audio_pipeline audio (
        .clk(clk), .rst(reset_sync), .mic_data(mic_data),
        .mic_clk(mic_clk), .pwm_out(mono_pwm),
        .enable(1'b1), .mode({1'b0, switch_sync}), .volume(8'd128), .mute(1'b0),
        .coeff_we(1'b0), .coeff_addr(4'd0), .coeff_data(16'sd0),
        .pcm_in(), .pcm_in_valid(), .pcm_out(), .pcm_out_valid(),
        .fir_busy(), .deadline_misses(), .overrun()
    );
endmodule
