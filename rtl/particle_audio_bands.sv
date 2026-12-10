`timescale 1ns / 1ps

// Visual-only band meter on the processed PCM stream. Two one-pole filters
// separate bass, midrange and treble. A 256-sample sum of magnitudes picks
// the strongest band. The audio path does not wait for the meter.
module particle_audio_bands #(
    parameter bit RATE_40K = 0,
    parameter int WINDOW_SAMPLES = 256
)(
    input logic clk, reset,
    input logic signed [15:0] sample_in,
    input logic sample_valid,
    output logic [1:0] dominant_band // 0 low, 1 mid, 2 high
);
    localparam int FRAC = 8;
    localparam int SIGNAL_W = 26;
    localparam int MAG_W = SIGNAL_W - FRAC;
    localparam int LOW_SHIFT = RATE_40K ? 5 : 4;
    localparam int HIGH_SHIFT = RATE_40K ? 2 : 1;
    localparam int COUNT_W = WINDOW_SAMPLES > 1 ? $clog2(WINDOW_SAMPLES) : 1;

    logic [3:0] valid_stage;
    logic [COUNT_W-1:0] window_index;
    logic signed [SIGNAL_W-1:0] pcm_q, slow_lp, fast_lp, slow_delta, fast_delta;
    logic signed [SIGNAL_W-1:0] band_q [0:2];
    logic [MAG_W-1:0] magnitude_q [0:2];
    logic [MAG_W+COUNT_W-1:0] sum [0:2];
    wire [MAG_W+COUNT_W-1:0] sum_next [0:2];

    for (genvar i = 0; i < 3; i++) begin : g_band
        wire [SIGNAL_W-1:0] magnitude = band_q[i][SIGNAL_W-1] ?
            -$unsigned(band_q[i]) : $unsigned(band_q[i]);
        assign sum_next[i] = sum[i] + magnitude_q[i];
        always_ff @(posedge clk) begin
            if (valid_stage[2]) magnitude_q[i] <= magnitude[SIGNAL_W-1:FRAC];
        end
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            valid_stage <= '0;
            slow_lp <= '0;
            fast_lp <= '0;
            window_index <= '0;
            dominant_band <= 0;
            for (int i = 0; i < 3; i++) sum[i] <= '0;
        end else begin
            valid_stage <= {valid_stage[2:0], sample_valid};
            if (sample_valid)
                pcm_q <= SIGNAL_W'(sample_in) <<< FRAC;
            if (valid_stage[0]) begin
                slow_delta <= pcm_q - slow_lp;
                fast_delta <= pcm_q - fast_lp;
            end
            if (valid_stage[1]) begin
                slow_lp <= slow_lp + (slow_delta >>> LOW_SHIFT);
                fast_lp <= fast_lp + (fast_delta >>> HIGH_SHIFT);
                band_q[0] <= slow_lp;
                band_q[1] <= fast_lp - slow_lp;
                band_q[2] <= fast_delta;
            end
            if (valid_stage[3]) begin
                if (window_index == COUNT_W'(WINDOW_SAMPLES-1)) begin
                    window_index <= '0;
                    for (int i = 0; i < 3; i++) sum[i] <= '0;
                    if (sum_next[2] > sum_next[1] && sum_next[2] > sum_next[0])
                        dominant_band <= 2;
                    else if (sum_next[1] > sum_next[0])
                        dominant_band <= 1;
                    else
                        dominant_band <= 0;
                end else begin
                    window_index <= window_index + 1'b1;
                    for (int i = 0; i < 3; i++) sum[i] <= sum_next[i];
                end
            end
        end
    end
endmodule
