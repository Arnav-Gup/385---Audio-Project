`timescale 1ns / 1ps
//
// Converts 2 MHz PDM to 80 kHz with a CIC. The low-pass FIR then
// suppresses frequencies above the shared audio passband before /5 (16 kHz) or /2
// (40 kHz) output decimation.
module pdm_decimator_two_stage #(
    parameter int OUTPUT_DECIMATION = 5,
    parameter int NUM_PE = 4,
    parameter bit EXTERNAL_ARRAY = 0
) (
    input logic clk, rst, pdm_bit, pdm_valid,
    output wire signed [15:0] sample,
    output wire sample_valid,
    output wire mac_valid,
    input wire mac_ready, mac_done,
    output wire signed [15:0] mac_samples [0:NUM_PE-1],
    output wire signed [17:0] mac_coefficients [0:NUM_PE-1],
    output wire signed [41:0] mac_initial_sum,
    input wire signed [41:0] mac_result
);
    wire signed [15:0] intermediate_pcm;
    wire intermediate_valid;

    pdm_decimator_cic #(.DECIMATION(25), .SCALE_SHIFT(-1)) cic (
        .clk(clk), .rst(rst), .pdm_bit(pdm_bit), .pdm_valid(pdm_valid),
        .sample(intermediate_pcm), .sample_valid(intermediate_valid)
    );

    pcm_lowpass_decimator #(
        .OUTPUT_DECIMATION(OUTPUT_DECIMATION), .NUM_PE(NUM_PE), .EXTERNAL_ARRAY(EXTERNAL_ARRAY)
    ) fir (
        .clk(clk), .rst(rst), .sample_in(intermediate_pcm), .input_valid(intermediate_valid),
        .sample_out(sample), .output_valid(sample_valid),
        .mac_valid(mac_valid), .mac_ready(mac_ready), .mac_done(mac_done),
        .mac_samples(mac_samples), .mac_coefficients(mac_coefficients),
        .mac_initial_sum(mac_initial_sum), .mac_result(mac_result)
    );
endmodule

// 129-tap Kaiser-window low-pass, Q17 coefficients, 6.5 kHz design cutoff.
module pcm_lowpass_decimator #(
    parameter int OUTPUT_DECIMATION = 5,
    parameter int NUM_PE = 4,
    parameter bit EXTERNAL_ARRAY = 0
) (
    input logic clk, rst,
    input logic signed [15:0] sample_in,
    input logic input_valid,
    output logic signed [15:0] sample_out,
    output logic output_valid,
    output wire mac_valid,
    input wire mac_ready, mac_done,
    output logic signed [15:0] mac_samples [0:NUM_PE-1],
    output logic signed [17:0] mac_coefficients [0:NUM_PE-1],
    output wire signed [41:0] mac_initial_sum,
    input wire signed [41:0] mac_result
);
    localparam int TAP_COUNT = 129;
    localparam int LAST_GROUP_TAP = ((TAP_COUNT - 1) / NUM_PE) * NUM_PE;
    logic signed [15:0] history [0:TAP_COUNT-1];
    logic [2:0] phase;
    logic [7:0] group_tap;
    typedef enum logic [2:0] {IDLE, LOAD, REQUEST, WAIT_DONE, OUTPUT_SAMPLE} mac_state_t;
    mac_state_t state;
    logic signed [41:0] sum;
    wire signed [41:0] scaled = sum >>> 17;
    wire signed [41:0] result;
    wire done;
    wire ready = EXTERNAL_ARRAY ? mac_ready : 1'b1;

    assign mac_valid = state == REQUEST;
    assign mac_initial_sum = sum;

    if (EXTERNAL_ARRAY) begin : g_external_array
        assign result = mac_result;
        assign done = mac_done;
    end else begin : g_local_array
        systolic_array #(.NUM_PE(NUM_PE), .COEFF_W(18), .ACC_W(42)) mac_array (
            .clk(clk), .rst(rst), .start(mac_valid), .samples(mac_samples),
            .coefficients(mac_coefficients), .initial_sum(sum), .result(result), .done(done)
        );
    end

    function automatic logic signed [17:0] tap_weight(input logic [7:0] index);
        case (index)
            8'd0: tap_weight = 18'sd5;
            8'd1: tap_weight = 18'sd5;
            8'd2: tap_weight = 18'sd2;
            8'd3: tap_weight = -18'sd3;
            8'd4: tap_weight = -18'sd11;
            8'd5: tap_weight = -18'sd18;
            8'd6: tap_weight = -18'sd23;
            8'd7: tap_weight = -18'sd21;
            8'd8: tap_weight = -18'sd10;
            8'd9: tap_weight = 18'sd8;
            8'd10: tap_weight = 18'sd31;
            8'd11: tap_weight = 18'sd52;
            8'd12: tap_weight = 18'sd63;
            8'd13: tap_weight = 18'sd58;
            8'd14: tap_weight = 18'sd32;
            8'd15: tap_weight = -18'sd11;
            8'd16: tap_weight = -18'sd64;
            8'd17: tap_weight = -18'sd113;
            8'd18: tap_weight = -18'sd140;
            8'd19: tap_weight = -18'sd131;
            8'd20: tap_weight = -18'sd80;
            8'd21: tap_weight = 18'sd8;
            8'd22: tap_weight = 18'sd115;
            8'd23: tap_weight = 18'sd212;
            8'd24: tap_weight = 18'sd270;
            8'd25: tap_weight = 18'sd260;
            8'd26: tap_weight = 18'sd172;
            8'd27: tap_weight = 18'sd14;
            8'd28: tap_weight = -18'sd180;
            8'd29: tap_weight = -18'sd362;
            8'd30: tap_weight = -18'sd475;
            8'd31: tap_weight = -18'sd473;
            8'd32: tap_weight = -18'sd334;
            8'd33: tap_weight = -18'sd73;
            8'd34: tap_weight = 18'sd258;
            8'd35: tap_weight = 18'sd576;
            8'd36: tap_weight = 18'sd787;
            8'd37: tap_weight = 18'sd812;
            8'd38: tap_weight = 18'sd610;
            8'd39: tap_weight = 18'sd199;
            8'd40: tap_weight = -18'sd341;
            8'd41: tap_weight = -18'sd879;
            8'd42: tap_weight = -18'sd1262;
            8'd43: tap_weight = -18'sd1355;
            8'd44: tap_weight = -18'sd1080;
            8'd45: tap_weight = -18'sd450;
            8'd46: tap_weight = 18'sd421;
            8'd47: tap_weight = 18'sd1332;
            8'd48: tap_weight = 18'sd2035;
            8'd49: tap_weight = 18'sd2294;
            8'd50: tap_weight = 18'sd1949;
            8'd51: tap_weight = 18'sd976;
            8'd52: tap_weight = -18'sd487;
            8'd53: tap_weight = -18'sd2140;
            8'd54: tap_weight = -18'sd3571;
            8'd55: tap_weight = -18'sd4327;
            8'd56: tap_weight = -18'sd4018;
            8'd57: tap_weight = -18'sd2404;
            8'd58: tap_weight = 18'sd531;
            8'd59: tap_weight = 18'sd4549;
            8'd60: tap_weight = 18'sd9182;
            8'd61: tap_weight = 18'sd13803;
            8'd62: tap_weight = 18'sd17734;
            8'd63: tap_weight = 18'sd20372;
            8'd64: tap_weight = 18'sd21290;
            default: tap_weight = '0;
        endcase
    endfunction

    always_ff @(posedge clk) begin
        if (rst) begin
            for (int i = 0; i < TAP_COUNT; i++)
                history[i] <= '0;
            phase <= '0;
            group_tap <= '0;
            state <= IDLE;
            sum <= '0;
            sample_out <= '0;
            output_valid <= 0;
        end else begin
            output_valid <= 0;
            if (input_valid) begin
                history[0] <= sample_in;
                for (int i = 1; i < TAP_COUNT; i++)
                    history[i] <= history[i-1];
                if (phase == 3'(OUTPUT_DECIMATION-1))
                    phase <= '0;
                else
                    phase <= phase + 1'b1;
            end

            case (state)
                IDLE: if (input_valid && phase == 3'(OUTPUT_DECIMATION-1)) begin
                    group_tap <= '0;
                    sum <= '0;
                    state <= LOAD;
                end
                LOAD: begin
                    for (int lane = 0; lane < NUM_PE; lane++) begin
                        logic [7:0] tap;
                        tap = group_tap + 8'(lane);
                        if (tap < 8'(TAP_COUNT)) begin
                            mac_samples[lane] <= history[tap];
                            mac_coefficients[lane] <= tap_weight(tap <= 8'd64 ? tap : 8'd128 - tap);
                        end else begin
                            mac_samples[lane] <= '0;
                            mac_coefficients[lane] <= '0;
                        end
                    end
                    state <= REQUEST;
                end
                REQUEST: if (ready) state <= WAIT_DONE;
                WAIT_DONE: if (done) begin
                    sum <= result;
                    group_tap <= group_tap + 8'(NUM_PE);
                    state <= group_tap == 8'(LAST_GROUP_TAP) ? OUTPUT_SAMPLE : LOAD;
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
