`timescale 1ns / 1ps

// Standalone Urbana audio check before AXI and HDMI integration.
// BTN0 resets the pipeline. SW0 selects bypass (0) or FIR (1).
// Both stereo outputs receive the same mono PWM signal.
module urbana_audio_top #(
    parameter int DEBOUNCE_CYCLES = 1_000_000 // At least 1. Default is 10 ms at 100 MHz.
)(
    input  logic clk,        // Board's 100 MHz oscillator
    input  logic reset_btn,  // Active-high pushbutton
    input  logic fir_switch, // Slide switch selecting the effect
    input  logic mic_data,   // PDM from the onboard T3902 microphone
    output wire mic_clk,     // 2 MHz clock sent to the microphone
    output wire audio_left,  // PWM sent to the left output filter
    output wire audio_right  // PWM sent to the right output filter
);
    // The two synchronizers tame metastability. Each counter then requires
    // consecutive samples that disagree with its current debounced level.
    localparam int COUNT_W = (DEBOUNCE_CYCLES > 1) ? $clog2(DEBOUNCE_CYCLES) : 1;
    localparam logic [COUNT_W-1:0] LAST_COUNT = COUNT_W'(DEBOUNCE_CYCLES - 1);

    (* ASYNC_REG = "TRUE" *) logic reset_meta = 1'b1, reset_sync = 1'b1;
    (* ASYNC_REG = "TRUE" *) logic switch_meta = 1'b0, switch_sync = 1'b0;

    // Assert reset at configuration. Release it only after BTN0 has settled.
    logic reset_debounced = 1'b1;
    logic switch_debounced = 1'b0;
    logic [COUNT_W-1:0] reset_count = '0;  // Consecutive differing BTN0 samples
    logic [COUNT_W-1:0] switch_count = '0; // Consecutive differing SW0 samples
    wire mono_pwm; // Single digital stream replicated to both audio pins

    // Keep the debouncer running during audio reset so BTN0 can release reset.
    always_ff @(posedge clk) begin
        reset_meta  <= reset_btn;
        reset_sync  <= reset_meta;
        switch_meta <= fir_switch;
        switch_sync <= switch_meta;

        if (reset_sync == reset_debounced) begin
            reset_count <= '0;
        end else if (reset_count == LAST_COUNT) begin
            reset_debounced <= reset_sync;
            reset_count <= '0;
        end else begin
            reset_count <= reset_count + 1'b1;
        end

        if (switch_sync == switch_debounced) begin
            switch_count <= '0;
        end else if (switch_count == LAST_COUNT) begin
            switch_debounced <= switch_sync;
            switch_count <= '0;
        end else begin
            switch_count <= switch_count + 1'b1;
        end
    end

    assign audio_left  = mono_pwm;
    assign audio_right = mono_pwm;

    // Use the reset moving-average preset and half gain for initial playback.
    audio_pipeline #(.USE_URBANA_CIC(1), .URBANA_HEADPHONE_OUTPUT(1)) audio (
        .clk(clk), .rst(reset_debounced), .mic_data(mic_data),
        .mic_clk(mic_clk), .pwm_out(mono_pwm),
        .enable(1'b1), .mode({2'b0, switch_debounced}), .volume(8'd128), .playback_speed(3'd2), .mute(1'b0), .compress_enable(1'b0), .reverb_enable(1'b0), .clean_enable(1'b0),
        .coeff_we(1'b0), .coeff_addr(4'd0), .coeff_data(16'sd0),
        .pcm_in(), .pcm_in_valid(), .pcm_out(), .pcm_out_valid(),
        .fir_busy(), .deadline_misses(), .overrun()
    );
endmodule
