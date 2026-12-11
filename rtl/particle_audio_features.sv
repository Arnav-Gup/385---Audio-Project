`timescale 1ns / 1ps

// Passive 256-sample meter. Two low-pass states split the processed PCM into
// three broad bands. Input valid strobes must be at least three clocks apart.
module particle_audio_features #(parameter bit RATE_40K = 0) (
    input logic clk, reset, sample_valid,
    input logic signed [15:0] sample_in,
    output logic [7:0] amplitude, bass, mid, treble, beat,
    output logic [55:0] contour
);
    localparam int LOW_SHIFT = RATE_40K ? 5 : 4;
    localparam int HIGH_SHIFT = RATE_40K ? 2 : 1;

    logic [3:0] valid_pipe;
    logic [7:0] index_q;
    logic signed [25:0] pcm_q, low_lp, upper_lp, low_delta, upper_delta;
    logic signed [25:0] band_q [0:3];
    logic signed [6:0] waveform_q [0:3];
    logic [55:0] contour_q;
    logic [15:0] magnitude_q [0:3];
    logic [23:0] sum [0:3];
    wire [23:0] sum_next [0:3];
    logic [7:0] envelope [0:3];
    logic block_ready;
    logic [11:0] baseline; // Four fractional bits
    wire [7:0] baseline_int = baseline[11:4];
    wire [7:0] attack = envelope[0] > baseline_int ? envelope[0] - baseline_int : 8'd0;
    wire [7:0] onset = attack < 8'd8 ? 8'd0 : attack >= 8'd64 ? 8'd255 : {attack[5:0], 2'b00};
    wire [7:0] beat_step = beat[7:3] != 0 ? {3'd0,beat[7:3]} : 8'd1;
    wire [7:0] beat_decay = beat > beat_step ? beat - beat_step : 8'd0;
    wire signed [12:0] baseline_error = $signed({1'b0,envelope[0],4'b0}) - $signed({1'b0,baseline});

    for (genvar band = 0; band < 4; band++) begin : g_band
        wire [25:0] absolute = band_q[band][25] ? -$unsigned(band_q[band]) : $unsigned(band_q[band]);
        assign sum_next[band] = sum[band] + 24'(magnitude_q[band]);
        always_ff @(posedge clk) begin
            if (reset) begin
                sum[band] <= 0;
                envelope[band] <= 0;
            end else if (valid_pipe[3]) begin
                if (&index_q) begin
                    sum[band] <= 0;
                    envelope[band] <= (|sum_next[band][23:20]) ? 8'hff : sum_next[band][19:12];
                end else sum[band] <= sum_next[band];
            end
            if (valid_pipe[2]) magnitude_q[band] <= absolute[23:8];
        end
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            valid_pipe <= 0;
            index_q <= 0;
            low_lp <= 0; upper_lp <= 0;
            contour_q <= 0; contour <= 0;
            amplitude <= 0; bass <= 0; mid <= 0; treble <= 0; beat <= 0;
            baseline <= 0;
            block_ready <= 0;
        end else begin
            valid_pipe <= {valid_pipe[2:0], sample_valid};
            block_ready <= valid_pipe[3] && (&index_q);
            if (sample_valid) begin
                pcm_q <= 26'(sample_in) <<< 8;
                waveform_q[0] <= sample_in[15:9];
            end
            waveform_q[1] <= waveform_q[0];
            waveform_q[2] <= waveform_q[1];
            waveform_q[3] <= waveform_q[2];
            if (valid_pipe[0]) begin
                low_delta <= pcm_q - low_lp;
                upper_delta <= pcm_q - upper_lp;
                band_q[0] <= pcm_q;
            end
            if (valid_pipe[1]) begin
                low_lp <= low_lp + (low_delta >>> LOW_SHIFT);
                upper_lp <= upper_lp + (upper_delta >>> HIGH_SHIFT);
                band_q[1] <= low_lp;
                band_q[2] <= upper_lp - low_lp;
                band_q[3] <= upper_delta;
            end
            if (valid_pipe[3]) begin
                index_q <= index_q + 1'b1;
                if (index_q[4:0] == 5'd15)
                    contour_q <= {contour_q[48:0], waveform_q[3]};
            end
            if (block_ready) begin
                amplitude <= envelope[0]; bass <= envelope[1];
                mid <= envelope[2]; treble <= envelope[3];
                beat <= onset > beat_decay ? onset : beat_decay;
                baseline <= baseline + 12'(baseline_error >>> 3);
                contour <= contour_q;
            end
        end
    end
endmodule
