`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/10/2026 12:43:36 AM
// Design Name: 
// Module Name: lms_controller
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
/* 	Owns the reference history, adaptive weights, step-size scaling, and state machine. 
Submits estimate and update requests and publishes the residual PCM. */
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module lms_controller #(
    parameter int NUM_TAPS = 16, 
    parameter int NUM_PE = 4, 
    parameter int ACC_W = 39, 
    parameter int WEIGHT_FRAC = 23, 
    parameter int MU_SHIFT = 6
)(
    input logic clk,
    input logic reset, // Shared audio clock and active-high synchronous reset. Reset clears the reference history and weights and cancels in-flight work.
    
    // Both input samples are accepted together.
    input  logic signed [15:0] noisy_sample,
    input  logic signed [15:0] reference_sample, //	Signed 16-bit samples for the same sample instant. noisy_sample contains the speech and noise. reference_sample represents the unwanted signal.
    input  logic               sample_valid, //	A sample pair is accepted on a rising edge when both are high. The controller keeps sample_ready low until it finishes processing that pair.
    output logic               sample_ready, // 
    input  logic               adapt_enable, // 	Captured with the pair. High permits weight updates. Low freezes the weights.
     // The residual is the cleaned PCM sent downstream.
    output logic signed [15:0] cleaned_sample, // 	The signed, saturated residual and its one-clock valid pulse. The residual can be published while the weight updates are still running.
    output logic               output_valid,

    // Request one group from the shared systolic array.
    output logic                    mac_request, // The shared scheduler accepts a group on a rising edge when both are high. Hold the request until acceptance and keep the operands stable through mac_done.
    input  logic                    mac_ready,
    output logic signed [15:0]      mac_samples [0:NUM_PE-1], // One signed operand pair per PE, plus the starting partial sum for the group.
    output logic signed [15:0]      mac_coeffs  [0:NUM_PE-1],
    output logic signed [ACC_W-1:0] mac_seed,

    // The scheduler returns completion to this client.
    input  logic signed [ACC_W-1:0] mac_result,
    input  logic                    mac_done // The raw signed sum and the completion pulse routed specifically to the LMS client.
    );


    // The MAC takes signed 16-bit PCM and Q1.15 coefficients. The weights
    // retain extra fractional bits so updates smaller than one MAC LSB can add up.
    localparam int PCM_FRAC = 15;
    localparam int WEIGHT_W = WEIGHT_FRAC + 1;
    localparam int COEFF_SHIFT = WEIGHT_FRAC - PCM_FRAC;
    localparam int UPDATE_SHIFT = 2 * PCM_FRAC + MU_SHIFT - WEIGHT_FRAC;
    localparam int NUM_GROUPS = (NUM_TAPS + NUM_PE - 1) / NUM_PE;
    localparam int GROUP_W = (NUM_GROUPS > 1) ? $clog2(NUM_GROUPS) : 1;
    localparam int TAP_W = (NUM_TAPS > 1) ? $clog2(NUM_TAPS) : 1;
    localparam logic [GROUP_W-1:0] LAST_GROUP = GROUP_W'(NUM_GROUPS - 1);
    localparam logic [TAP_W-1:0] LAST_TAP = TAP_W'(NUM_TAPS - 1);
    localparam logic signed [WEIGHT_W-1:0] WEIGHT_MAX = {1'b0, {WEIGHT_FRAC{1'b1}}};
    localparam logic signed [WEIGHT_W-1:0] WEIGHT_MIN = {1'b1, {WEIGHT_FRAC{1'b0}}};

    // Supported parameters: NUM_TAPS and NUM_PE >= 1, WEIGHT_FRAC in
    // 15..30, MU_SHIFT >= 0, and ACC_W wide enough for all tap products.
    typedef enum logic [2:0] {
        IDLE, ESTIMATE_REQUEST, ESTIMATE_WAIT, EMIT_RESIDUAL,
        UPDATE_REQUEST, UPDATE_WAIT, UPDATE_COMMIT
    } state_t;

    state_t state, next_state;
    logic signed [15:0] reference_history [0:NUM_TAPS-1];
    logic signed [WEIGHT_W-1:0] weights [0:NUM_TAPS-1];
    logic signed [15:0] noisy_q, error_q;
    logic adapt_q;
    logic [GROUP_W-1:0] estimate_group;
    logic [TAP_W-1:0] update_tap;
    logic signed [ACC_W-1:0] estimate_sum;
    logic signed [ACC_W:0] residual_wide, product_wide, weight_delta;
    logic signed [ACC_W:0] weight_delta_q;
    logic signed [ACC_W+1:0] weight_next_wide;
    logic signed [15:0] residual_pcm;

    // 1. Output logic and combinational arithmetic.
    always_comb begin : OUTPUT_LOGIC
        sample_ready = !reset && (state == IDLE);
        mac_request = !reset && ((state == ESTIMATE_REQUEST) || (state == UPDATE_REQUEST));
        mac_seed = '0;
        for (int lane = 0; lane < NUM_PE; lane++) begin
            mac_samples[lane] = '0;
            mac_coeffs[lane] = '0;
        end

        unique case (state)
            ESTIMATE_REQUEST, ESTIMATE_WAIT: begin
                // Pass the running sum to the next group. Keep all operands
                // steady in WAIT because later PEs sample them after launch.
                mac_seed = estimate_sum;
                for (int lane = 0; lane < NUM_PE; lane++) begin
                    int tap_index;
                    tap_index = int'(estimate_group) * NUM_PE + lane;
                    if (tap_index < NUM_TAPS) begin
                        mac_samples[lane] = reference_history[tap_index];
                        mac_coeffs[lane] = 16'(weights[tap_index] >>> COEFF_SHIFT);
                    end
                end
            end
            UPDATE_REQUEST, UPDATE_WAIT: begin
                // One active lane gives back error * reference for this tap.
                // The seed and other lanes stay zero.
                mac_samples[0] = reference_history[update_tap];
                mac_coeffs[0] = error_q;
            end
            default: begin
                // Idle and residual states submit no MAC work.
            end
        endcase

        // Remove the Q1.15 coefficient scale, then subtract before clipping.
        residual_wide = noisy_q - (estimate_sum >>> PCM_FRAC);
        if (residual_wide > 16'sh7fff)
            residual_pcm = 16'sh7fff;
        else if (residual_wide < 16'sh8000)
            residual_pcm = 16'sh8000;
        else
            residual_pcm = residual_wide[15:0];

        // Convert Q30 product to the weight's fractional scale and apply
        // mu = 2^-MU_SHIFT. Truncate toward zero for symmetric small updates.
        product_wide = mac_result;
        if (product_wide < 0)
            weight_delta = -((-product_wide) >>> UPDATE_SHIFT);
        else
            weight_delta = product_wide >>> UPDATE_SHIFT;
        // Register the signed MAC update before adding it to the weight. This
        // keeps the MAC output path out of the update add/saturate logic.
        weight_next_wide = weights[update_tap] + weight_delta_q;
    end

    // 2. Next-state logic. Each request waits for an arbiter grant, then
    // waits for the corresponding completion before changing operands.
    always_comb begin : NEXT_STATE_LOGIC
        next_state = state;
        unique case (state)
            IDLE: if (sample_valid && sample_ready) next_state = ESTIMATE_REQUEST;
            ESTIMATE_REQUEST: if (mac_ready) next_state = ESTIMATE_WAIT;
            ESTIMATE_WAIT: if (mac_done) begin
                if (estimate_group == LAST_GROUP) next_state = EMIT_RESIDUAL;
                else next_state = ESTIMATE_REQUEST;
            end
            EMIT_RESIDUAL: next_state = adapt_q ? UPDATE_REQUEST : IDLE;
            UPDATE_REQUEST: if (mac_ready) next_state = UPDATE_WAIT;
            UPDATE_WAIT: if (mac_done) next_state = UPDATE_COMMIT;
            UPDATE_COMMIT: if (update_tap == LAST_TAP) next_state = IDLE;
                           else next_state = UPDATE_REQUEST;
            default: next_state = IDLE;
        endcase
    end

    // 3. Register updates. History and the captured residual remain stable
    // until all updates for this sample have finished.
    always_ff @(posedge clk) begin : REGISTER_UPDATE
        if (reset) begin
            state <= IDLE;
            noisy_q <= '0;
            error_q <= '0;
            adapt_q <= 1'b0;
            estimate_group <= '0;
            update_tap <= '0;
            estimate_sum <= '0;
            weight_delta_q <= '0;
            cleaned_sample <= '0;
            output_valid <= 1'b0;
            for (int tap = 0; tap < NUM_TAPS; tap++) begin
                reference_history[tap] <= '0;
                weights[tap] <= '0;
            end
        end else begin
            state <= next_state;
            output_valid <= 1'b0;

            unique case (state)
                IDLE: if (sample_valid && sample_ready) begin
                    noisy_q <= noisy_sample;
                    adapt_q <= adapt_enable;
                    estimate_group <= '0;
                    update_tap <= '0;
                    estimate_sum <= '0;
                    reference_history[0] <= reference_sample;
                    for (int tap = 1; tap < NUM_TAPS; tap++)
                        reference_history[tap] <= reference_history[tap-1];
                end
                ESTIMATE_WAIT: if (mac_done) begin
                    estimate_sum <= mac_result;
                    if (estimate_group != LAST_GROUP)
                        estimate_group <= estimate_group + 1'b1;
                end
                EMIT_RESIDUAL: begin
                    cleaned_sample <= residual_pcm;
                    error_q <= residual_pcm; // Saturated to fit the 16-bit MAC lane.
                    output_valid <= 1'b1;
                end
                UPDATE_WAIT: if (mac_done) begin
                    weight_delta_q <= weight_delta;
                end
                UPDATE_COMMIT: begin
                    if (weight_next_wide > WEIGHT_MAX)
                        weights[update_tap] <= WEIGHT_MAX;
                    else if (weight_next_wide < WEIGHT_MIN)
                        weights[update_tap] <= WEIGHT_MIN;
                    else
                        weights[update_tap] <= weight_next_wide[WEIGHT_W-1:0];
                    if (update_tap != LAST_TAP)
                        update_tap <= update_tap + 1'b1;
                end
                default: begin
                    // Request states hold the prepared operands through grant.
                end
            endcase
        end
    end
endmodule
