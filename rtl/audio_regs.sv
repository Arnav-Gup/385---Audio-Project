`timescale 1ns / 1ps
// VoiceLab - Arnav's control plane. All ports are in the AXI/audio clock domain.
// Coefficients may ONLY be loaded with enable=0 and busy=0. No commit bank.
module audio_regs (
    input logic clk, reset,
    input logic wr_en,
    input logic [11:0] wr_addr,
    input logic [31:0] wr_data,
    input logic [3:0] wr_strb,
    output logic wr_error,
    input logic [11:0] rd_addr,
    output logic [31:0] rd_data,
    input logic busy,
    input logic [31:0] deadline_misses,
    input logic [15:0] input_level, output_level,
    output logic enable, mute,
    output logic [1:0] mode,
    output logic [7:0] volume,
    output logic coeff_we,
    output logic [3:0] coeff_addr,
    output logic signed [15:0] coeff_data
);
    logic [15:0] coefficients [0:15];
    logic coeff_selected;
    logic [15:0] merged_coeff;
    assign coeff_selected = (wr_addr >= 12'h040 && wr_addr <= 12'h07c);
    always_comb
    begin
        merged_coeff = coefficients[wr_addr[5:2]];
        if (wr_strb[0]) merged_coeff[7:0] = wr_data[7:0];
        if (wr_strb[1]) merged_coeff[15:8] = wr_data[15:8];
        // Reserved/RO and unaligned writes return SLVERR. Zero strobes are no-op.
        wr_error = 1'b0;
        if (|wr_strb)
        begin
            if (wr_addr[1:0] != 0) wr_error = 1'b1;
            else if (coeff_selected) wr_error = enable || busy;
            else if (wr_addr == 12'h004) wr_error = wr_strb[0] && (wr_data[1:0] > 1);
            else if (wr_addr != 12'h000 && wr_addr != 12'h008) wr_error = 1'b1;
        end
    end
    always_ff @(posedge clk)
    begin
        if (reset)
        begin
            enable <= 1'b0;
            mute <= 1'b0;
            mode <= 2'd0;
            volume <= 8'd64;
            coeff_we <= 1'b0;
            coeff_addr <= 0;
            coeff_data <= 0;
            for (integer i = 0; i < 16; i = i + 1)
                coefficients[i] <= 16'h0800;
        end
        else
        begin
            coeff_we <= 1'b0;
            if (wr_en && !wr_error)
            begin
                case (wr_addr)
                    12'h000: if (wr_strb[0]) begin enable <= wr_data[0]; mute <= wr_data[1]; end
                    12'h004: if (wr_strb[0]) mode <= wr_data[1:0];
                    12'h008: if (wr_strb[0]) volume <= wr_data[7:0];
                    default: if (coeff_selected && (|wr_strb[1:0]))
                    begin
                        coefficients[wr_addr[5:2]] <= merged_coeff;
                        coeff_we <= 1'b1;
                        coeff_addr <= wr_addr[5:2];
                        coeff_data <= $signed(merged_coeff);
                    end
                endcase
            end
        end
    end
    always_comb
    begin
        rd_data = 32'd0;
        if (rd_addr[1:0] == 0)
        begin
            case (rd_addr)
                12'h000: rd_data = {30'd0, mute, enable};
                12'h004: rd_data = {30'd0, mode};
                12'h008: rd_data = {24'd0, volume};
                12'h018: rd_data = {30'd0, (|deadline_misses), busy};
                12'h01c: rd_data = {16'd0, input_level};
                12'h020: rd_data = {16'd0, output_level};
                12'h024: rd_data = deadline_misses;
                default: if (rd_addr >= 12'h040 && rd_addr <= 12'h07c)
                    rd_data = {16'd0, coefficients[rd_addr[5:2]]};
            endcase
        end
    end
endmodule
