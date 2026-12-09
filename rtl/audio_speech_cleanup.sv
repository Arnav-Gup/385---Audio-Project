`timescale 1ns / 1ps

// Optional, conservative conditioning for signed 16-bit PCM at 16 kHz.
// It estimates/removes DC and reduces rumble, then applies a one-pole-like
// treble shelf. This is an initial A/B implementation, not a tuned noise fix.
// Three small pipeline stages process the sparse 16 kHz stream. Valid pulses
// must be separated by at least three clocks; the real stream is 6250 clocks
// apart. Filter state tracks accepted samples even in dry mode, so toggling
// does not reset it. Output valid and PCM arrive three clocks after acceptance.
module audio_speech_cleanup (
    input  logic clk,
    input  logic rst,                   // Synchronous active-high reset
    input  logic clean_enable,          // Sampled alongside each valid input
    input  logic signed [15:0] sample_in,
    input  logic sample_valid,          // One pulse per input sample
    output logic signed [15:0] sample_out,
    output logic output_valid          // Asserted three clocks after input acceptance
);
    localparam int FRAC_BITS = 8;
    localparam int DC_SHIFT = 5;
    localparam logic signed [25:0] PCM_MAX_Q = 26'sd32767 <<< FRAC_BITS;
    localparam logic signed [25:0] PCM_MIN_Q = -(26'sd32768 <<< FRAC_BITS);

    // Keep eight fractional bits in the DC estimate to avoid stalling at
    // small offsets. The extra sign bit covers the difference of two PCM values.
    logic signed [24:0] input_q;
    logic signed [24:0] dc_estimate_q;
    logic signed [24:0] centered_q, previous_centered_q;
    logic signed [15:0] dry_q, centered_dry_q;
    logic clean_q, centered_clean_q, input_valid_q, centered_valid_q, shelf_valid_q;

    // This shelf is 3/4 of the current centered sample plus 1/4 of the
    // previous one. It has unity gain at DC and -6 dB at Nyquist.
    wire signed [25:0] current_wide = {centered_q[24], centered_q};
    wire signed [25:0] previous_wide = {previous_centered_q[24], previous_centered_q};
    wire signed [25:0] high_band = current_wide - previous_wide;
    logic signed [25:0] shelf_q;

    always_ff @(posedge clk) begin
        if (rst) begin
            dc_estimate_q <= '0;
            input_q <= '0;
            centered_q <= '0;
            previous_centered_q <= '0;
            shelf_q <= '0;
            dry_q <= '0;
            centered_dry_q <= '0;
            clean_q <= 1'b0;
            centered_clean_q <= 1'b0;
            input_valid_q <= 1'b0;
            centered_valid_q <= 1'b0;
            shelf_valid_q <= 1'b0;
            sample_out <= '0;
            output_valid <= 1'b0;
        end else begin
            input_valid_q <= sample_valid;
            centered_valid_q <= input_valid_q;
            shelf_valid_q <= centered_valid_q;
            output_valid <= shelf_valid_q;

            // Stage 1 captures raw PCM, configuration, and the exact dry sample.
            if (sample_valid) begin
                input_q <= {sample_in[15], sample_in, {FRAC_BITS{1'b0}}};
                dry_q <= sample_in;
                clean_q <= clean_enable;
            end

            // Stage 2: one wide subtraction. At 16 kHz, the following 1/32
            // estimate update gives an approximately 81 Hz high-pass corner.
            if (input_valid_q) begin
                centered_q <= input_q - dc_estimate_q;
                centered_dry_q <= dry_q;
                centered_clean_q <= clean_q;
            end

            // Stage 3: DC estimate addition and treble shelf. The wide input
            // subtract and feedback add are deliberately in different cycles.
            if (centered_valid_q) begin
                dc_estimate_q <= dc_estimate_q + (centered_q >>> DC_SHIFT);
                previous_centered_q <= centered_q;
                shelf_q <= current_wide - (high_band >>> 2);
            end

            // The dry path has the same latency as the clean path. Clamp a
            // cleaned transient before converting back to signed 16-bit PCM.
            if (shelf_valid_q) begin
                if (!centered_clean_q)
                    sample_out <= centered_dry_q;
                else if (shelf_q > PCM_MAX_Q)
                    sample_out <= 16'sh7fff;
                else if (shelf_q < PCM_MIN_Q)
                    sample_out <= 16'sh8000;
                else
                    sample_out <= 16'(shelf_q >>> FRAC_BITS);
            end
        end
    end
endmodule
