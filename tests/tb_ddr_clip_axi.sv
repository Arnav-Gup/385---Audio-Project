`timescale 1ns / 1ps
module tb_ddr_clip_axi;
    logic aclk = 0, aresetn = 0;
    always #5 aclk = ~aclk;
    logic request_valid = 0, request_write = 0;
    logic [26:0] request_address = 0;
    logic [63:0] request_data = 0;
    wire request_ready, response_valid, response_error;
    wire [63:0] response_data;
    wire [26:0] M_AXI_AWADDR, M_AXI_ARADDR;
    wire [7:0] M_AXI_AWLEN, M_AXI_ARLEN, M_AXI_WSTRB;
    wire [2:0] M_AXI_AWSIZE, M_AXI_ARSIZE;
    wire [1:0] M_AXI_AWBURST, M_AXI_ARBURST;
    wire M_AXI_AWVALID, M_AXI_WVALID, M_AXI_WLAST, M_AXI_BREADY;
    wire M_AXI_ARVALID, M_AXI_RREADY;
    wire [63:0] M_AXI_WDATA;
    logic M_AXI_AWREADY = 0, M_AXI_WREADY = 0, M_AXI_BVALID = 0;
    logic M_AXI_ARREADY = 0, M_AXI_RVALID = 0, M_AXI_RLAST = 0;
    logic [1:0] M_AXI_BRESP = 0, M_AXI_RRESP = 0;
    logic [63:0] M_AXI_RDATA = 0;
    ddr_clip_axi dut (.*);

    initial begin
        repeat(3) @(negedge aclk);
        aresetn = 1;
        request_valid = 1;
        request_write = 1;
        request_address = 27'h2000018;
        request_data = 64'hfedcba9876543210;
        @(negedge aclk);
        request_valid = 0;
        M_AXI_WREADY = 1;
        if (!M_AXI_AWVALID || !M_AXI_WVALID || M_AXI_WDATA != request_data ||
            !M_AXI_WLAST || M_AXI_WSTRB != '1 || request_ready)
            $fatal(1,"Incorrect write request");
        repeat(5) @(negedge aclk);
        if (!M_AXI_AWVALID || M_AXI_WVALID || M_AXI_AWADDR != request_address ||
            M_AXI_AWLEN != 0 || M_AXI_AWSIZE != 3)
            $fatal(1,"AW changed while stalled");
        M_AXI_AWREADY = 1;
        @(negedge aclk);
        M_AXI_BVALID = 1;
        M_AXI_BRESP = 2;
        #1;
        if (!M_AXI_BREADY || !response_valid || !response_error)
            $fatal(1,"Write error not returned");
        @(negedge aclk);
        M_AXI_BVALID = 0;
        request_valid = 1;
        request_write = 0;
        @(negedge aclk);
        request_valid = 0;
        if (!M_AXI_ARVALID || M_AXI_ARADDR != request_address ||
            M_AXI_ARLEN != 0 || M_AXI_ARSIZE != 3)
            $fatal(1,"Incorrect read request");
        M_AXI_ARREADY = 1;
        @(negedge aclk);
        M_AXI_RDATA = request_data;
        M_AXI_RLAST = 1;
        M_AXI_RVALID = 1;
        #1;
        if (!M_AXI_RREADY || !response_valid || response_error || response_data != request_data)
            $fatal(1,"Read reply did not round trip");
        $display("PASS tb_ddr_clip_axi separate write handshakes and read/error response");
        $finish;
    end
    initial begin #5000; $fatal(1,"AXI test timeout"); end
endmodule
