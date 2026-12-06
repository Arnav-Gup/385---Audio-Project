`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Krishna Nathan
//
// Create Date: 12/03/2026 05:33:39 PM
// Design Name:
// Module Name: systolic_array
// Project Name:
// Target Devices:
// Tool Versions:
// Description: Instantiates NUM_PE copies of fir_pe module and connects their partial sums and valid signals
//
// Dependencies:
//
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////


module systolic_array #(
    parameter int NUM_PE = 4, // Number of physical processing elements; must be at least 1
    parameter int DATA_W = 16, // Width of each sample
    parameter int COEFF_W = 16, // Width of each coefficient
    parameter int ACC_W = 36 // Width of all partial sums and the result
    )(
        input logic clk, // shared clock for all PEs
        input logic rst, // Resets every PE and clears all in-flight valid signals
        input logic start, // Launches a calculation by supplying PE0's valid_in
        input logic signed [DATA_W-1:0] samples[0:NUM_PE-1], // Sample operand assigned to each PE
        input logic signed [COEFF_W-1:0] coefficients[0:NUM_PE-1], // Coefficient operand assigned to each PE
        input logic signed [ACC_W-1:0] initial_sum, // Starting sum applied to PE0
        output logic signed [ACC_W-1:0] result, // Output of the final PE
        output logic done // Final PE's valid signal; indicates that result is valid
    );

wire signed [ACC_W-1:0] psum [0:NUM_PE];
wire [NUM_PE:0] valid;

// Assign psum and valid vectors to store intermediate psum and valid signals
assign psum[0] = initial_sum;
assign valid[0] = start;

for(genvar i = 0; i < NUM_PE; i++) begin : gen_PE
    fir_pe #(
            .DATA_W(DATA_W),
            .COEFF_W(COEFF_W),
            .ACC_W(ACC_W)
    ) PE (
        .clk(clk),
        .rst(rst),
        .valid_in(valid[i]),
        .a(samples[i]),
        .b(coefficients[i]),
        .psum_in(psum[i]),
        .psum_out(psum[i+1]),
        .valid_out(valid[i+1])
     );
     end
assign result = psum[NUM_PE];
assign done = valid[NUM_PE];
endmodule
