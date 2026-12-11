`timescale 1ns / 1ps
// Lab 7 naming/style, with independent AW/W holding registers and held responses.
// One write and one read outstanding; no address truncation into the register map.
module audio_axi #(parameter bit DDR_CLIPS = 0) (
    input logic S_AXI_ACLK, S_AXI_ARESETN,
    input logic [11:0] S_AXI_AWADDR,
    input logic [2:0] S_AXI_AWPROT,
    input logic S_AXI_AWVALID,
    output logic S_AXI_AWREADY,
    input logic [31:0] S_AXI_WDATA,
    input logic [3:0] S_AXI_WSTRB,
    input logic S_AXI_WVALID,
    output logic S_AXI_WREADY,
    output logic [1:0] S_AXI_BRESP,
    output logic S_AXI_BVALID,
    input logic S_AXI_BREADY,
    input logic [11:0] S_AXI_ARADDR,
    input logic [2:0] S_AXI_ARPROT,
    input logic S_AXI_ARVALID,
    output logic S_AXI_ARREADY,
    output logic [31:0] S_AXI_RDATA,
    output logic [1:0] S_AXI_RRESP,
    output logic S_AXI_RVALID,
    input logic S_AXI_RREADY,
    input logic busy,
    input logic [31:0] deadline_misses,
    input logic [15:0] input_level, output_level,
    output logic enable, mute, clean_enable, compress_enable, noise_inject_enable, lms_cancel_enable, reverb_enable,
    output logic [2:0] mode,
    output logic [7:0] volume,
    output logic [2:0] playback_speed,
    output logic coeff_we,
    output logic [3:0] coeff_addr,
    output logic signed [15:0] coeff_data,
    output logic [1:0] clip_slot,
    output logic clip_record_toggle, clip_play_command, clip_delete_command,
    input logic [2:0] clip_occupied,
    input logic clip_recording, clip_playing, clip_library_full,
    input logic [1:0] clip_active_slot,
    input logic [16:0] clip_sample_count,
    input logic [9:0] clip_duration_hundredths,
    input logic [29:0] clip_durations
);
    logic aw_pending, w_pending, slv_reg_wren, wr_error;
    logic [11:0] axi_awaddr;
    logic [31:0] axi_wdata, reg_data_out;
    logic [3:0] axi_wstrb;
    assign S_AXI_AWREADY = S_AXI_ARESETN && !aw_pending && !S_AXI_BVALID;
    assign S_AXI_WREADY = S_AXI_ARESETN && !w_pending && !S_AXI_BVALID;
    assign S_AXI_ARREADY = S_AXI_ARESETN && !S_AXI_RVALID;
    assign slv_reg_wren = aw_pending && w_pending && !S_AXI_BVALID;
    audio_regs #(.DDR_CLIPS(DDR_CLIPS)) regs (
        .clk(S_AXI_ACLK), .reset(!S_AXI_ARESETN),
        .wr_en(slv_reg_wren), .wr_addr(axi_awaddr), .wr_data(axi_wdata),
        .wr_strb(axi_wstrb), .wr_error(wr_error),
        .rd_addr(S_AXI_ARADDR), .rd_data(reg_data_out),
        .busy(busy), .deadline_misses(deadline_misses),
        .input_level(input_level), .output_level(output_level),
        .enable(enable), .mute(mute), .clean_enable(clean_enable), .compress_enable(compress_enable),
        .noise_inject_enable(noise_inject_enable), .lms_cancel_enable(lms_cancel_enable),
        .reverb_enable(reverb_enable),
        .mode(mode), .volume(volume), .playback_speed(playback_speed),
        .coeff_we(coeff_we), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .clip_slot(clip_slot), .clip_record_toggle(clip_record_toggle),
        .clip_play_command(clip_play_command), .clip_delete_command(clip_delete_command),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording),
        .clip_playing(clip_playing), .clip_library_full(clip_library_full),
        .clip_active_slot(clip_active_slot), .clip_sample_count(clip_sample_count),
        .clip_duration_hundredths(clip_duration_hundredths), .clip_durations(clip_durations)
    );
    always_ff @(posedge S_AXI_ACLK)
    begin
        if (!S_AXI_ARESETN)
        begin
            aw_pending <= 0; w_pending <= 0;
            axi_awaddr <= 0; axi_wdata <= 0; axi_wstrb <= 0;
            S_AXI_BVALID <= 0; S_AXI_BRESP <= 0;
            S_AXI_RVALID <= 0; S_AXI_RDATA <= 0; S_AXI_RRESP <= 0;
        end
        else
        begin
            if (S_AXI_AWREADY && S_AXI_AWVALID)
            begin axi_awaddr <= S_AXI_AWADDR; aw_pending <= 1; end
            if (S_AXI_WREADY && S_AXI_WVALID)
            begin axi_wdata <= S_AXI_WDATA; axi_wstrb <= S_AXI_WSTRB; w_pending <= 1; end
            if (slv_reg_wren)
            begin
                aw_pending <= 0; w_pending <= 0;
                S_AXI_BVALID <= 1;
                S_AXI_BRESP <= wr_error ? 2'b10 : 2'b00;
            end
            else if (S_AXI_BVALID && S_AXI_BREADY) S_AXI_BVALID <= 0;
            if (S_AXI_ARREADY && S_AXI_ARVALID)
            begin
                S_AXI_RVALID <= 1; S_AXI_RDATA <= reg_data_out;
                S_AXI_RRESP <= (S_AXI_ARADDR[1:0] == 0) ? 2'b00 : 2'b10;
            end
            else if (S_AXI_RVALID && S_AXI_RREADY) S_AXI_RVALID <= 0;
        end
    end
endmodule
