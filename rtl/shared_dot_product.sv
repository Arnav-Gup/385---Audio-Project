`timescale 1ns / 1ps

// One in-flight group. Each client holds its operands until its done pulse.
// New groups are selected FIR, LMS, then spectrum. An accepted group
// owns the operands and result until done, regardless of newer requests.
module shared_dot_product #(
    parameter int NUM_PE = 4,
    parameter int DATA_W = 16,
    parameter int COEFF_W = 16,
    parameter int ACC_W = 39
)(
    input logic clk, reset,
    input logic fir_reserved, // FIR is busy or accepting a PCM sample.
    input logic fir_request, spectrum_request, lms_request,
    input logic lms_reserved, // LMS has an accepted pair or is taking one.
    output wire fir_ready, spectrum_ready, lms_ready,
    input logic signed [DATA_W-1:0] fir_samples [0:NUM_PE-1],
    input logic signed [DATA_W-1:0] spectrum_samples [0:NUM_PE-1],
    input logic signed [COEFF_W-1:0] fir_coeffs [0:NUM_PE-1],
    input logic signed [COEFF_W-1:0] spectrum_coeffs [0:NUM_PE-1],
    input logic signed [DATA_W-1:0] lms_samples [0:NUM_PE-1],
    input logic signed [COEFF_W-1:0] lms_coeffs [0:NUM_PE-1],
    input logic signed [ACC_W-1:0] fir_seed, spectrum_seed, lms_seed,
    output wire signed [ACC_W-1:0] result,
    output wire fir_done, spectrum_done, lms_done
);
    typedef enum logic [1:0] {FIR, LMS, SPECTRUM} client_t;
    logic active;
    client_t owner, launch_owner, selected_client;
    wire launch_fir = fir_ready && fir_request;
    wire launch_lms = lms_ready && lms_request;
    wire launch_spectrum = spectrum_ready && spectrum_request;
    wire launch = launch_fir || launch_lms || launch_spectrum;
    wire owner_is_spectrum = owner == SPECTRUM;
    wire array_done;
    wire signed [DATA_W-1:0] samples [0:NUM_PE-1];
    wire signed [COEFF_W-1:0] coeffs [0:NUM_PE-1];

    assign fir_ready = !reset && !active;
    assign lms_ready = fir_ready && !fir_request;
    assign spectrum_ready = lms_ready && !lms_request && !fir_reserved && !lms_reserved;
    assign fir_done = active && (owner == FIR) && array_done;
    assign lms_done = active && (owner == LMS) && array_done;
    assign spectrum_done = active && owner_is_spectrum && array_done;

    assign launch_owner = launch_spectrum ? SPECTRUM : launch_lms ? LMS : FIR;
    assign selected_client = active ? owner : launch_owner;

    for (genvar i = 0; i < NUM_PE; i++) begin : select_operands
        assign samples[i] = (selected_client == LMS) ? lms_samples[i] :
                            (selected_client == SPECTRUM) ? spectrum_samples[i] : fir_samples[i];
        assign coeffs[i] = (selected_client == LMS) ? lms_coeffs[i] :
                           (selected_client == SPECTRUM) ? spectrum_coeffs[i] : fir_coeffs[i];
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            active <= 1'b0;
            owner <= FIR;
        end else if (launch) begin
            active <= 1'b1;
            owner <= launch_owner;
        end else if (array_done) begin
            active <= 1'b0;
        end
    end

    systolic_array #(.NUM_PE(NUM_PE), .DATA_W(DATA_W), .COEFF_W(COEFF_W), .ACC_W(ACC_W)) array_i (
        .clk(clk), .rst(reset), .start(launch),
        .samples(samples), .coefficients(coeffs),
        .initial_sum((selected_client == LMS) ? lms_seed :
                     (selected_client == SPECTRUM) ? spectrum_seed : fir_seed),
        .result(result), .done(array_done)
    );
endmodule
