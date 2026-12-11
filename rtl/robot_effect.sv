`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Krishna Nathan
// 
// Create Date: 12/08/2026 11:58:15 PM
// Design Name: 
// Module Name: robot_effect
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: Remove the PCM's DC offset before applying square-wave modulation.
// With the default parameters at 16 kHz, pass 80 centered samples, then
// invert the next 80 to produce the 100 Hz Robot effect. Idle clocks leave
// both the DC estimate and the carrier phase unchanged.
//
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module robot_effect #(
    parameter int DATA_W = 16,
    parameter int HALF_PERIOD_SAMPLES = 80,
    parameter int DC_SHIFT = 6
)(
    input logic clk, 
    input logic rst, // Active-high synchronous reset
    input logic signed [DATA_W-1:0] sample_in, // Incoming PCM sample
    input logic sample_valid, // Accept sample_in on this edge
    output logic signed [DATA_W-1:0] sample_out, // Registered modulated PCM
    output logic output_valid // sample_out is valid this cycle
);

localparam int COUNT_W = (HALF_PERIOD_SAMPLES > 1) ? $clog2(HALF_PERIOD_SAMPLES) : 1;
localparam logic [COUNT_W-1:0] LAST_COUNT = COUNT_W'(HALF_PERIOD_SAMPLES - 1);
localparam logic signed [DATA_W-1:0] PCM_MIN = {1'b1, {(DATA_W-1){1'b0}}};
localparam logic signed [DATA_W-1:0] PCM_MAX = {1'b0, {(DATA_W-1){1'b1}}};
localparam int DC_FRAC = 8;        // Fractional bits keep the estimate accurate near zero.

logic [COUNT_W-1:0] phase_count;  // Valid samples seen in this half-period
logic invert_sample;             // 0 multiplies by +1, 1 multiplies by -1
logic signed [DATA_W+DC_FRAC-1:0] dc_estimate_q;

// Widen the subtraction so extremes of opposite signs cannot wrap.
wire signed [DATA_W+DC_FRAC:0] input_q = {sample_in[DATA_W-1], sample_in, {DC_FRAC{1'b0}}};
wire signed [DATA_W+DC_FRAC:0] dc_error_q = input_q - dc_estimate_q;
wire signed [DATA_W:0] centered_sample = dc_error_q >>> DC_FRAC;
wire signed [DATA_W:0] modulated_sample = invert_sample ? -centered_sample : centered_sample;

always_ff @(posedge clk) begin
        if (rst) begin
            phase_count   <= '0;
            invert_sample <= 1'b0;
            dc_estimate_q <= '0;
            sample_out    <= '0;
            output_valid  <= 1'b0;
        end else begin
            output_valid <= sample_valid;

            if (sample_valid) begin
                // Track the slow offset before modulation so quiet mic DC
                // does not turn into a square-wave tone.
                dc_estimate_q <= dc_estimate_q + (dc_error_q >>> DC_SHIFT);

                if (modulated_sample > PCM_MAX)
                    sample_out <= PCM_MAX;
                else if (modulated_sample < PCM_MIN)
                    sample_out <= PCM_MIN;
                else
                    sample_out <= modulated_sample[DATA_W-1:0];

                // The current sample uses the current sign. The new sign
                // takes effect on the next accepted sample.
                if (phase_count == LAST_COUNT) begin
                    phase_count   <= '0;
                    invert_sample <= ~invert_sample;
                end else begin
                    phase_count <= phase_count + 1'b1;
                end
            end
        end
    end
endmodule
