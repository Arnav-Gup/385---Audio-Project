`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Krishna Nathan
//
// Create Date: 12/02/2026 11:45:40 PM
// Design Name:
// Module Name: fir_pe
// Project Name:
// Target Devices:
// Tool Versions:
// Description: Describes processing element hardware. When inputs valid, computes psum_out <- psum_in + a * b
// Stores the result on a rising clock edge
//
// Dependencies:
//
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////


module fir_pe #(
    parameter int DATA_W  = 16, // Number of bits in sample operand a
    parameter int COEFF_W = 16, // Number of bits in coefficient operand b
    parameter int ACC_W   = 36 // Number of bits in the incoming and outgoing partial sums
)(
    input  logic clk, // clock that controls when registers update
    input  logic rst, // active high synchronous reset
    input  logic valid_in, // current data is for legitimate computation (indicates a, b, psum_in form valid calculation)
    input  logic signed [DATA_W-1:0]  a, // for audio data signal values sample operand
    input  logic signed [COEFF_W-1:0] b, // for FIR filter coefficient values coefficient operand
    input  logic signed [ACC_W-1:0]   psum_in, // value from previous PE (accumulated input) sum of terms already calculated
    output logic signed [ACC_W-1:0] psum_out, // output value from future PE (accumulated output) registered result after adding this PE's product
    output logic valid_out // Indicates that psum_out contains a valid result
);
/* Condition    psum_out    valid_out after the edge
   rst = 1      Zero            0
 rst=1,valid_in=1 psum_in + a*b  1
 rst=0,valid_in=0 Holds its previous value   0 */

    localparam int PRODUCT_W = DATA_W + COEFF_W;

    logic signed [PRODUCT_W-1:0] product;
    logic signed [ACC_W-1:0] product_ext;

    assign product = a * b;

    // Signed assignment sign-extends the product.
    // ACC_W must be at least PRODUCT_W.
    assign product_ext = product;

    always_ff @(posedge clk) begin
        if (rst) begin
            psum_out  <= 1'b0;
            valid_out <= 1'b0;
        end else begin
            valid_out <= valid_in;

            if (valid_in)
                psum_out <= psum_in + product_ext;
        end
    end

endmodule