`timescale 1ns / 1ps

// One complex DFT bin from 128 accepted PCM samples. Bin 8 measures 1 kHz
// at 16 kHz. A rectangular window and Q15 twiddles keep this client small.
module spectrum_bin #(
    parameter int NUM_PE = 4,
    parameter int DATA_W = 16,
    parameter int COEFF_W = 16,
    parameter int ACC_W = DATA_W + COEFF_W + 7
)(
    input logic clk, reset,
    input logic signed [DATA_W-1:0] sample_in,
    input logic sample_accept,
    output wire request,
    input logic ready,
    output logic signed [DATA_W-1:0] samples [0:NUM_PE-1],
    output logic signed [COEFF_W-1:0] coeffs [0:NUM_PE-1],
    output logic signed [ACC_W-1:0] seed,
    input logic signed [ACC_W-1:0] result,
    input logic done,
    output logic signed [ACC_W-1:0] bin_real, bin_imag,
    output logic bin_valid
);
    localparam int WINDOW_SIZE = 128;
    localparam int INDEX_W = $clog2(WINDOW_SIZE + 1);
    localparam int LANE_W = (NUM_PE > 1) ? $clog2(NUM_PE) : 1;
    localparam int TWIDDLE_SHIFT = (COEFF_W < 16) ? 16 - COEFF_W : 0;
    typedef enum logic [1:0] {CAPTURE, LOAD, REQUEST, WAIT_DONE} state_t;
    state_t state;
    logic [INDEX_W-1:0] index; // 128 means the final group has been loaded.
    logic [LANE_W-1:0] lane;
    logic imaginary;
    logic signed [ACC_W-1:0] pending_real;
    logic signed [DATA_W-1:0] window [0:WINDOW_SIZE-1];

    // cos(2*pi*phase/16) rounded to Q15. Limit both extrema to +/-32767.
    function automatic logic signed [15:0] cosine(input logic [3:0] phase);
        case (phase)
            4'd0:  return  16'sd32767;
            4'd1,  4'd15: return  16'sd30274;
            4'd2,  4'd14: return  16'sd23170;
            4'd3,  4'd13: return  16'sd12540;
            4'd4,  4'd12: return  16'sd0;
            4'd5,  4'd11: return -16'sd12540;
            4'd6,  4'd10: return -16'sd23170;
            4'd7,  4'd9:  return -16'sd30274;
            default:      return -16'sd32767;
        endcase
    endfunction

    // cos(theta + pi/2) is -sin(theta), the forward DFT imaginary weight.
    wire [3:0] phase = index[3:0] + (imaginary ? 4'd4 : 4'd0);
    wire signed [15:0] twiddle = cosine(phase) >>> TWIDDLE_SHIFT;
    assign request = state == REQUEST;

    always_ff @(posedge clk) begin
        if (!reset && state == CAPTURE && sample_accept)
            window[index[INDEX_W-2:0]] <= sample_in;
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= CAPTURE;
            index <= '0;
            lane <= '0;
            imaginary <= 1'b0;
            seed <= '0;
            pending_real <= '0;
            bin_real <= '0;
            bin_imag <= '0;
            bin_valid <= 1'b0;
        end else begin
            bin_valid <= 1'b0;
            case (state)
                CAPTURE: if (sample_accept) begin
                    if (index == INDEX_W'(WINDOW_SIZE - 1)) begin
                        index <= '0;
                        state <= LOAD;
                    end else
                        index <= index + 1'b1;
                end
                LOAD: begin
                    // Load one lane per clock. Pad the last group for non-divisors.
                    samples[lane] <= index < WINDOW_SIZE ? window[index[INDEX_W-2:0]] : '0;
                    coeffs[lane] <= index < WINDOW_SIZE ? COEFF_W'(twiddle) : '0;
                    if (index < WINDOW_SIZE)
                        index <= index + 1'b1;
                    if (lane == LANE_W'(NUM_PE - 1)) begin
                        lane <= '0;
                        state <= REQUEST;
                    end else
                        lane <= lane + 1'b1;
                end
                REQUEST: if (ready)
                    state <= WAIT_DONE;
                WAIT_DONE: if (done) begin
                    if (index != INDEX_W'(WINDOW_SIZE)) begin
                        seed <= result;
                        state <= LOAD;
                    end else begin
                        index <= '0;
                        seed <= '0;
                        imaginary <= !imaginary;
                        if (imaginary) begin
                            bin_real <= pending_real;
                            bin_imag <= result;
                            bin_valid <= 1'b1;
                            state <= CAPTURE;
                        end else begin
                            pending_real <= result;
                            state <= LOAD;
                        end
                    end
                end
                default: state <= CAPTURE;
            endcase
        end
    end
endmodule
