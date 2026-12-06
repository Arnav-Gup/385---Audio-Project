//Provided HDMI_Text_controller_v1_0 for HDMI AXI4 IP 
//Fall 2024 Distribution

//Modified 3/10/24 by Zuofu
//Updated 11/18/24 by Zuofu


`timescale 1 ns / 1 ps

module hdmi_text_controller_v1_0 #
(
    // Parameters of Axi Slave Bus Interface S00_AXI
    // Modify parameters as necessary for access of full VRAM range

    parameter integer C_AXI_DATA_WIDTH	= 32,
    parameter integer C_AXI_ADDR_WIDTH	= 12
)
(
    // Users to add ports here
    output logic hdmi_clk_n,
    output logic hdmi_clk_p,
    output logic [2:0] hdmi_tx_n,
    output logic [2:0] hdmi_tx_p,

    // User ports ends
    // Do not modify the ports beyond this line


    // Ports of Axi Slave Bus Interface AXI
    input logic  axi_aclk,
    input logic  axi_aresetn,
    input logic [C_AXI_ADDR_WIDTH-1 : 0] axi_awaddr,
    input logic [2 : 0] axi_awprot,
    input logic  axi_awvalid,
    output logic  axi_awready,
    input logic [C_AXI_DATA_WIDTH-1 : 0] axi_wdata,
    input logic [(C_AXI_DATA_WIDTH/8)-1 : 0] axi_wstrb,
    input logic  axi_wvalid,
    output logic  axi_wready,
    output logic [1 : 0] axi_bresp,
    output logic  axi_bvalid,
    input logic  axi_bready,
    input logic [C_AXI_ADDR_WIDTH-1 : 0] axi_araddr,
    input logic [2 : 0] axi_arprot,
    input logic  axi_arvalid,
    output logic  axi_arready,
    output logic [C_AXI_DATA_WIDTH-1 : 0] axi_rdata,
    output logic [1 : 0] axi_rresp,
    output logic  axi_rvalid,
    input logic  axi_rready
);

//additional logic variables as necessary to support VGA, and HDMI modules.
// Raw VGA scan position; drawX/drawY describe the delayed output pixel.
logic [9:0] scanX, scanY;
logic scan_hsync, scan_vsync, scan_vde;
logic [31:0] pixel_word;
logic [31:0] pixel_colors;
logic [9:0] drawX;
logic [9:0] drawY;

logic [11:0] char_idx;
logic [9:0] video_word_addr;
logic [31:0] video_word_data;
logic [31:0] color_control;

logic [7:0] char_byte;
logic [10:0] font_addr;
logic [7:0] font_row;

logic apply_foreground;
logic [11:0] pixel_color;
logic vs_meta;
logic vs_sync;
logic vs_previous;
logic [31:0] frame_count;

// Instantiation of Axi Bus Interface AXI
hdmi_text_controller_v1_0_AXI # ( 
    .C_S_AXI_DATA_WIDTH(C_AXI_DATA_WIDTH),
    .C_S_AXI_ADDR_WIDTH(C_AXI_ADDR_WIDTH)
) hdmi_text_controller_v1_0_AXI_inst (
    .video_word_addr(video_word_addr), 
    .video_word_data(video_word_data), 
    .color_control(color_control), 
    .frame_count(frame_count), 
    .draw_x(scanX), 
    .draw_y(scanY), 
    .S_AXI_ACLK(axi_aclk),
    .S_AXI_ARESETN(axi_aresetn),
    .S_AXI_AWADDR(axi_awaddr),
    .S_AXI_AWPROT(axi_awprot),
    .S_AXI_AWVALID(axi_awvalid),
    .S_AXI_AWREADY(axi_awready),
    .S_AXI_WDATA(axi_wdata),
    .S_AXI_WSTRB(axi_wstrb),
    .S_AXI_WVALID(axi_wvalid),
    .S_AXI_WREADY(axi_wready),
    .S_AXI_BRESP(axi_bresp),
    .S_AXI_BVALID(axi_bvalid),
    .S_AXI_BREADY(axi_bready),
    .S_AXI_ARADDR(axi_araddr),
    .S_AXI_ARPROT(axi_arprot),
    .S_AXI_ARVALID(axi_arvalid),
    .S_AXI_ARREADY(axi_arready),
    .S_AXI_RDATA(axi_rdata),
    .S_AXI_RRESP(axi_rresp),
    .S_AXI_RVALID(axi_rvalid),
    .S_AXI_RREADY(axi_rready)
);


//Instiante clocking wizard, VGA sync generator modules, and VGA-HDMI IP here. For a hint, refer to the provided
//top-level from the previous lab. You should get the IP to generate a valid HDMI signal (e.g. blue screen or gradient)
//prior to working on the text drawing.
logic clk_25MHz;
logic clk_125MHz;
logic locked;
logic reset_signal;

logic hsync;
logic vsync;
logic vde;


logic [3:0] red;
logic [3:0] green;
logic [3:0] blue;

assign reset_signal = ~axi_aresetn;

// Temporary blue screen for HDMI testing
//assign red   = 4'h0;
//assign green = 4'hF;
//assign blue  = 4'h0;
assign char_idx = scanY[9:4] * 12'd80 + scanX[9:3];
always_comb
begin
    if(scan_vde == 1'b1)
        video_word_addr = char_idx[11:2];
    else
        video_word_addr = 10'd0;
end    

logic [1:0] byte_position;
assign byte_position = drawX[4:3];

always_comb
begin
    case(byte_position)
        2'd0: char_byte = pixel_word[7:0];
        2'd1: char_byte = pixel_word[15:8];
        2'd2: char_byte = pixel_word[23:16];
        2'd3: char_byte = pixel_word[31:24];
        default: char_byte = 8'h00;
     endcase
end
assign font_addr = {char_byte[6:0], drawY[3:0]};

font_rom font_rm_instance (
    .addr(font_addr), 
    .data(font_row)
);

logic [2:0] glyph_col;
logic glyph_pix;
logic inverse_character;
always_comb
begin
    glyph_col = drawX[2:0];
    glyph_pix = font_row[7 - glyph_col];
    inverse_character = char_byte[7];
    if(inverse_character)
        apply_foreground = ~glyph_pix;
    else
        apply_foreground = glyph_pix;
    if(apply_foreground)
        pixel_color = pixel_colors[27:16];
    else
        pixel_color = pixel_colors[11:0];
    if(vde)
    begin
        red = pixel_color[11:8];
        green = pixel_color[7:4];
        blue = pixel_color[3:0];
    end     
    else
    begin
        red = 4'h0;
        green = 4'h0;
        blue = 4'h0;
    end
end

// Capture a complete pixel description before the font/color logic.
// Coordinates and synchronization are delayed by the SAME pixel clock.
always_ff @(posedge clk_25MHz or posedge reset_signal)
begin
    if (reset_signal)
    begin
        pixel_word <= 32'd0;
        pixel_colors <= 32'd0;
        drawX <= 10'd0;
        drawY <= 10'd0;
        hsync <= 1'b0;
        vsync <= 1'b0;
        vde <= 1'b0;
    end
    else
    begin
        pixel_word <= video_word_data;
        pixel_colors <= color_control;
        drawX <= scanX;
        drawY <= scanY;
        hsync <= scan_hsync;
        vsync <= scan_vsync;
        vde <= scan_vde;
    end
end

//Frame counter
always_ff @(posedge axi_aclk)
begin
    if(~axi_aresetn)
    begin
        vs_meta <= 1'b0;
        vs_sync <= 1'b0;
        vs_previous <= 1'b0;
        frame_count <= 32'd0;
    end
    else
    begin
        vs_meta <= vsync;
        vs_sync <= vs_meta;
        vs_previous <= vs_sync;
        if(vs_previous && ~vs_sync) 
            frame_count <= frame_count + 1'b1; 
    end   
end

// Clocking Wizard
clk_wiz_0 clk_wiz (
    .clk_out1(clk_25MHz),
    .clk_out2(clk_125MHz),
    .reset(reset_signal),
    .locked(locked),
    .clk_in1(axi_aclk)
);

// VGA Controller
vga_controller vga (
    .pixel_clk(clk_25MHz),
    .reset(reset_signal),
    .hs(scan_hsync),
    .vs(scan_vsync),
    .active_nblank(scan_vde),
    .sync(),
    .drawX(scanX),
    .drawY(scanY)
);

// VGA to HDMI transmitter
hdmi_tx_0 vga_to_hdmi (
    .pix_clk(clk_25MHz),
    .pix_clkx5(clk_125MHz),
    .pix_clk_locked(locked),
    .rst(reset_signal),

    .red(red),
    .green(green),
    .blue(blue),

    .hsync(hsync),
    .vsync(vsync),
    .vde(vde),

    .aux0_din(4'b0),
    .aux1_din(4'b0),
    .aux2_din(4'b0),
    .ade(1'b0),

    .TMDS_CLK_P(hdmi_clk_p),
    .TMDS_CLK_N(hdmi_clk_n),
    .TMDS_DATA_P(hdmi_tx_p),
    .TMDS_DATA_N(hdmi_tx_n)
);
// User logic ends
endmodule
