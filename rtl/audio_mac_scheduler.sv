`timescale 1ns / 1ps

// One group in flight. The captured operands stay stable through the last PE.
module audio_mac_scheduler #(
    parameter int CLIENTS = 3,
    parameter int NUM_PE = 4,
    parameter int DATA_W = 16,
    parameter int COEFF_W = 18,
    parameter int ACC_W = 42
)(
    input logic clk, rst,
    input logic [CLIENTS-1:0] valid,
    output logic [CLIENTS-1:0] ready, done,
    input logic signed [DATA_W-1:0] samples [0:CLIENTS-1][0:NUM_PE-1],
    input logic signed [COEFF_W-1:0] coefficients [0:CLIENTS-1][0:NUM_PE-1],
    input logic signed [ACC_W-1:0] initial_sum [0:CLIENTS-1],
    output wire signed [ACC_W-1:0] result
);
    typedef enum logic [1:0] {IDLE, LAUNCH, WAIT_DONE} state_t;
    state_t state;
    localparam int CLIENT_W = CLIENTS > 1 ? $clog2(CLIENTS) : 1;
    logic [CLIENT_W-1:0] selected, owner;
    logic signed [DATA_W-1:0] samples_q [0:NUM_PE-1];
    logic signed [COEFF_W-1:0] coefficients_q [0:NUM_PE-1];
    logic signed [ACC_W-1:0] initial_sum_q;
    wire array_done;
    wire array_start = state == LAUNCH;

    always_comb begin
        // Lower client index has higher priority.
        selected = '0;
        for (int i = CLIENTS-1; i >= 0; i--)
            if (valid[i]) selected = CLIENT_W'(i);

        ready = '0;
        done = '0;
        if (!rst && state == IDLE && (|valid))
            ready[selected] = 1'b1;
        if (!rst && state == WAIT_DONE && array_done)
            done[owner] = 1'b1;
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            owner <= 0;
        end else begin
            case (state)
                IDLE: if (|valid) begin
                    owner <= selected;
                    for (int lane = 0; lane < NUM_PE; lane++) begin
                        samples_q[lane] <= samples[selected][lane];
                        coefficients_q[lane] <= coefficients[selected][lane];
                    end
                    initial_sum_q <= initial_sum[selected];
                    state <= LAUNCH;
                end
                LAUNCH: state <= WAIT_DONE;
                WAIT_DONE: if (array_done) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end

    systolic_array #(.NUM_PE(NUM_PE), .DATA_W(DATA_W), .COEFF_W(COEFF_W), .ACC_W(ACC_W)) mac_array (
        .clk(clk), .rst(rst), .start(array_start), .samples(samples_q),
        .coefficients(coefficients_q), .initial_sum(initial_sum_q), .result(result), .done(array_done)
    );
endmodule
