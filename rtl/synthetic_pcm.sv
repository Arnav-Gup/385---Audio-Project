`timescale 1ns / 1ps
// GRAPHICS/AXI DEBUG ONLY. Does not implement or stand in for Krishna's FIR.
module synthetic_pcm #(parameter integer SAMPLE_CYCLES = 6250) (
    input logic clk, reset, enable, mute,
    input logic [7:0] volume,
    input logic [1:0] mode,
    output logic signed [15:0] pcm_in, pcm_out,
    output logic pcm_in_valid, pcm_out_valid
);
    logic [$clog2(SAMPLE_CYCLES)-1:0] divider;
    logic [7:0] phase;
    logic signed [15:0] triangle, effected;
    logic signed [24:0] product;
    always_comb
    begin
        triangle = phase[7] ? (16'sd24576 - $signed({1'b0,phase[6:0],8'd0})) :
                              ($signed({1'b0,phase[6:0],8'd0}) - 16'sd8192);
        effected = (mode == 1) ? (triangle >>> 1) : triangle;
        product = effected * $signed({1'b0,volume});
    end
    always_ff @(posedge clk)
    begin
        if (reset)
        begin divider <= 0; phase <= 0; pcm_in <= 0; pcm_out <= 0; pcm_in_valid <= 0; pcm_out_valid <= 0; end
        else
        begin
            pcm_in_valid <= 0; pcm_out_valid <= 0;
            if (divider == SAMPLE_CYCLES-1)
            begin
                divider <= 0; phase <= phase + 8'd7;
                pcm_in <= triangle;
                pcm_out <= (!enable || mute) ? 16'sd0 : (volume == 255 ? effected : (product >>> 8));
                pcm_in_valid <= 1; pcm_out_valid <= 1;
            end
            else divider <= divider + 1'b1;
        end
    end
endmodule
