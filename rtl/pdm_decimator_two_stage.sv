`timescale 1ns / 1ps
//
// Converts 2 MHz PDM to 80 kHz with a CIC. The low-pass FIR suppresses
// frequencies above the shared audio passband before /5 (16 kHz) or /2
// (40 kHz) output decimation.
module pdm_decimator_two_stage #(parameter int OUTPUT_DECIMATION = 5) (
    input logic clk, rst, pdm_bit, pdm_valid,
    output wire signed [15:0] sample,
    output wire sample_valid
);
    wire signed [15:0] intermediate_pcm;
    wire intermediate_valid;

    pdm_decimator_cic #(.DECIMATION(25), .SCALE_SHIFT(-1)) cic (
        .clk(clk), .rst(rst), .pdm_bit(pdm_bit), .pdm_valid(pdm_valid),
        .sample(intermediate_pcm), .sample_valid(intermediate_valid)
    );

    pcm_lowpass_decimator #(.OUTPUT_DECIMATION(OUTPUT_DECIMATION)) fir (
        .clk(clk), .rst(rst), .sample_in(intermediate_pcm), .input_valid(intermediate_valid),
        .sample_out(sample), .output_valid(sample_valid)
    );
endmodule

// 129-tap Kaiser-window low-pass, Q17 coefficients, 6.5 kHz design cutoff.
// Input samples are 1250 system clocks apart, so one shared MAC is enough.
module pcm_lowpass_decimator #(parameter int OUTPUT_DECIMATION = 5) (
    input logic clk, rst,
    input logic signed [15:0] sample_in,
    input logic input_valid,
    output logic signed [15:0] sample_out,
    output logic output_valid
);
    localparam int TAP_COUNT = 129;
    logic signed [15:0] history [0:TAP_COUNT-1];
    logic [2:0] phase;
    logic [7:0] tap;
    typedef enum logic [2:0] {IDLE, FETCH, MULTIPLY, ACCUMULATE, OUTPUT_SAMPLE} mac_state_t;
    mac_state_t state;
    logic signed [15:0] tap_sample;
    logic signed [17:0] tap_coefficient;
    logic signed [33:0] product;
    logic signed [41:0] sum;
    logic signed [17:0] coefficient;
    wire [7:0] coefficient_index = (tap <= 8'd64) ? tap : 8'd128 - tap;
    // Register the history mux and the product before the accumulator.
    wire signed [41:0] next_sum = sum + 42'(product);
    wire signed [41:0] scaled = sum >>> 17;

    always_comb begin
        case (coefficient_index)
            8'd0: coefficient = 18'sd5;
            8'd1: coefficient = 18'sd5;
            8'd2: coefficient = 18'sd2;
            8'd3: coefficient = -18'sd3;
            8'd4: coefficient = -18'sd11;
            8'd5: coefficient = -18'sd18;
            8'd6: coefficient = -18'sd23;
            8'd7: coefficient = -18'sd21;
            8'd8: coefficient = -18'sd10;
            8'd9: coefficient = 18'sd8;
            8'd10: coefficient = 18'sd31;
            8'd11: coefficient = 18'sd52;
            8'd12: coefficient = 18'sd63;
            8'd13: coefficient = 18'sd58;
            8'd14: coefficient = 18'sd32;
            8'd15: coefficient = -18'sd11;
            8'd16: coefficient = -18'sd64;
            8'd17: coefficient = -18'sd113;
            8'd18: coefficient = -18'sd140;
            8'd19: coefficient = -18'sd131;
            8'd20: coefficient = -18'sd80;
            8'd21: coefficient = 18'sd8;
            8'd22: coefficient = 18'sd115;
            8'd23: coefficient = 18'sd212;
            8'd24: coefficient = 18'sd270;
            8'd25: coefficient = 18'sd260;
            8'd26: coefficient = 18'sd172;
            8'd27: coefficient = 18'sd14;
            8'd28: coefficient = -18'sd180;
            8'd29: coefficient = -18'sd362;
            8'd30: coefficient = -18'sd475;
            8'd31: coefficient = -18'sd473;
            8'd32: coefficient = -18'sd334;
            8'd33: coefficient = -18'sd73;
            8'd34: coefficient = 18'sd258;
            8'd35: coefficient = 18'sd576;
            8'd36: coefficient = 18'sd787;
            8'd37: coefficient = 18'sd812;
            8'd38: coefficient = 18'sd610;
            8'd39: coefficient = 18'sd199;
            8'd40: coefficient = -18'sd341;
            8'd41: coefficient = -18'sd879;
            8'd42: coefficient = -18'sd1262;
            8'd43: coefficient = -18'sd1355;
            8'd44: coefficient = -18'sd1080;
            8'd45: coefficient = -18'sd450;
            8'd46: coefficient = 18'sd421;
            8'd47: coefficient = 18'sd1332;
            8'd48: coefficient = 18'sd2035;
            8'd49: coefficient = 18'sd2294;
            8'd50: coefficient = 18'sd1949;
            8'd51: coefficient = 18'sd976;
            8'd52: coefficient = -18'sd487;
            8'd53: coefficient = -18'sd2140;
            8'd54: coefficient = -18'sd3571;
            8'd55: coefficient = -18'sd4327;
            8'd56: coefficient = -18'sd4018;
            8'd57: coefficient = -18'sd2404;
            8'd58: coefficient = 18'sd531;
            8'd59: coefficient = 18'sd4549;
            8'd60: coefficient = 18'sd9182;
            8'd61: coefficient = 18'sd13803;
            8'd62: coefficient = 18'sd17734;
            8'd63: coefficient = 18'sd20372;
            8'd64: coefficient = 18'sd21290;
            default: coefficient = '0;
        endcase
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            for (int i = 0; i < TAP_COUNT; i++)
                history[i] <= '0;
            phase <= '0;
            tap <= '0;
            state <= IDLE;
            tap_sample <= '0;
            tap_coefficient <= '0;
            product <= '0;
            sum <= '0;
            sample_out <= '0;
            output_valid <= 0;
        end else begin
            output_valid <= 0;
            if (input_valid) begin
                history[0] <= sample_in;
                for (int i = 1; i < TAP_COUNT; i++)
                    history[i] <= history[i-1];

                if (phase == 3'(OUTPUT_DECIMATION-1)) begin
                    phase <= '0;
                    tap <= '0;
                    state <= FETCH;
                    sum <= '0;
                end else begin
                    phase <= phase + 1'b1;
                end
            end

            case (state)
                IDLE: begin end
                FETCH: begin
                    tap_sample <= history[tap];
                    tap_coefficient <= coefficient;
                    state <= MULTIPLY;
                end
                MULTIPLY: begin
                    product <= tap_sample * tap_coefficient;
                    state <= ACCUMULATE;
                end
                ACCUMULATE: begin
                    sum <= next_sum;
                    if (tap == 8'd128) state <= OUTPUT_SAMPLE;
                    else begin
                        tap <= tap + 1'b1;
                        state <= FETCH;
                    end
                end
                OUTPUT_SAMPLE: begin
                    if (scaled > 42'sd32767) sample_out <= 16'sh7fff;
                    else if (scaled < -42'sd32768) sample_out <= 16'sh8000;
                    else sample_out <= scaled[15:0];
                    output_valid <= 1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
