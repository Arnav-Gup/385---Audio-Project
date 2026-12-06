`timescale 1ns / 1ps
// Stable bundled-data mailbox. Intermediate values may be skipped.
// Reset both domains together. Never use this for sample or coefficient events.
module cdc_snapshot #(parameter integer WIDTH = 44) (
    input logic src_clk, src_reset,
    input logic [WIDTH-1:0] src_data,
    input logic dst_clk, dst_reset,
    output logic [WIDTH-1:0] dst_data
);
    logic [WIDTH-1:0] data_hold;
    logic request, acknowledge;
    (* ASYNC_REG = "TRUE" *) logic ack_meta, ack_sync;
    (* ASYNC_REG = "TRUE" *) logic req_meta, req_sync;
    always_ff @(posedge src_clk)
    begin
        if (src_reset)
        begin request <= 0; ack_meta <= 0; ack_sync <= 0; data_hold <= 0; end
        else
        begin
            ack_meta <= acknowledge; ack_sync <= ack_meta;
            if (ack_sync == request)
            begin data_hold <= src_data; request <= !request; end
        end
    end
    always_ff @(posedge dst_clk)
    begin
        if (dst_reset)
        begin req_meta <= 0; req_sync <= 0; acknowledge <= 0; dst_data <= 0; end
        else
        begin
            req_meta <= request; req_sync <= req_meta;
            if (req_sync != acknowledge)
            begin dst_data <= data_hold; acknowledge <= req_sync; end
        end
    end
endmodule
