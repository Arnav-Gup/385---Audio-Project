`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer: Krishna Nathan
//
// Create Date: 12/05/2026 05:20:11 PM
// Design Name:
// Module Name: fir_controller
// Project Name:
// Target Devices:
// Tool Versions:
// Description: Turns one accepted PCM sample into one filtered PCM output. Tells fir_history when to shift, selects the tap operands
// for each pass to the next. After the last pass, scales & saturates the result back to signed 16-bit PCM.
// In fir_top, connect sample_in directly to fir_history. Controller receives sample_valid and decides when to assert sample_accept.
// Coefficient writes go to fir_coefficients.
//
// PCM: For now, think of each PCM sample as one signed 16-bit number representing audio amplitude.
// Testbench can supply those numbers directly to fir_top.
// PDM: This is the microphone's one-bit stream. The decimator will eventually turn it into PCM.
// From the FIR controller's point of view, the testbench and the decimator supply the same kind of input.
// Dependencies:
//
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// IDLE: 	Assert sample_accept when sample_valid is high.
// On the accepting edge, the history shifts, and the controller clears the running sum, selects group 0, and advances to LOAD.
// LOAD: 	Register the operands for this group.
// For PE i, use tap index k = group * NUM_PE + i and load history[k] with coefficients[k]. If k >= NUM_TAPS, load zeros for that lane.
// START: 	Drive array_start high for one clock. The array samples the operands and seed at launch.
// WAIT_DONE: 	Hold the operands steady. On a rising edge with array_done high, capture array_result.
// If there are more groups, increment group and return to LOAD. Otherwise, go to FINISH.
// FINISH: Arithmetic-shift the captured signed sum right by COEFF_FRAC, clamp the wide shifted value to -32768�32767, and register sample_out with output_valid = 1. Return to IDLE.

//////////////////////////////////////////////////////////////////////////////////


module fir_controller #(
    parameter int NUM_TAPS = 16,
    parameter int NUM_PE = 4,
    parameter int DATA_W = 16,
    parameter int COEFF_W = 16,
    parameter int COEFF_FRAC = 15,
    parameter int ACC_W = DATA_W + COEFF_W + $clog2(NUM_TAPS)
)(
    input logic clk, // Shared clock and active-high synchronous reset.
    input logic rst,

    // Sample acceptance
    input logic sample_valid, // A new PCM sample is available at fir_top.
    output logic sample_accept, // 	Enables the history shift on the edge that accepts the sample.
    output logic busy, // 	The controller is processing a sample.

    // Full tap window from fir_history and fir_coefficients
    input logic signed [DATA_W-1:0]  history      [0:NUM_TAPS-1], // 	history[k] holds x[n-k] after the new sample is accepted.
    input logic signed [COEFF_W-1:0] coefficients [0:NUM_TAPS-1], // 	Coefficients with 15 fractional bits.

    // Operands and launch signal sent to systolic_array
    output logic                      array_start, // 	One-clock pulse that launches an array pass.
    output logic signed [DATA_W-1:0]  array_samples      [0:NUM_PE-1], //	One sample operand per PE.
    output logic signed [COEFF_W-1:0] array_coefficients [0:NUM_PE-1], // 	One coefficient operand per PE.
    output logic signed [ACC_W-1:0]   array_initial_sum, // Zero for the first pass, the previous pass's result thereafter.

    // Result returned by systolic_array
    input logic                    array_ready, // Accepts the pass while array_start is high.
    input logic                    array_done, // The array's result is valid.
    input logic signed [ACC_W-1:0] array_result, // 	Running sum after the current pass.

    // Filtered PCM output
    output logic signed [DATA_W-1:0] sample_out, // Filtered PCM sample.
    output logic                     output_valid // One-clock pulse when sample_out is updated.
    );

    // Array passes per sample. Round up so a partial final group gets a pass.
    localparam int NUM_GROUPS = (NUM_TAPS + NUM_PE - 1) / NUM_PE;
    // Bits needed for the group counter. Keep one bit for a single group.
    localparam int GROUP_W = (NUM_GROUPS > 1) ? $clog2(NUM_GROUPS) : 1;
    // Zero-based index of the last pass, sized to match group.
    localparam logic [GROUP_W-1:0] LAST_GROUP = GROUP_W'(NUM_GROUPS - 1);

    // Largest signed PCM output. With DATA_W = 16, this is +32767.
    localparam logic signed [DATA_W-1:0] PCM_MAX =
        {1'b0, {(DATA_W-1){1'b1}}};
    // Smallest signed PCM output. With DATA_W = 16, this is -32768.
    localparam logic signed [DATA_W-1:0] PCM_MIN =
        {1'b1, {(DATA_W-1){1'b0}}};
    // Three bits encode the five phases of one sample computation.
    typedef enum logic [2:0] {
        IDLE,
        LOAD,
        START,
        WAIT_DONE,
        FINISH
   } state_t;

   state_t state, next_state; // Current registered state and combinational choice for the next clock edge.

   logic[GROUP_W-1:0] group; // Zero-based index of the current group of taps.
   logic signed [ACC_W-1:0] running_sum; // Full-precision sum through the last completed pass.
   logic signed [ACC_W-1:0] scaled_sum; // Sum after removing the coefficient scale, still wide for limit checks.
   logic signed [DATA_W-1:0] saturated_sample; // Clamped PCM value to register in FINISH.

   always_comb begin : OUTPUT_LOGIC // FSM output logic
        sample_accept = 1'b0;
        busy = 1'b0;
        array_start = 1'b0;

        //Zero for first pass, then previous pass's result (initial sum)
        array_initial_sum = running_sum;

        if(!rst)
        begin
            unique case (state)
                IDLE:
                begin
                    sample_accept = sample_valid;
                end

                START:
                begin
                    busy = 1'b1;
                    array_start = 1'b1;
                end

                LOAD, WAIT_DONE, FINISH:
                begin
                    busy = 1'b1;
                end
                default: begin
                    // keep the inactive defaults
                end
             endcase
        end
        // Keep the shifted value wide until after the range checks.
        scaled_sum = running_sum >>> COEFF_FRAC;
        if(scaled_sum > PCM_MAX)
            saturated_sample = PCM_MAX;
        else if(scaled_sum < PCM_MIN)
            saturated_sample = PCM_MIN;
        else
            saturated_sample = scaled_sum[DATA_W-1:0];
   end

   // 2. Next-state logic.
    always_comb begin : NEXT_STATE_LOGIC
        next_state = state;

        unique case (state)
            IDLE: begin
                if (sample_accept)
                    next_state = LOAD;
            end

            LOAD:  next_state = START;
            START: if (array_ready) next_state = WAIT_DONE;

            WAIT_DONE: begin
                if (array_done) begin
                    if (group == LAST_GROUP)
                        next_state = FINISH;
                    else
                        next_state = LOAD;
                end
            end

            FINISH:  next_state = IDLE;
            default: next_state = IDLE;
        endcase
    end

    // 3. State register and datapath registers.
    always_ff @(posedge clk) begin : REGISTER_UPDATE
        if (rst) begin
            state        <= IDLE;
            group        <= '0;
            running_sum  <= '0;
            sample_out   <= '0;
            output_valid <= 1'b0;

            for (int i = 0; i < NUM_PE; i++) begin // i selects the PE lane.
                array_samples[i]      <= '0;
                array_coefficients[i] <= '0;
            end
        // no reset
        end else begin
            state        <= next_state;
            output_valid <= 1'b0;

            unique case (state)
                IDLE: begin
                    if (sample_accept) begin
                        group       <= '0;
                        running_sum <= '0;
                    end
                end

                LOAD: begin
                    for (int i = 0; i < NUM_PE; i++) begin // i selects the PE lane.
                        int tap_index; // Global history and coefficient index for this PE lane.
                        tap_index = int'(group) * NUM_PE + i;

                        if (tap_index < NUM_TAPS) begin
                            array_samples[i]      <= history[tap_index];
                            array_coefficients[i] <= coefficients[tap_index];
                        end else begin
                            array_samples[i]      <= '0;
                            array_coefficients[i] <= '0;
                        end
                    end
                end

                WAIT_DONE: begin
                    if (array_done) begin
                        running_sum <= array_result;

                        if (group != LAST_GROUP)
                            group <= group + 1'b1;
                    end
                end

                FINISH: begin
                    sample_out   <= saturated_sample;
                    output_valid <= 1'b1;
                end

                default: begin
                    // START uses the operands already registered in LOAD.
                end
            endcase
        end
    end


endmodule
