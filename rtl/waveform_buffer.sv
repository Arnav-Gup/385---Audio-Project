`timescale 1ns / 1ps
// Two banks, one outstanding complete snapshot. Audio drops DISPLAY samples
// while awaiting frame-boundary acknowledgement, never stalls the audio path.
// Both resets MUST assert together; each deasserts in its own clock domain.
module waveform_buffer (
    input logic audio_clk, audio_reset,
    input logic signed [15:0] sample_in,
    input logic sample_valid,
    input logic pixel_clk, pixel_reset, frame_start,
    input logic [7:0] rd_addr,
    output logic signed [15:0] rd_data,
    output logic snapshot_valid
);
    (* ram_style = "block" *) logic [15:0] memory [0:511];
    logic [7:0] wr_addr;
    logic wr_bank, bank_hold, request, acknowledge, waiting;
    (* ASYNC_REG = "TRUE" *) logic ack_meta, ack_sync;
    (* ASYNC_REG = "TRUE" *) logic req_meta, req_sync;
    logic display_bank;
    logic wr_en_q, publish_pending;
    logic [8:0] wr_address_q;
    logic [15:0] wr_data_q;
    // Pipeline RAM controls with synchronous flops: no asynchronous reset on
    // BRAM enable/address. Accept the first valid after reset without a hole.
    always_ff @(posedge audio_clk)
    begin
        wr_en_q <= !audio_reset && !waiting && !publish_pending && sample_valid;
        wr_address_q <= {wr_bank, wr_addr};
        wr_data_q <= sample_in;
    end
    // Separate clocked write/read processes infer simple dual-port BRAM.
    always_ff @(posedge audio_clk)
        if (wr_en_q)
            memory[wr_address_q] <= wr_data_q;
    always_ff @(posedge pixel_clk)
        rd_data <= memory[{display_bank, rd_addr}];
    always_ff @(posedge audio_clk)
    begin
        if (audio_reset)
        begin
            wr_addr <= 0; wr_bank <= 0; bank_hold <= 0;
            request <= 0; waiting <= 0; publish_pending <= 0; ack_meta <= 0; ack_sync <= 0;
        end
        else
        begin
            ack_meta <= acknowledge; ack_sync <= ack_meta;
            if (publish_pending)
            begin
                // Last pipelined RAM write commits on this edge, before the
                // request can cross to the renderer, even with a faster pixel clock.
                bank_hold <= wr_bank; request <= !request;
                publish_pending <= 0; waiting <= 1;
            end
            else if (waiting)
            begin
                if (ack_sync == request)
                begin waiting <= 0; wr_bank <= !wr_bank; end
            end
            else if (sample_valid)
            begin
                wr_addr <= wr_addr + 1'b1;
                if (wr_addr == 8'hff)
                    publish_pending <= 1;
            end
        end
    end
    always_ff @(posedge pixel_clk)
    begin
        if (pixel_reset)
        begin
            req_meta <= 0; req_sync <= 0; acknowledge <= 0;
            display_bank <= 1; snapshot_valid <= 0;
        end
        else
        begin
            req_meta <= request; req_sync <= req_meta;
            if (frame_start && req_sync != acknowledge)
            begin
                display_bank <= bank_hold; // held stable since request was sent
                snapshot_valid <= 1;
                acknowledge <= req_sync;
            end
        end
    end
endmodule
