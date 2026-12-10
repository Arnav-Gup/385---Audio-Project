`timescale 1ns / 1ps

// Peak-envelope compressor followed by the legacy manual volume. Both gain
// products are requests to the shared systolic array through lane zero.
module audio_output_gain #(
    parameter int DATA_W = 16,
    parameter int COEFF_W = 18,
    parameter int ACC_W = 42,
    parameter int RELEASE_SHIFT = 10
)(
    input logic clk, rst,
    input logic sample_valid, compress, clear_envelope, mute,
    input logic signed [DATA_W-1:0] sample_in,
    input logic [7:0] volume,
    output wire busy,
    output logic output_valid,
    output logic signed [DATA_W-1:0] sample_out,
    output wire mac_valid,
    input logic mac_ready, mac_done,
    output wire signed [DATA_W-1:0] mac_sample,
    output logic signed [COEFF_W-1:0] mac_coefficient,
    input logic signed [ACC_W-1:0] mac_result
);
    localparam int GAIN_FRAC = 14;
    localparam int ENVELOPE_FRAC = RELEASE_SHIFT;
    localparam logic [DATA_W-1:0] THRESHOLD = DATA_W'(1) << (DATA_W-3);

    typedef enum logic [3:0] {IDLE, PEAK, RELEASE_DELTA, UPDATE_ENVELOPE, CURVE,
                              DIVIDE, COMP_REQUEST, COMP_WAIT, VOLUME_SELECT,
                              VOL_REQUEST, VOL_WAIT} state_t;
    state_t state;
    logic signed [DATA_W-1:0] pcm;
    logic [7:0] volume_q;
    logic [DATA_W-1:0] magnitude_q;
    logic [DATA_W+ENVELOPE_FRAC-1:0] envelope, release_step_q;
    logic attack_q;
    logic [DATA_W-1:0] denominator, remainder;
    logic [GAIN_FRAC-1:0] gain;
    logic [3:0] fraction_left;
    wire [DATA_W-1:0] magnitude = pcm[DATA_W-1] ? -$unsigned(pcm) : $unsigned(pcm);
    wire [DATA_W+ENVELOPE_FRAC-1:0] peak = {magnitude_q, {ENVELOPE_FRAC{1'b0}}};
    wire [DATA_W-1:0] level = envelope[DATA_W+ENVELOPE_FRAC-1:ENVELOPE_FRAC];
    wire [DATA_W:0] doubled = {remainder, 1'b0};
    wire gain_bit = doubled >= {1'b0, denominator};
    wire [DATA_W:0] reduced = doubled - {1'b0, denominator};
    wire [GAIN_FRAC-1:0] next_gain = {gain[GAIN_FRAC-2:0], gain_bit};

    assign busy = state != IDLE;
    assign mac_valid = state == COMP_REQUEST || state == VOL_REQUEST;
    assign mac_sample = pcm;

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            envelope <= '0;
            output_valid <= 1'b0;
            sample_out <= '0;
        end else begin
            output_valid <= 1'b0;
            if (clear_envelope)
                envelope <= '0;

            case (state)
                IDLE: if (sample_valid) begin
                    pcm <= sample_in;
                    volume_q <= mute ? 8'd0 : volume;
                    if (compress) begin
                        state <= PEAK;
                    end else begin
                        envelope <= '0;
                        state <= VOLUME_SELECT;
                    end
                end
                PEAK: begin
                    magnitude_q <= magnitude;
                    state <= RELEASE_DELTA;
                end
                RELEASE_DELTA: begin
                    attack_q <= peak >= envelope;
                    release_step_q <= (envelope - peak) >> RELEASE_SHIFT;
                    state <= UPDATE_ENVELOPE;
                end
                UPDATE_ENVELOPE: begin
                    if (!clear_envelope)
                        envelope <= attack_q ? peak : envelope - (release_step_q == 0 ? 1 : release_step_q);
                    state <= CURVE;
                end
                CURVE: begin
                    if (level > THRESHOLD && volume_q != 0) begin
                        // Static curve T + (level-T)/4. Form attenuation gain in Q14.
                        denominator <= level;
                        remainder <= THRESHOLD + ((level - THRESHOLD) >> 2);
                        gain <= '0;
                        fraction_left <= 4'(GAIN_FRAC);
                        state <= DIVIDE;
                    end else begin
                        state <= VOLUME_SELECT;
                    end
                end
                DIVIDE: begin
                    remainder <= gain_bit ? reduced[DATA_W-1:0] : doubled[DATA_W-1:0];
                    gain <= next_gain;
                    fraction_left <= fraction_left - 1'b1;
                    if (fraction_left == 1) begin
                        mac_coefficient <= COEFF_W'(next_gain);
                        state <= COMP_REQUEST;
                    end
                end
                COMP_REQUEST: if (mac_ready) state <= COMP_WAIT;
                COMP_WAIT: if (mac_done) begin
                    pcm <= DATA_W'(mac_result >>> GAIN_FRAC);
                    state <= VOLUME_SELECT;
                end
                VOLUME_SELECT: begin
                    if (volume_q == 0 || volume_q == 255) begin
                        sample_out <= volume_q == 0 ? '0 : pcm;
                        output_valid <= 1'b1;
                        state <= IDLE;
                    end else begin
                        mac_coefficient <= COEFF_W'(volume_q);
                        state <= VOL_REQUEST;
                    end
                end
                VOL_REQUEST: if (mac_ready) state <= VOL_WAIT;
                VOL_WAIT: if (mac_done) begin
                    sample_out <= DATA_W'(mac_result >>> 8);
                    output_valid <= 1'b1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
