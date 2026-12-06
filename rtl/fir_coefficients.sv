`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Krishna Nathan
//
// Create Date: 12/05/2026 04:58:43 PM
// Design Name:
// Module Name: fir_coefficients
// Project Name:
// Target Devices:
// Tool Versions:
// Description: fir_coefficients.sv is the FIR's programmable coefficient bank.
// It stores h[0] through h[NUM_TAPS-1] and exposes all of them to the FIR controller.
// The controller pairs coefficients[k] with history[k] when it loads a group into the systolic array.
// Unlike the history entries, each coefficient stays at its tap index. A write to address 5 replaces h[5] and leaves the other taps alone.
//
// Dependencies:
//
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////


module fir_coefficients #(
    parameter int NUM_TAPS = 16,
    parameter int COEFF_W = 16,
    parameter logic signed [COEFF_W-1:0] RESET_COEFF = 2048
)(
    input logic clk, // Coefficient writes take effect on the rising edge.
    input logic rst, // Active-high synchronous reset. Loads the default filter.
    input logic coeff_we, // Enables a write on this edge.
    input logic [((NUM_TAPS > 1) ? $clog2(NUM_TAPS) : 1)-1:0] coeff_addr, // Selects which tap to write, from 0 through 15.
    input logic signed [COEFF_W-1:0] coeff_data, // New coefficient, encoded with 15 fractional bits.
    output logic signed [COEFF_W-1:0] coefficients [0:NUM_TAPS-1] // All tap values, available directly to the controller.
);

always_ff @(posedge clk)
begin
    if(rst) // load RESET_COEFF into all entries, even if coeff_we is high
    begin
        for(int i = 0; i < NUM_TAPS; i++)
        begin
            coefficients[i] <= RESET_COEFF;
        end
    end
    else
    begin
        if(coeff_we && (coeff_addr < NUM_TAPS))
        begin
            coefficients[coeff_addr] <= coeff_data;
        end
    end
end

endmodule
