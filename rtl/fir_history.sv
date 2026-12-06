`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Krishna Nathan
//
// Create Date: 12/05/2026 04:29:54 PM
// Design Name:
// Module Name: fir_history
// Project Name:
// Target Devices:
// Tool Versions:
// Description: Stores FIR's 16 most recently accepted PCM samples.
// Gives the FIR controller sample side of the convolution.
// After accepting x[n], history[k] holds x[n - k], so tap k pairs history[k] with coefficient h[k]
//
// Dependencies:
//
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////


module fir_history #(
    parameter int NUM_TAPS = 16,
    parameter int DATA_W = 16
)(
    input logic clk, // History updates on the rising edge
    input logic rst, // Active-high synchronous reset. Clear every history entry to zero.
    input logic sample_accept, // High on an edge when the FIR controller accepts a new sample.
    input logic signed [DATA_W-1:0] sample_in, // Incoming PCM sample
    output logic signed [DATA_W-1:0] history [0:NUM_TAPS-1] // history[0] is newest and history[NUM_TAPS-1] is oldest
);

// History buffer essentially performs right shift with serial input since sample_in is shifted into history[0] on the positive edge
always_ff @(posedge clk)
begin
    if(rst)
    begin
        for(int i = 0; i < NUM_TAPS; i++)
        begin
            history[i] <= '0;
        end
    end
    else
    begin
        if(sample_accept)
        begin
            history[0] <= sample_in;
            for(int i = 1; i < NUM_TAPS; i++)
            begin
                history[i] <= history[i-1];
            end
        end
    end
end

endmodule
