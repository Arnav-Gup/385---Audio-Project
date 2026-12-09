`timescale 1ns / 1ps
// One aligned 64-bit AXI4 operation at a time. The BD SmartConnect crosses
// from the audio clock to the MIG clock. AW and W may handshake independently.
module ddr_clip_axi (
    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF M_AXI, ASSOCIATED_RESET aresetn, FREQ_HZ 100000000" *)
    input wire aclk,
    input wire aresetn,
    input wire request_valid, request_write,
    input wire [26:0] request_address,
    input wire [63:0] request_data,
    output wire request_ready, response_valid, response_error,
    output wire [63:0] response_data,
    (* X_INTERFACE_PARAMETER = "PROTOCOL AXI4, DATA_WIDTH 64, ADDR_WIDTH 27, ID_WIDTH 0, NUM_READ_OUTSTANDING 1, NUM_WRITE_OUTSTANDING 1" *)
    output reg [26:0] M_AXI_AWADDR,
    output wire [7:0] M_AXI_AWLEN,
    output wire [2:0] M_AXI_AWSIZE,
    output wire [1:0] M_AXI_AWBURST,
    output reg M_AXI_AWVALID,
    input wire M_AXI_AWREADY,
    output reg [63:0] M_AXI_WDATA,
    output wire [7:0] M_AXI_WSTRB,
    output wire M_AXI_WLAST,
    output reg M_AXI_WVALID,
    input wire M_AXI_WREADY,
    input wire [1:0] M_AXI_BRESP,
    input wire M_AXI_BVALID,
    output wire M_AXI_BREADY,
    output reg [26:0] M_AXI_ARADDR,
    output wire [7:0] M_AXI_ARLEN,
    output wire [2:0] M_AXI_ARSIZE,
    output wire [1:0] M_AXI_ARBURST,
    output reg M_AXI_ARVALID,
    input wire M_AXI_ARREADY,
    input wire [63:0] M_AXI_RDATA,
    input wire [1:0] M_AXI_RRESP,
    input wire M_AXI_RLAST, M_AXI_RVALID,
    output wire M_AXI_RREADY
);
    reg busy, writing;
    assign request_ready = !busy && aresetn;
    assign M_AXI_AWLEN = 0;
    assign M_AXI_ARLEN = 0;
    assign M_AXI_AWSIZE = 3;
    assign M_AXI_ARSIZE = 3;
    assign M_AXI_AWBURST = 1;
    assign M_AXI_ARBURST = 1;
    assign M_AXI_WSTRB = 8'hff;
    assign M_AXI_WLAST = 1;
    assign M_AXI_BREADY = busy && writing;
    assign M_AXI_RREADY = busy && !writing;
    assign response_valid = (M_AXI_BREADY && M_AXI_BVALID) ||
                            (M_AXI_RREADY && M_AXI_RVALID);
    assign response_error = writing ? (M_AXI_BRESP != 0) :
                                               (M_AXI_RRESP != 0 || !M_AXI_RLAST);
    assign response_data = M_AXI_RDATA;

    always @(posedge aclk) begin
        if (!aresetn) begin
            busy <= 0;
            writing <= 0;
            M_AXI_AWADDR <= 0;
            M_AXI_ARADDR <= 0;
            M_AXI_WDATA <= 0;
            M_AXI_AWVALID <= 0;
            M_AXI_ARVALID <= 0;
            M_AXI_WVALID <= 0;
        end else begin
            if (M_AXI_AWREADY) M_AXI_AWVALID <= 0;
            if (M_AXI_WREADY) M_AXI_WVALID <= 0;
            if (M_AXI_ARREADY) M_AXI_ARVALID <= 0;
            if (response_valid) busy <= 0;
            if (request_valid && request_ready) begin
                busy <= 1;
                writing <= request_write;
                if (request_write) begin
                    M_AXI_AWADDR <= request_address;
                    M_AXI_WDATA <= request_data;
                    M_AXI_AWVALID <= 1;
                    M_AXI_WVALID <= 1;
                end else begin
                    M_AXI_ARADDR <= request_address;
                    M_AXI_ARVALID <= 1;
                end
            end
        end
    end
endmodule
