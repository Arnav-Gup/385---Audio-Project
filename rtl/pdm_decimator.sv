`timescale 1ns / 1ps

// Baseline PDM-to-PCM decimator. Count ones in nonoverlapping windows of
// BITS_PER_SAMPLE valid PDM bits, then map the density to signed PCM.
// At 2 MHz / 125 bits per window, the output sample rate is 16 kHz.
// The simple boxcar filter is intended for baseline audio bring-up.
module pdm_decimator #(
    parameter int DATA_W          = 16,  // Signed output width (up to 32 bits)
    parameter int BITS_PER_SAMPLE = 125  // Positive number of valid PDM bits per PCM sample
)(
    input  logic                     clk,          // Shared system clock
    input  logic                     rst,          // Synchronous active-high reset
    input  logic                     pdm_bit,      // One microphone bit
    input  logic                     pdm_valid,    // Count pdm_bit on this edge
    output logic signed [DATA_W-1:0] sample_out,   // Signed PCM for the last full window
    output logic                     sample_valid  // High for one clock per full window
);
    // Both counters can represent the full window size, including all ones.
    localparam int COUNT_W = $clog2(BITS_PER_SAMPLE + 1);
    localparam logic [COUNT_W-1:0] LAST_BIT = COUNT_W'(BITS_PER_SAMPLE - 1);
    localparam longint PCM_BIAS = 64'sd1 << (DATA_W - 1);

    logic [COUNT_W-1:0] bit_count; // Number of prior valid bits in this window
    logic [COUNT_W-1:0] ones_count; // Number of prior ones in this window
    wire [COUNT_W-1:0] ones_with_bit; // Density count including the incoming bit
    wire signed [DATA_W-1:0] pcm_by_count [0:BITS_PER_SAMPLE]; // PCM lookup indexed by ones count

    assign ones_with_bit = ones_count + COUNT_W'(pdm_bit);

    // Generate a table of constant values at elaboration. Runtime hardware
    // selects the appropriate entry, so there is no divider in the datapath.
    for (genvar n = 0; n <= BITS_PER_SAMPLE; n++) begin : DENSITY_TO_PCM
        // Round to nearest across the full signed PCM range.
        localparam longint PCM_VALUE =
            (n * (2 * PCM_BIAS - 1) + BITS_PER_SAMPLE / 2) / BITS_PER_SAMPLE - PCM_BIAS;
        assign pcm_by_count[n] = DATA_W'(PCM_VALUE);
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            bit_count    <= '0;
            ones_count   <= '0;
            sample_out   <= '0;
            sample_valid <= 1'b0;
        end else begin
            sample_valid <= 1'b0;

            if (pdm_valid) begin
                if (bit_count == LAST_BIT) begin
                    sample_out   <= pcm_by_count[ones_with_bit];
                    sample_valid <= 1'b1;
                    bit_count    <= '0;
                    ones_count   <= '0;
                end else begin
                    bit_count  <= bit_count + 1'b1;
                    ones_count <= ones_with_bit;
                end
            end
        end
    end
endmodule
