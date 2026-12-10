`timescale 1ns / 1ps

// Top-level wrapper for the streaming PCM FIR accelerator.
// On sample acceptance, the history buffer shifts in the new PCM word.
// The controller pairs history entries with coefficients and reuses the
// systolic MAC array for each group of taps. After the last group, the
// controller scales and saturates the sum and publishes one PCM result.
module fir_top #(
    parameter int NUM_TAPS   = 16, // FIR taps, history entries, and coefficient entries.
    parameter int NUM_PE     = 4,  // Physical MAC stages reused across tap groups.
    parameter int DATA_W     = 16, // Signed input and output PCM width.
    parameter int COEFF_W    = 16, // Signed coefficient word width.
    parameter int COEFF_FRAC = 15, // Coefficient fractional bits removed from the final sum.
    parameter logic signed [COEFF_W-1:0] RESET_COEFF = 2048, // Each tap resets to 1/16 with 15 fractional bits.
    parameter bit EXTERNAL_ARRAY = 0,
    parameter int ARRAY_ACC_W = DATA_W + COEFF_W + $clog2(NUM_TAPS)
)(
    input  logic clk,   // Shared rising-edge clock for the FIR datapath and controller.
    input  logic reset, // Synchronous active-high reset. Clears history and aborts active work.

    // Sample is accepted on a rising edge with sample_valid high and busy low.
    input  logic signed [DATA_W-1:0] sample_in,   // Incoming signed PCM sample.
    input  logic                     sample_valid, // High when sample_in is available.

    // Writes are accepted while idle. Pause sample_valid while loading a preset.
    input  logic                      coeff_we,   // Requests a coefficient write on this edge.
    input  logic [((NUM_TAPS > 1) ? $clog2(NUM_TAPS) : 1)-1:0] coeff_addr, // Selects the tap to update, from 0 through NUM_TAPS - 1.
    input  logic signed [COEFF_W-1:0] coeff_data, // Signed tap value with COEFF_FRAC fractional bits.

    output wire signed [DATA_W-1:0] sample_out,   // Filtered PCM. Holds the last result between updates.
    output wire                     output_valid, // High for one clock when sample_out is updated.
    output wire                     busy, // High while a sample is in flight.
    output wire                     mac_valid,
    input  wire                     mac_ready, mac_done,
    output wire signed [DATA_W-1:0] mac_samples [0:NUM_PE-1],
    output wire signed [COEFF_W-1:0] mac_coefficients [0:NUM_PE-1],
    output wire signed [ARRAY_ACC_W-1:0] mac_initial_sum,
    input  wire signed [ARRAY_ACC_W-1:0] mac_result
);

    // Signed sum width shared by the controller and array, covering all FIR taps.
    localparam int ACC_W = ARRAY_ACC_W;

    wire sample_accept; // Controller pulse that enables a history shift.
    wire coeff_write;   // Write enable delivered to the coefficient bank after the busy check.
    wire signed [DATA_W-1:0]  history      [0:NUM_TAPS-1]; // Newest sample at index 0.
    wire signed [COEFF_W-1:0] coefficients [0:NUM_TAPS-1]; // One coefficient per history index.

    // array_start launches one pass. array_done marks its registered sum as valid.
    wire array_start, array_done;
    wire signed [DATA_W-1:0]  array_samples      [0:NUM_PE-1]; // One sample per PE this pass.
    wire signed [COEFF_W-1:0] array_coefficients [0:NUM_PE-1]; // Matching coefficient per PE.
    // array_initial_sum seeds the pass. array_result adds this group's products.
    wire signed [ACC_W-1:0]   array_initial_sum, array_result;

    // Keep the coefficient bank stable throughout the processing of one sample.
    // An idle write on the sample acceptance edge is visible to the first LOAD.
    assign coeff_write = coeff_we && !busy;

    // Stores the most recent accepted PCM samples.
    fir_history #(
        .NUM_TAPS(NUM_TAPS),
        .DATA_W(DATA_W)
    ) history_buffer (
        .clk(clk),
        .rst(reset),
        .sample_accept(sample_accept),
        .sample_in(sample_in),
        .history(history)
    );

    // Stores the programmable tap weights and loads their defaults on reset.
    fir_coefficients #(
        .NUM_TAPS(NUM_TAPS),
        .COEFF_W(COEFF_W),
        .RESET_COEFF(RESET_COEFF)
    ) coefficient_bank (
        .clk(clk),
        .rst(reset),
        .coeff_we(coeff_write),
        .coeff_addr(coeff_addr),
        .coeff_data(coeff_data),
        .coefficients(coefficients)
    );

    // Schedules each group, carries the running sum, and produces the PCM output.
    fir_controller #(
        .NUM_TAPS(NUM_TAPS),
        .NUM_PE(NUM_PE),
        .DATA_W(DATA_W),
        .COEFF_W(COEFF_W),
        .COEFF_FRAC(COEFF_FRAC),
        .ACC_W(ACC_W)
    ) controller (
        .clk(clk),
        .rst(reset),
        .sample_valid(sample_valid),
        .sample_accept(sample_accept),
        .busy(busy),
        .history(history),
        .coefficients(coefficients),
        .array_ready(EXTERNAL_ARRAY ? mac_ready : 1'b1),
        .array_done(array_done),
        .array_result(array_result),
        .array_start(array_start),
        .array_samples(array_samples),
        .array_coefficients(array_coefficients),
        .array_initial_sum(array_initial_sum),
        .sample_out(sample_out),
        .output_valid(output_valid)
    );

    // Adds one group of products to the incoming sum using the registered PEs.
    assign mac_valid = EXTERNAL_ARRAY && array_start;
    assign mac_samples = array_samples;
    assign mac_coefficients = array_coefficients;
    assign mac_initial_sum = array_initial_sum;

    if (EXTERNAL_ARRAY) begin : g_external_array
        assign array_result = mac_result;
        assign array_done = mac_done;
    end else begin : g_local_array
        systolic_array #(
            .NUM_PE(NUM_PE),
            .DATA_W(DATA_W),
            .COEFF_W(COEFF_W),
            .ACC_W(ACC_W)
        ) mac_array (
            .clk(clk),
            .rst(reset),
            .start(array_start),
            .samples(array_samples),
            .coefficients(array_coefficients),
            .initial_sum(array_initial_sum),
            .result(array_result),
            .done(array_done)
        );
    end
endmodule
