// Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
// --------------------------------------------------------------------------------
// Tool Version: Vivado v.2022.2 (win64) Build 3671981 Fri Oct 14 05:00:03 MDT 2022
// Date        : Thu Nov  5 15:53:15 2026
// Host        : LAPTOP-87QVIUAS running 64-bit major release  (build 9200)
// Command     : write_verilog -force -mode funcsim
//               c:/Users/knpla/Documents/Vivado_Projects/385_lab7_2/ip_repo/hdmi_text_controller_1_0/src/blk_mem_gen_0/blk_mem_gen_0_sim_netlist.v
// Design      : blk_mem_gen_0
// Purpose     : This verilog netlist is a functional simulation representation of the design and should not be modified
//               or synthesized. This netlist cannot be used for SDF annotated simulation.
// Device      : xc7s50csga324-1
// --------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

(* CHECK_LICENSE_TYPE = "blk_mem_gen_0,blk_mem_gen_v8_4_5,{}" *) (* downgradeipidentifiedwarnings = "yes" *) (* x_core_info = "blk_mem_gen_v8_4_5,Vivado 2022.2" *) 
(* NotValidForBitStream *)
module blk_mem_gen_0
   (clka,
    ena,
    wea,
    addra,
    dina,
    douta,
    clkb,
    enb,
    web,
    addrb,
    dinb,
    doutb);
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTA CLK" *) (* x_interface_parameter = "XIL_INTERFACENAME BRAM_PORTA, MEM_SIZE 8192, MEM_WIDTH 32, MEM_ECC NONE, MASTER_TYPE OTHER, READ_LATENCY 1" *) input clka;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTA EN" *) input ena;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTA WE" *) input [3:0]wea;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTA ADDR" *) input [9:0]addra;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTA DIN" *) input [31:0]dina;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTA DOUT" *) output [31:0]douta;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTB CLK" *) (* x_interface_parameter = "XIL_INTERFACENAME BRAM_PORTB, MEM_SIZE 8192, MEM_WIDTH 32, MEM_ECC NONE, MASTER_TYPE OTHER, READ_LATENCY 1" *) input clkb;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTB EN" *) input enb;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTB WE" *) input [3:0]web;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTB ADDR" *) input [9:0]addrb;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTB DIN" *) input [31:0]dinb;
  (* x_interface_info = "xilinx.com:interface:bram:1.0 BRAM_PORTB DOUT" *) output [31:0]doutb;

  wire [9:0]addra;
  wire [9:0]addrb;
  wire clka;
  wire clkb;
  wire [31:0]dina;
  wire [31:0]dinb;
  wire [31:0]douta;
  wire [31:0]doutb;
  wire ena;
  wire enb;
  wire [3:0]wea;
  wire [3:0]web;
  wire NLW_U0_dbiterr_UNCONNECTED;
  wire NLW_U0_rsta_busy_UNCONNECTED;
  wire NLW_U0_rstb_busy_UNCONNECTED;
  wire NLW_U0_s_axi_arready_UNCONNECTED;
  wire NLW_U0_s_axi_awready_UNCONNECTED;
  wire NLW_U0_s_axi_bvalid_UNCONNECTED;
  wire NLW_U0_s_axi_dbiterr_UNCONNECTED;
  wire NLW_U0_s_axi_rlast_UNCONNECTED;
  wire NLW_U0_s_axi_rvalid_UNCONNECTED;
  wire NLW_U0_s_axi_sbiterr_UNCONNECTED;
  wire NLW_U0_s_axi_wready_UNCONNECTED;
  wire NLW_U0_sbiterr_UNCONNECTED;
  wire [9:0]NLW_U0_rdaddrecc_UNCONNECTED;
  wire [3:0]NLW_U0_s_axi_bid_UNCONNECTED;
  wire [1:0]NLW_U0_s_axi_bresp_UNCONNECTED;
  wire [9:0]NLW_U0_s_axi_rdaddrecc_UNCONNECTED;
  wire [31:0]NLW_U0_s_axi_rdata_UNCONNECTED;
  wire [3:0]NLW_U0_s_axi_rid_UNCONNECTED;
  wire [1:0]NLW_U0_s_axi_rresp_UNCONNECTED;

  (* C_ADDRA_WIDTH = "10" *) 
  (* C_ADDRB_WIDTH = "10" *) 
  (* C_ALGORITHM = "1" *) 
  (* C_AXI_ID_WIDTH = "4" *) 
  (* C_AXI_SLAVE_TYPE = "0" *) 
  (* C_AXI_TYPE = "1" *) 
  (* C_BYTE_SIZE = "8" *) 
  (* C_COMMON_CLK = "0" *) 
  (* C_COUNT_18K_BRAM = "0" *) 
  (* C_COUNT_36K_BRAM = "1" *) 
  (* C_CTRL_ECC_ALGO = "NONE" *) 
  (* C_DEFAULT_DATA = "0" *) 
  (* C_DISABLE_WARN_BHV_COLL = "0" *) 
  (* C_DISABLE_WARN_BHV_RANGE = "0" *) 
  (* C_ELABORATION_DIR = "./" *) 
  (* C_ENABLE_32BIT_ADDRESS = "0" *) 
  (* C_EN_DEEPSLEEP_PIN = "0" *) 
  (* C_EN_ECC_PIPE = "0" *) 
  (* C_EN_RDADDRA_CHG = "0" *) 
  (* C_EN_RDADDRB_CHG = "0" *) 
  (* C_EN_SAFETY_CKT = "0" *) 
  (* C_EN_SHUTDOWN_PIN = "0" *) 
  (* C_EN_SLEEP_PIN = "0" *) 
  (* C_EST_POWER_SUMMARY = "Estimated Power for IP     :     5.9299 mW" *) 
  (* C_FAMILY = "spartan7" *) 
  (* C_HAS_AXI_ID = "0" *) 
  (* C_HAS_ENA = "1" *) 
  (* C_HAS_ENB = "1" *) 
  (* C_HAS_INJECTERR = "0" *) 
  (* C_HAS_MEM_OUTPUT_REGS_A = "0" *) 
  (* C_HAS_MEM_OUTPUT_REGS_B = "0" *) 
  (* C_HAS_MUX_OUTPUT_REGS_A = "0" *) 
  (* C_HAS_MUX_OUTPUT_REGS_B = "0" *) 
  (* C_HAS_REGCEA = "0" *) 
  (* C_HAS_REGCEB = "0" *) 
  (* C_HAS_RSTA = "0" *) 
  (* C_HAS_RSTB = "0" *) 
  (* C_HAS_SOFTECC_INPUT_REGS_A = "0" *) 
  (* C_HAS_SOFTECC_OUTPUT_REGS_B = "0" *) 
  (* C_INITA_VAL = "0" *) 
  (* C_INITB_VAL = "0" *) 
  (* C_INIT_FILE = "blk_mem_gen_0.mem" *) 
  (* C_INIT_FILE_NAME = "no_coe_file_loaded" *) 
  (* C_INTERFACE_TYPE = "0" *) 
  (* C_LOAD_INIT_FILE = "0" *) 
  (* C_MEM_TYPE = "2" *) 
  (* C_MUX_PIPELINE_STAGES = "0" *) 
  (* C_PRIM_TYPE = "1" *) 
  (* C_READ_DEPTH_A = "600" *) 
  (* C_READ_DEPTH_B = "600" *) 
  (* C_READ_LATENCY_A = "1" *) 
  (* C_READ_LATENCY_B = "1" *) 
  (* C_READ_WIDTH_A = "32" *) 
  (* C_READ_WIDTH_B = "32" *) 
  (* C_RSTRAM_A = "0" *) 
  (* C_RSTRAM_B = "0" *) 
  (* C_RST_PRIORITY_A = "CE" *) 
  (* C_RST_PRIORITY_B = "CE" *) 
  (* C_SIM_COLLISION_CHECK = "ALL" *) 
  (* C_USE_BRAM_BLOCK = "0" *) 
  (* C_USE_BYTE_WEA = "1" *) 
  (* C_USE_BYTE_WEB = "1" *) 
  (* C_USE_DEFAULT_DATA = "0" *) 
  (* C_USE_ECC = "0" *) 
  (* C_USE_SOFTECC = "0" *) 
  (* C_USE_URAM = "0" *) 
  (* C_WEA_WIDTH = "4" *) 
  (* C_WEB_WIDTH = "4" *) 
  (* C_WRITE_DEPTH_A = "600" *) 
  (* C_WRITE_DEPTH_B = "600" *) 
  (* C_WRITE_MODE_A = "WRITE_FIRST" *) 
  (* C_WRITE_MODE_B = "WRITE_FIRST" *) 
  (* C_WRITE_WIDTH_A = "32" *) 
  (* C_WRITE_WIDTH_B = "32" *) 
  (* C_XDEVICEFAMILY = "spartan7" *) 
  (* downgradeipidentifiedwarnings = "yes" *) 
  (* is_du_within_envelope = "true" *) 
  blk_mem_gen_0_blk_mem_gen_v8_4_5 U0
       (.addra(addra),
        .addrb(addrb),
        .clka(clka),
        .clkb(clkb),
        .dbiterr(NLW_U0_dbiterr_UNCONNECTED),
        .deepsleep(1'b0),
        .dina(dina),
        .dinb(dinb),
        .douta(douta),
        .doutb(doutb),
        .eccpipece(1'b0),
        .ena(ena),
        .enb(enb),
        .injectdbiterr(1'b0),
        .injectsbiterr(1'b0),
        .rdaddrecc(NLW_U0_rdaddrecc_UNCONNECTED[9:0]),
        .regcea(1'b0),
        .regceb(1'b0),
        .rsta(1'b0),
        .rsta_busy(NLW_U0_rsta_busy_UNCONNECTED),
        .rstb(1'b0),
        .rstb_busy(NLW_U0_rstb_busy_UNCONNECTED),
        .s_aclk(1'b0),
        .s_aresetn(1'b0),
        .s_axi_araddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .s_axi_arburst({1'b0,1'b0}),
        .s_axi_arid({1'b0,1'b0,1'b0,1'b0}),
        .s_axi_arlen({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .s_axi_arready(NLW_U0_s_axi_arready_UNCONNECTED),
        .s_axi_arsize({1'b0,1'b0,1'b0}),
        .s_axi_arvalid(1'b0),
        .s_axi_awaddr({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .s_axi_awburst({1'b0,1'b0}),
        .s_axi_awid({1'b0,1'b0,1'b0,1'b0}),
        .s_axi_awlen({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .s_axi_awready(NLW_U0_s_axi_awready_UNCONNECTED),
        .s_axi_awsize({1'b0,1'b0,1'b0}),
        .s_axi_awvalid(1'b0),
        .s_axi_bid(NLW_U0_s_axi_bid_UNCONNECTED[3:0]),
        .s_axi_bready(1'b0),
        .s_axi_bresp(NLW_U0_s_axi_bresp_UNCONNECTED[1:0]),
        .s_axi_bvalid(NLW_U0_s_axi_bvalid_UNCONNECTED),
        .s_axi_dbiterr(NLW_U0_s_axi_dbiterr_UNCONNECTED),
        .s_axi_injectdbiterr(1'b0),
        .s_axi_injectsbiterr(1'b0),
        .s_axi_rdaddrecc(NLW_U0_s_axi_rdaddrecc_UNCONNECTED[9:0]),
        .s_axi_rdata(NLW_U0_s_axi_rdata_UNCONNECTED[31:0]),
        .s_axi_rid(NLW_U0_s_axi_rid_UNCONNECTED[3:0]),
        .s_axi_rlast(NLW_U0_s_axi_rlast_UNCONNECTED),
        .s_axi_rready(1'b0),
        .s_axi_rresp(NLW_U0_s_axi_rresp_UNCONNECTED[1:0]),
        .s_axi_rvalid(NLW_U0_s_axi_rvalid_UNCONNECTED),
        .s_axi_sbiterr(NLW_U0_s_axi_sbiterr_UNCONNECTED),
        .s_axi_wdata({1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0}),
        .s_axi_wlast(1'b0),
        .s_axi_wready(NLW_U0_s_axi_wready_UNCONNECTED),
        .s_axi_wstrb({1'b0,1'b0,1'b0,1'b0}),
        .s_axi_wvalid(1'b0),
        .sbiterr(NLW_U0_sbiterr_UNCONNECTED),
        .shutdown(1'b0),
        .sleep(1'b0),
        .wea(wea),
        .web(web));
endmodule
`pragma protect begin_protected
`pragma protect version = 1
`pragma protect encrypt_agent = "XILINX"
`pragma protect encrypt_agent_info = "Xilinx Encryption Tool 2022.2"
`pragma protect key_keyowner="Synopsys", key_keyname="SNPS-VCS-RSA-2", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=128)
`pragma protect key_block
VHPlDkoDlWlBfBMvPBmGYmaek3s9hXXhjF28kllYPnaNm3TSnzzpXHWHc8Ye9/2L2yiQfJ1hTWou
Ia/zeQ8h9/dtr6QB5YkyW4wlb/LbMgXb+DGIXPSllNl0IMsRQIcQDbcQm1bO/nlhb+2pjxiuaQrl
DbvxoDwPs7z3LunRxsg=

`pragma protect key_keyowner="Aldec", key_keyname="ALDEC15_001", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=256)
`pragma protect key_block
lmIhoX8hXuc7tNV1sXY1K2/gXL7Y7Hq73qQF7+x03UWWTRd3uhGmVQtOMVbhIW+66UkWUHiD26zL
fzqGor8bgSNGpSFyS11k4TwLQT4OfAMGO8C9Qmmh4+VENBnpS9TW+wHzCv8oUwht7xYtYRZvOvYK
F3fMppz2sBkUd1lciw98ZE/UmNkhqBuMfIYF43j45DEJ55PBhOZNg91Ls4v3qBHyBAaYPFFoMry3
d5Fw1PZyFQSEOSSpwgyds2aN0g6oIwl7zm0LJrM9VDAOxBUE50hk+oHr4jj8J8UhHQJnlEHm1Idm
rvxKygNKRvfSpa90NYxZJFYgqnrMYg+19+9aZA==

`pragma protect key_keyowner="Mentor Graphics Corporation", key_keyname="MGC-VELOCE-RSA", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=128)
`pragma protect key_block
VkyCjO2onoeZWEoYQ/4ue7X5mkHyTYVW9xjdoTsGS4GdP/Q64VaCZL/jr6R8DVDXPMnH7tRMrDpo
jpYBnyzSgOkfgqM+96ioC2fDyAaG4gYgGLmrBR6qK3/mxXwAZZX+GJ9R/eWXkc9h8xN+gsSSX6/M
jIQCgeT6q7PB4dWT6KY=

`pragma protect key_keyowner="Mentor Graphics Corporation", key_keyname="MGC-VERIF-SIM-RSA-2", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=256)
`pragma protect key_block
Iub91V+TnhVlZCSLu6iKmFjix71y6/l83OPTs8uewWvkE7WcqYxEKi9fonXEkzAtWzuKwEUqnOlN
VBsNJqPUdKcd22q523mrdt89mpdosWD+hvZdO7ELhJniY5u9h49FFkubpN2JiUTcIcKEYxVNlds4
wyvaYUqbPVH5v2ooJwDdimS4GVn9HerCOgPwfshvQDNlMTxLcYju4v8BHMc5Rub9Q/ihvpQU74v2
ouZ9XIwA+C6pBLwvaqS8jE7HXOokgqJilaX/W/t+KEgiFry/txRTMU9WMD7tCN7lcfjCydmS3Lq+
3u6Hsr0S8BwNjcaDpZDnBTygUJd4JSqREnk33w==

`pragma protect key_keyowner="Real Intent", key_keyname="RI-RSA-KEY-1", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=256)
`pragma protect key_block
U46EWFmKmpZGaWfyL+dokyQtJtaOYsa7HCW/+fdtw9/yHKTWFpmqKBZngBj5rPkNhtTDDCJkqsYj
tUXg1j4tgIBaCQn9B0q/aG+B3gPLrudp9hLL25mVbsfiTzdekiV2hJMmhuMoavKKPJHC6zyW7kZi
80er82OQy8h+Df/fe6TRjH9xEt3/b80tRKUMbxkLfnnkAyyf1KfOhB6/uyI4mwXuQR+DsAbzybKR
YtXpOiW72tGrXTFlzcwbHamWZefqsilVpBw6V5dh33vYKGx50xwWpj76maAkpQrOpB7zufeldJe4
W1UOEN84AZdRTLkVSxamWo/wp8nP9fiGS/ItRw==

`pragma protect key_keyowner="Xilinx", key_keyname="xilinxt_2021_07", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=256)
`pragma protect key_block
qczgIJYpE/SzErzK7eWJBGcDFEzDLm8cKbwJbPXuM6YnJxx44W+E60R3war7K2QGFAkOoCDUtDC7
SghJGF32btaDLzeKm0tQ669sBtQmMIaBrlt7I9QBkNM8zN9GL92qxNC9o3UVWMOYy5BmH8nUPgcE
O6lRubeltlrTuDe7UJQ2nEPHcXjpUJJ8dxktyW+LovBy1OxW8g4GRAsmEJsoOEg0HuDdWcc4IshJ
PvwPJ7LblELAKsdkSt65y9VaklaEm7MlH4ImlgIa74TgRmutLUbWxM1QYhGE5rAzFhGU5i3RJOdx
L3N7GGGvLMW2z9NSHbIFX+/eNII9fNJ9nZbgLA==

`pragma protect key_keyowner="Metrics Technologies Inc.", key_keyname="DSim", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=256)
`pragma protect key_block
Ti1NUgDv8YPk90APMwfu/mRr38QYwAxZfv0T6zQ89YS55t2EquEGVqrEafYX6rTydLOw8le1Oucv
f2oERpSSSTih/ScZneSZmuPE/Zh2BU1Ajv0j+/+0uEWXU+5lLPbDJjnapTmJXih1MYPf0SHpZZmE
BKj2IEBI9MPZlh6bxpa5BWJnyPdAvHf+UNaMXU9+pmbtrzUVebql4mFJu45Z3+ehmFY4FBW3zXMF
44C4TlHACLwL3vHVMCVfeKhgdVDbpE+/IFhTStz7mZ9h9RKGanQcs6YDVM1R+2RKA1QT1fX4FiQc
1V+FGmrm1ujxmFGXwpfNKByVlfCY0oWhRJCYYQ==

`pragma protect key_keyowner="Atrenta", key_keyname="ATR-SG-RSA-1", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=384)
`pragma protect key_block
HuEXFK0NXt09xU2yxxjng1OLsT+ZEM4EhqBgpr9D2ljw2vDaMBrqEsRQTc2B9soDq3ewDduHJXBd
OGYxkPnoN6LhjULtB2nTgjcH6NxA4puZ1ZNcndDndVBo8rTW5W1OqHq6InAG0CqPpTIkuqz3ECPl
EysI++MCDfH6tIzlekxJFIJ1McJsTq5rFuLzMMcrmkBxgcayDpOcCFuzZzCczxmt/cCCIKmDybwT
OQXmOcLJoYLP4sFu6R9c6xO8i6p++crv2N3eIxZHKbek9xBBZqQM9EYuEtsbkqAs9XZpa16i5njR
BDFxTKcP6r7JgFALJE89AZhBbate5JXWp0v4ECZD18aEL17CipwcWPutNMdG1apzSPP5y59n7rMG
yxBPz1gKHc3Emkl4WcO0hjICxqmO6dMXoY8JvBSf6ry2l0sH9Ihr3Bq5WWmlhPHnoaNr5jl//vNe
KfToWtn97eoVSt1LnmXXnSpdigbHr0UIg8AdkpdkuNRaWdVicDdgSo49

`pragma protect key_keyowner="Cadence Design Systems.", key_keyname="CDS_RSA_KEY_VER_1", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=256)
`pragma protect key_block
mokwst2bn6UxD6V9UdIgCIG1QQ/d0FiJqYGOTI2eHPV6YElaLjnJ8DnQmZnGS95o3x93FDOoa58C
RwYsX1fVoVtXkj1LuZq0k7q9vEe4T8xMjpkeYtIHY9k0Xhy1Lq/xRlfzGAf9fvf9e+f4r7aR/Sb/
uCZxxugG5niTwLENY1n3NthYL0jvo8Fmdw4Qg0nTCGWlVCws+09K0g9/lx6I9EcuHHemcHO3fOZG
lMc4NaPNozKwnyDMoWUkwiVxyFEPFaQLNYqzjvR+CqrWfhFLo96JWhL+eaDoNuZoBVYQtNH5ZwBL
BoO27Pw10lgcReGlZBz3BLO7T4ddynCx0+eSnw==

`pragma protect key_keyowner="Synplicity", key_keyname="SYNP15_1", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=256)
`pragma protect key_block
PiP7AjOQqqouyQMoBQqgWIDhUSViq94rIvGiIJ/UKMDspM/yXw1caE8AhWHTjYckC4yLpPAz5P6s
1Z6flzDPrzVwg4e59X2cc4IMCHhedna0rDO804njcc6amRDTeLsMLTkWfvomB4xwszm2AgT+PRnB
WHd09ZUDVFjiBXT+Oa9AicgGJHrX3w823yBPuAa704kje/SzgtiDpcTU1eLmLhLW7LpEd9KIHd9s
ER7Uk9Orws0Kq9PMTqMX4hMn5K5mFakOeOURiEbUjdv5RiIJ2g/PlQXSItM8fHsBTQa6fOaJwQTI
vHwK3a8ZBHpfT1YH+n7wNiNUZwD4SFXm1QVx4g==

`pragma protect key_keyowner="Mentor Graphics Corporation", key_keyname="MGC-PREC-RSA", key_method="rsa"
`pragma protect encoding = (enctype="BASE64", line_length=76, bytes=256)
`pragma protect key_block
Ul5ZfTHJwMctaNhYRortUZizYMPYRef7uYqPSuMkxsArnxI/cjGh+KRMwzV86hyp/6TXSJIjm5ec
2wX2UONdPN+DOJ84jYC4JbgJQrPnTj7ioD8uLX/WlyPcQzyF5keqFgj5eR5s13FskVWCuAWf5m9w
mhFEKFjVXDAr7gVgAJh/hL8P6Psrnf+LGfiM8JhnDepsHEYykGlpD3fzru2BGgqHWqPqFMcnyVGl
vysaIXiJz/eYKvO8RGcgd3DJAM/wPm9A0m/DWcmSnczOgTjoqkHcBg2H5uJMLvufzmjImi6LYEqq
v04ESDEN31cSUzqUYcayvMFOnI/WNsWbFIa5+Q==

`pragma protect data_method = "AES128-CBC"
`pragma protect encoding = (enctype = "BASE64", line_length = 76, bytes = 29024)
`pragma protect data_block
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
K8687ySimagtaqo=
`pragma protect end_protected
`ifndef GLBL
`define GLBL
`timescale  1 ps / 1 ps

module glbl ();

    parameter ROC_WIDTH = 100000;
    parameter TOC_WIDTH = 0;
    parameter GRES_WIDTH = 10000;
    parameter GRES_START = 10000;

//--------   STARTUP Globals --------------
    wire GSR;
    wire GTS;
    wire GWE;
    wire PRLD;
    wire GRESTORE;
    tri1 p_up_tmp;
    tri (weak1, strong0) PLL_LOCKG = p_up_tmp;

    wire PROGB_GLBL;
    wire CCLKO_GLBL;
    wire FCSBO_GLBL;
    wire [3:0] DO_GLBL;
    wire [3:0] DI_GLBL;
   
    reg GSR_int;
    reg GTS_int;
    reg PRLD_int;
    reg GRESTORE_int;

//--------   JTAG Globals --------------
    wire JTAG_TDO_GLBL;
    wire JTAG_TCK_GLBL;
    wire JTAG_TDI_GLBL;
    wire JTAG_TMS_GLBL;
    wire JTAG_TRST_GLBL;

    reg JTAG_CAPTURE_GLBL;
    reg JTAG_RESET_GLBL;
    reg JTAG_SHIFT_GLBL;
    reg JTAG_UPDATE_GLBL;
    reg JTAG_RUNTEST_GLBL;

    reg JTAG_SEL1_GLBL = 0;
    reg JTAG_SEL2_GLBL = 0 ;
    reg JTAG_SEL3_GLBL = 0;
    reg JTAG_SEL4_GLBL = 0;

    reg JTAG_USER_TDO1_GLBL = 1'bz;
    reg JTAG_USER_TDO2_GLBL = 1'bz;
    reg JTAG_USER_TDO3_GLBL = 1'bz;
    reg JTAG_USER_TDO4_GLBL = 1'bz;

    assign (strong1, weak0) GSR = GSR_int;
    assign (strong1, weak0) GTS = GTS_int;
    assign (weak1, weak0) PRLD = PRLD_int;
    assign (strong1, weak0) GRESTORE = GRESTORE_int;

    initial begin
	GSR_int = 1'b1;
	PRLD_int = 1'b1;
	#(ROC_WIDTH)
	GSR_int = 1'b0;
	PRLD_int = 1'b0;
    end

    initial begin
	GTS_int = 1'b1;
	#(TOC_WIDTH)
	GTS_int = 1'b0;
    end

    initial begin 
	GRESTORE_int = 1'b0;
	#(GRES_START);
	GRESTORE_int = 1'b1;
	#(GRES_WIDTH);
	GRESTORE_int = 1'b0;
    end

endmodule
`endif
