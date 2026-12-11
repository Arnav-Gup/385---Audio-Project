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
    parameter bit ENABLE_SPECTRUM = 0, // Enable the background DFT bin.
    parameter bit ENABLE_IO_CLIENTS = 0, // Share the live array with the capture and gain controllers.
    parameter bit ENABLE_LMS = 0 // Add the 16-bit LMS client to the shared array.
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
    output wire                     busy, // High while an FIR sample is in flight.

    input logic signed [15:0] lms_noisy_sample, lms_reference_sample,
    input logic lms_sample_valid, lms_adapt_enable,
    output wire lms_sample_ready,
    output wire signed [15:0] lms_cleaned_sample,
    output wire lms_output_valid,

    input logic capture_request, gain_request,
    input logic reverb_request, reverb_reserved,
    input logic signed [15:0] reverb_sample,
    input logic signed [17:0] reverb_coefficient,
    input logic signed [15:0] capture_samples [0:NUM_PE-1],
    input logic signed [17:0] capture_coeffs [0:NUM_PE-1],
    input logic signed [41:0] capture_seed,
    input logic signed [DATA_W-1:0] gain_sample,
    input logic signed [15:0] gain_coeff,
    output wire capture_ready, capture_done, gain_ready, gain_done, reverb_ready, reverb_done,
    output wire signed [41:0] io_result
);

    // Signed sum width shared by the controller and array, covering all FIR taps.
    localparam int FIR_LMS_TERMS = (ENABLE_LMS && NUM_TAPS < 16) ? 16 : NUM_TAPS;
    localparam int ACC_TERMS = (ENABLE_SPECTRUM && FIR_LMS_TERMS < 128) ? 128 : FIR_LMS_TERMS;
    localparam int ACC_W = DATA_W + COEFF_W + $clog2(ACC_TERMS);

    wire sample_accept; // Controller pulse that enables a history shift.
    wire coeff_write;   // Write enable delivered to the coefficient bank after the busy check.
    wire signed [DATA_W-1:0]  history      [0:NUM_TAPS-1]; // Newest sample at index 0.
    wire signed [COEFF_W-1:0] coefficients [0:NUM_TAPS-1]; // One coefficient per history index.

    // The FIR holds this request and its operands until the shared MAC accepts the group.
    wire array_start, array_ready, array_done;
    wire signed [DATA_W-1:0]  array_samples      [0:NUM_PE-1]; // One sample per PE this pass.
    wire signed [COEFF_W-1:0] array_coefficients [0:NUM_PE-1]; // Matching coefficient per PE.
    // array_initial_sum seeds the pass. array_result adds this group's products.
    wire signed [ACC_W-1:0]   array_initial_sum, array_result;
    wire spectrum_request, spectrum_ready, spectrum_done;
    wire signed [DATA_W-1:0]  spectrum_samples [0:NUM_PE-1];
    wire signed [COEFF_W-1:0] spectrum_coeffs [0:NUM_PE-1];
    wire signed [ACC_W-1:0]   spectrum_seed;
    wire lms_request, lms_ready, lms_done, lms_reserved;
    wire signed [DATA_W-1:0]  lms_samples [0:NUM_PE-1];
    wire signed [COEFF_W-1:0] lms_coeffs [0:NUM_PE-1];
    wire signed [ACC_W-1:0]   lms_seed;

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
        .array_done(array_done),
        .array_result(array_result),
        .array_start(array_start),
        .array_ready(array_ready),
        .array_samples(array_samples),
        .array_coefficients(array_coefficients),
        .array_initial_sum(array_initial_sum),
        .sample_out(sample_out),
        .output_valid(output_valid)
    );

    localparam int MAC_COEFF_W = ENABLE_IO_CLIENTS && COEFF_W < 18 ? 18 : COEFF_W;
    localparam int MAC_ACC_W = ENABLE_IO_CLIENTS && ACC_W < 42 ? 42 : ACC_W;
    wire signed [MAC_COEFF_W-1:0] fir_mac_coeffs [0:NUM_PE-1];
    wire signed [MAC_COEFF_W-1:0] lms_mac_coeffs [0:NUM_PE-1];
    wire signed [MAC_COEFF_W-1:0] spectrum_mac_coeffs [0:NUM_PE-1];
    wire signed [MAC_COEFF_W-1:0] capture_mac_coeffs [0:NUM_PE-1];
    wire signed [DATA_W-1:0] capture_mac_samples [0:NUM_PE-1];
    wire signed [DATA_W-1:0] reverb_mac_sample;
    wire signed [MAC_COEFF_W-1:0] reverb_mac_coefficient;
    wire signed [MAC_ACC_W-1:0] mac_result;
    assign array_result = ACC_W'(mac_result);
    assign io_result = 42'(mac_result);
    assign reverb_mac_sample = DATA_W'(reverb_sample);
    assign reverb_mac_coefficient = MAC_COEFF_W'(reverb_coefficient);

    for (genvar lane = 0; lane < NUM_PE; lane++) begin : g_mac_width
        assign fir_mac_coeffs[lane] = MAC_COEFF_W'(array_coefficients[lane]);
        assign lms_mac_coeffs[lane] = MAC_COEFF_W'(lms_coeffs[lane]);
        assign spectrum_mac_coeffs[lane] = MAC_COEFF_W'(spectrum_coeffs[lane]);
        assign capture_mac_coeffs[lane] = MAC_COEFF_W'(capture_coeffs[lane]);
        assign capture_mac_samples[lane] = DATA_W'(capture_samples[lane]);
    end

    // The scheduler owns one physical MAC array. FIR and LMS submit real-time
    // groups and the spectrum bin uses the gaps between audio samples.
    shared_dot_product #(
        .NUM_PE(NUM_PE), .DATA_W(DATA_W), .COEFF_W(MAC_COEFF_W), .ACC_W(MAC_ACC_W),
        .ENABLE_IO_CLIENTS(ENABLE_IO_CLIENTS)
    ) mac (
        .clk(clk), .reset(reset), .fir_reserved(busy || sample_valid),
        .fir_request(array_start), .fir_ready(array_ready),
        .fir_samples(array_samples), .fir_coeffs(fir_mac_coeffs), .fir_seed(MAC_ACC_W'(array_initial_sum)),
        .spectrum_request(spectrum_request), .spectrum_ready(spectrum_ready),
        .spectrum_samples(spectrum_samples), .spectrum_coeffs(spectrum_mac_coeffs),
        .spectrum_seed(MAC_ACC_W'(spectrum_seed)),
        .lms_reserved(lms_reserved), .lms_request(lms_request), .lms_ready(lms_ready),
        .lms_samples(lms_samples), .lms_coeffs(lms_mac_coeffs), .lms_seed(MAC_ACC_W'(lms_seed)),
        .result(mac_result), .fir_done(array_done), .spectrum_done(spectrum_done), .lms_done(lms_done),
        .capture_request(capture_request), .capture_ready(capture_ready), .capture_done(capture_done),
        .capture_samples(capture_mac_samples), .capture_coeffs(capture_mac_coeffs), .capture_seed(MAC_ACC_W'(capture_seed)),
        .gain_request(gain_request), .gain_ready(gain_ready), .gain_done(gain_done),
        .gain_sample(gain_sample), .gain_coeff(MAC_COEFF_W'(gain_coeff)),
        .reverb_request(reverb_request), .reverb_reserved(reverb_reserved),
        .reverb_sample(reverb_mac_sample), .reverb_coefficient(reverb_mac_coefficient),
        .reverb_ready(reverb_ready), .reverb_done(reverb_done)
    );

    if (ENABLE_LMS && DATA_W == 16 && COEFF_W == 16) begin : g_lms
        assign lms_reserved = !lms_sample_ready || lms_sample_valid;
        lms_controller #(.NUM_TAPS(16), .NUM_PE(NUM_PE), .ACC_W(ACC_W)) controller (
            .clk(clk), .reset(reset), .noisy_sample(lms_noisy_sample), .reference_sample(lms_reference_sample),
            .sample_valid(lms_sample_valid), .sample_ready(lms_sample_ready), .adapt_enable(lms_adapt_enable),
            .cleaned_sample(lms_cleaned_sample), .output_valid(lms_output_valid),
            .mac_request(lms_request), .mac_ready(lms_ready),
            .mac_samples(lms_samples), .mac_coeffs(lms_coeffs), .mac_seed(lms_seed),
            .mac_result(array_result), .mac_done(lms_done)
        );
    end else begin : g_no_lms
        assign lms_sample_ready = 1'b0;
        assign lms_cleaned_sample = '0;
        assign lms_output_valid = 1'b0;
        assign lms_reserved = 1'b0;
        assign lms_request = 1'b0;
        assign lms_seed = '0;
        for (genvar i = 0; i < NUM_PE; i++) begin : unused_operands
            assign lms_samples[i] = '0;
            assign lms_coeffs[i] = '0;
        end
    end

    if (ENABLE_SPECTRUM) begin : g_spectrum
        // Retain raw bin outputs in the live build for optional debug probing.
        (* MARK_DEBUG = "TRUE" *) wire signed [ACC_W-1:0] bin_real, bin_imag;
        (* MARK_DEBUG = "TRUE" *) wire bin_valid;

        spectrum_bin #(
            .NUM_PE(NUM_PE), .DATA_W(DATA_W), .COEFF_W(COEFF_W), .ACC_W(ACC_W)
        ) analyzer (
            .clk(clk), .reset(reset), .sample_in(sample_in), .sample_accept(sample_accept),
            .request(spectrum_request), .ready(spectrum_ready),
            .samples(spectrum_samples), .coeffs(spectrum_coeffs), .seed(spectrum_seed),
            .result(array_result), .done(spectrum_done),
            .bin_real(bin_real), .bin_imag(bin_imag), .bin_valid(bin_valid)
        );
    end else begin : g_fir_only
        assign spectrum_request = 1'b0;
        assign spectrum_seed = '0;
        for (genvar i = 0; i < NUM_PE; i++) begin : unused_operands
            assign spectrum_samples[i] = '0;
            assign spectrum_coeffs[i] = '0;
        end
    end

endmodule
