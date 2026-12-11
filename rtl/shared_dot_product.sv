`timescale 1ns / 1ps

// One in-flight group. Each client holds its operands until its done pulse.
// New groups are selected capture, FIR, LMS, gain, reverb, then spectrum. An accepted group
// owns the operands and result until done, regardless of newer requests.
module shared_dot_product #(
    parameter int NUM_PE = 4,
    parameter int DATA_W = 16,
    parameter int COEFF_W = 16,
    parameter int ACC_W = 39,
    parameter bit ENABLE_IO_CLIENTS = 0
)(
    input logic clk, reset,
    input logic fir_reserved, // FIR is busy or accepting a PCM sample.
    input logic fir_request, spectrum_request, lms_request,
    input logic lms_reserved, // LMS has an accepted pair or is taking one.
    output wire fir_ready, spectrum_ready, lms_ready, reverb_ready,
    input logic signed [DATA_W-1:0] fir_samples [0:NUM_PE-1],
    input logic signed [DATA_W-1:0] spectrum_samples [0:NUM_PE-1],
    input logic signed [COEFF_W-1:0] fir_coeffs [0:NUM_PE-1],
    input logic signed [COEFF_W-1:0] spectrum_coeffs [0:NUM_PE-1],
    input logic signed [DATA_W-1:0] lms_samples [0:NUM_PE-1],
    input logic signed [COEFF_W-1:0] lms_coeffs [0:NUM_PE-1],
    input logic signed [ACC_W-1:0] fir_seed, spectrum_seed, lms_seed,
    output wire signed [ACC_W-1:0] result,
    output wire fir_done, spectrum_done, lms_done,
    input logic capture_request, gain_request, reverb_request,
    input logic reverb_reserved,
    input logic signed [DATA_W-1:0] reverb_sample,
    input logic signed [COEFF_W-1:0] reverb_coefficient,
    input logic signed [DATA_W-1:0] capture_samples [0:NUM_PE-1], gain_sample,
    input logic signed [COEFF_W-1:0] capture_coeffs [0:NUM_PE-1], gain_coeff,
    input logic signed [ACC_W-1:0] capture_seed,
    output wire capture_ready, capture_done, gain_ready, gain_done, reverb_done
);
    typedef enum logic [2:0] {FIR, LMS, SPECTRUM, CAPTURE, GAIN, REVERB} client_t;
    logic active, pending_launch;
    client_t owner, pending_owner, launch_owner, selected_client;
    wire launch_fir = fir_ready && fir_request;
    wire launch_lms = lms_ready && lms_request;
    wire launch_spectrum = spectrum_ready && spectrum_request;
    wire launch_capture = capture_ready && capture_request;
    wire launch_gain = gain_ready && gain_request;
    wire launch_reverb = reverb_ready && reverb_request;
    wire launch_request = launch_capture || launch_fir || launch_lms || launch_gain || launch_reverb || launch_spectrum;
    wire owner_is_spectrum = owner == SPECTRUM;
    wire array_done;
    wire signed [DATA_W-1:0] samples [0:NUM_PE-1];
    wire signed [COEFF_W-1:0] coeffs [0:NUM_PE-1];

    wire array_idle = !reset && !active && !pending_launch;
    assign capture_ready = ENABLE_IO_CLIENTS && array_idle;
    assign fir_ready = array_idle && !(ENABLE_IO_CLIENTS && capture_request);
    assign lms_ready = fir_ready && !fir_request;
    assign gain_ready = ENABLE_IO_CLIENTS && lms_ready && !lms_request;
    assign reverb_ready = ENABLE_IO_CLIENTS && gain_ready && !gain_request;
    assign spectrum_ready = lms_ready && !lms_request &&
                            !(ENABLE_IO_CLIENTS && gain_request) &&
                            !(ENABLE_IO_CLIENTS && (reverb_request || reverb_reserved)) && !fir_reserved && !lms_reserved;
    assign capture_done = ENABLE_IO_CLIENTS && active && (owner == CAPTURE) && array_done;
    assign gain_done = ENABLE_IO_CLIENTS && active && (owner == GAIN) && array_done;
    assign reverb_done = ENABLE_IO_CLIENTS && active && (owner == REVERB) && array_done;
    assign fir_done = active && (owner == FIR) && array_done;
    assign lms_done = active && (owner == LMS) && array_done;
    assign spectrum_done = active && owner_is_spectrum && array_done;

    assign launch_owner = launch_capture ? CAPTURE : launch_gain ? GAIN : launch_reverb ? REVERB :
                          launch_spectrum ? SPECTRUM : launch_lms ? LMS : FIR;
    // Snapshot the arbitration result and all operands one cycle before the
    // systolic array starts. This breaks the client-state-to-DSP input path.
    assign selected_client = launch_owner;

    logic signed [DATA_W-1:0] launch_samples_q [0:NUM_PE-1];
    logic signed [COEFF_W-1:0] launch_coeffs_q [0:NUM_PE-1];
    logic signed [ACC_W-1:0] launch_seed_q;
    wire signed [DATA_W-1:0] array_samples [0:NUM_PE-1];
    wire signed [COEFF_W-1:0] array_coeffs [0:NUM_PE-1];

    for (genvar i = 0; i < NUM_PE; i++) begin : select_operands
        assign samples[i] = (ENABLE_IO_CLIENTS && selected_client == CAPTURE) ? capture_samples[i] :
                            (ENABLE_IO_CLIENTS && selected_client == GAIN) ? (i == 0 ? gain_sample : '0) :
                            (ENABLE_IO_CLIENTS && selected_client == REVERB) ? (i == 0 ? reverb_sample : '0) :
                            (selected_client == LMS) ? lms_samples[i] :
                            (selected_client == SPECTRUM) ? spectrum_samples[i] : fir_samples[i];
        assign coeffs[i] = (ENABLE_IO_CLIENTS && selected_client == CAPTURE) ? capture_coeffs[i] :
                           (ENABLE_IO_CLIENTS && selected_client == GAIN) ? (i == 0 ? gain_coeff : '0) :
                           (ENABLE_IO_CLIENTS && selected_client == REVERB) ? (i == 0 ? reverb_coefficient : '0) :
                           (selected_client == LMS) ? lms_coeffs[i] :
                           (selected_client == SPECTRUM) ? spectrum_coeffs[i] : fir_coeffs[i];
        assign array_samples[i] = launch_samples_q[i];
        assign array_coeffs[i] = launch_coeffs_q[i];
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            active <= 1'b0;
            pending_launch <= 1'b0;
            owner <= FIR;
            pending_owner <= FIR;
            launch_seed_q <= '0;
            for (int i = 0; i < NUM_PE; i++) begin
                launch_samples_q[i] <= '0;
                launch_coeffs_q[i] <= '0;
            end
        end else begin
            pending_launch <= launch_request;
            if (launch_request) begin
                pending_owner <= launch_owner;
                launch_seed_q <= (ENABLE_IO_CLIENTS && selected_client == CAPTURE) ? capture_seed :
                                 (ENABLE_IO_CLIENTS && selected_client == GAIN) ? {ACC_W{1'b0}} :
                                 (ENABLE_IO_CLIENTS && selected_client == REVERB) ? {ACC_W{1'b0}} :
                                 (selected_client == LMS) ? lms_seed :
                                 (selected_client == SPECTRUM) ? spectrum_seed : fir_seed;
                for (int i = 0; i < NUM_PE; i++) begin
                    launch_samples_q[i] <= samples[i];
                    launch_coeffs_q[i] <= coeffs[i];
                end
            end
            if (pending_launch) begin
                active <= 1'b1;
                owner <= pending_owner;
            end else if (array_done) begin
                active <= 1'b0;
            end
        end
    end

    systolic_array #(.NUM_PE(NUM_PE), .DATA_W(DATA_W), .COEFF_W(COEFF_W), .ACC_W(ACC_W)) array_i (
        .clk(clk), .rst(reset), .start(pending_launch),
        .samples(array_samples), .coefficients(array_coeffs),
        .initial_sum(launch_seed_q),
        .result(result), .done(array_done)
    );
endmodule
