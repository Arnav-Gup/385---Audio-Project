`timescale 1ns / 1ps
// Verilog shell required by Vivado 2022.2 module-reference BD flow.
module voicelab_module #(parameter DEBUG_SYNTHETIC = 0) (

    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF S_AXI, ASSOCIATED_RESET S_AXI_ARESETN" *)
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 S_AXI_ACLK CLK" *)
    input wire S_AXI_ACLK,
    (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 S_AXI_ARESETN RST" *)
    input wire S_AXI_ARESETN,
    input wire [11:0] S_AXI_AWADDR,
    input wire [2:0] S_AXI_AWPROT,
    input wire S_AXI_AWVALID,
    output wire S_AXI_AWREADY,
    input wire [31:0] S_AXI_WDATA,
    input wire [3:0] S_AXI_WSTRB,
    input wire S_AXI_WVALID,
    output wire S_AXI_WREADY,
    output wire [1:0] S_AXI_BRESP,
    output wire S_AXI_BVALID,
    input wire S_AXI_BREADY,
    input wire [11:0] S_AXI_ARADDR,
    input wire [2:0] S_AXI_ARPROT,
    input wire S_AXI_ARVALID,
    output wire S_AXI_ARREADY,
    output wire [31:0] S_AXI_RDATA,
    output wire [1:0] S_AXI_RRESP,
    output wire S_AXI_RVALID,
    input wire S_AXI_RREADY,
    input wire busy,
    input wire [31:0] deadline_misses,

    output wire enable, mute,
    output wire [1:0] mode,
    output wire [7:0] volume,
    output wire coeff_we,
    output wire [3:0] coeff_addr,
    output wire signed [15:0] coeff_data
,
    input wire signed [15:0] pcm_in, pcm_out,
    input wire pcm_in_valid, pcm_out_valid,
    (* X_INTERFACE_PARAMETER = "FREQ_HZ 25000000" *)
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 hdmi_clk_n CLK" *) output wire hdmi_clk_n,
    (* X_INTERFACE_PARAMETER = "FREQ_HZ 25000000" *)
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 hdmi_clk_p CLK" *) output wire hdmi_clk_p,
    output wire [2:0] hdmi_tx_n, hdmi_tx_p
);
    voicelab_peripheral #(.DEBUG_SYNTHETIC(DEBUG_SYNTHETIC)) implementation (
        .S_AXI_ACLK(S_AXI_ACLK),
        .S_AXI_ARESETN(S_AXI_ARESETN),
        .S_AXI_AWADDR(S_AXI_AWADDR),
        .S_AXI_AWPROT(S_AXI_AWPROT),
        .S_AXI_AWVALID(S_AXI_AWVALID),
        .S_AXI_AWREADY(S_AXI_AWREADY),
        .S_AXI_WDATA(S_AXI_WDATA),
        .S_AXI_WSTRB(S_AXI_WSTRB),
        .S_AXI_WVALID(S_AXI_WVALID),
        .S_AXI_WREADY(S_AXI_WREADY),
        .S_AXI_BRESP(S_AXI_BRESP),
        .S_AXI_BVALID(S_AXI_BVALID),
        .S_AXI_BREADY(S_AXI_BREADY),
        .S_AXI_ARADDR(S_AXI_ARADDR),
        .S_AXI_ARPROT(S_AXI_ARPROT),
        .S_AXI_ARVALID(S_AXI_ARVALID),
        .S_AXI_ARREADY(S_AXI_ARREADY),
        .S_AXI_RDATA(S_AXI_RDATA),
        .S_AXI_RRESP(S_AXI_RRESP),
        .S_AXI_RVALID(S_AXI_RVALID),
        .S_AXI_RREADY(S_AXI_RREADY),
        .busy(busy),
        .deadline_misses(deadline_misses),
        .enable(enable),
        .mute(mute),
        .mode(mode),
        .volume(volume),
        .coeff_we(coeff_we),
        .coeff_addr(coeff_addr),
        .coeff_data(coeff_data),
        .pcm_in(pcm_in),
        .pcm_out(pcm_out),
        .pcm_in_valid(pcm_in_valid),
        .pcm_out_valid(pcm_out_valid),
        .hdmi_clk_n(hdmi_clk_n),
        .hdmi_clk_p(hdmi_clk_p),
        .hdmi_tx_n(hdmi_tx_n),
        .hdmi_tx_p(hdmi_tx_p)
    );
endmodule
