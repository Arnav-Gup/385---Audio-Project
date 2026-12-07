`timescale 1ns / 1ps
//
// Centers PCM and applies bounded listening gain for the Urbana headphone jack.
// The source volume remains adjustable. At half volume the net gain is about 2x.
module urbana_headphone_level (
    input logic clk, rst,
    input logic silence,
    input logic signed [15:0] pcm_in,
    input logic pcm_valid,
    output logic signed [15:0] headphone_pcm
);
    localparam logic signed [23:0] HEADPHONE_LIMIT = 24'sd2048;
    logic signed [23:0] dc_estimate; // Slow average with seven fractional bits
    wire signed [23:0] dc_target = {pcm_in[15], pcm_in, 7'b0};
    wire signed [23:0] centered = $signed({{8{pcm_in[15]}}, pcm_in}) - (dc_estimate >>> 7);
    wire signed [23:0] boosted = centered <<< 2;

    always_ff @(posedge clk) begin
        if (rst || silence)
            dc_estimate <= '0;
        else if (pcm_valid)
            dc_estimate <= dc_estimate + ((dc_target - dc_estimate) >>> 7);
    end

    always_comb begin
        if (silence)
            headphone_pcm = '0;
        else if (boosted > HEADPHONE_LIMIT)
            headphone_pcm = 16'(HEADPHONE_LIMIT);
        else if (boosted < -HEADPHONE_LIMIT)
            headphone_pcm = 16'(-HEADPHONE_LIMIT);
        else
            headphone_pcm = boosted[15:0];
    end
endmodule
