`timescale 1ns / 1ps
module reset_sync (
    input logic clk, async_reset,
    output logic reset
);
    (* ASYNC_REG = "TRUE" *) logic [1:0] reset_pipe;
    always_ff @(posedge clk or posedge async_reset)
        if (async_reset) reset_pipe <= 2'b11;
        else reset_pipe <= {reset_pipe[0], 1'b0};
    assign reset = reset_pipe[1];
endmodule
