`timescale 1ns/1ps
module pdm_decimator_cic #(
    parameter int DECIMATION = 125,
    parameter int SCALE_SHIFT = 6
) (
    input logic clk, rst, pdm_bit, pdm_valid,
    output logic signed [15:0] sample,
    output logic sample_valid
);
    // Three cascaded integrators at PDM rate and three comb stages at PCM rate.
    // 24-bit wraparound arithmetic preserves the decimator gain at both supported ratios.
    logic signed [23:0] integrator_1, integrator_2, integrator_3;
    logic signed [23:0] delay_1, delay_2, delay_3;
    localparam int COUNT_W = (DECIMATION > 1) ? $clog2(DECIMATION) : 1;
    logic [COUNT_W-1:0] count;
    wire signed [23:0] comb_1 = integrator_3 - delay_1;
    wire signed [23:0] comb_2 = comb_1 - delay_2;
    wire signed [23:0] comb_3 = comb_2 - delay_3;

    always_ff @(posedge clk) begin
        if (rst) begin
            integrator_1 <= '0;
            integrator_2 <= '0;
            integrator_3 <= '0;
            delay_1 <= '0;
            delay_2 <= '0;
            delay_3 <= '0;
            count <= '0;
            sample <= '0;
            sample_valid <= 0;
        end else begin
            sample_valid <= 0;
            if (pdm_valid) begin
                integrator_1 <= integrator_1 + (pdm_bit ? 24'sd1 : -24'sd1);
                integrator_2 <= integrator_2 + integrator_1;
                integrator_3 <= integrator_3 + integrator_2;
                if (count == COUNT_W'(DECIMATION - 1)) begin
                    count <= '0;
                    delay_1 <= integrator_3;
                    delay_2 <= comb_1;
                    delay_3 <= comb_2;
                    if (SCALE_SHIFT >= 0) sample <= 16'(comb_3 >>> SCALE_SHIFT);
                    else sample <= 16'(comb_3 <<< -SCALE_SHIFT);
                    sample_valid <= 1;
                end else begin
                    count <= count + 1'b1;
                end
            end
        end
    end
endmodule
