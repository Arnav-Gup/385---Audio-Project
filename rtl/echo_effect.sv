`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Krishna Nathan
// 
// Create Date: 12/09/2026 12:29:53 AM
// Design Name: 
// Module Name: echo_effect
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
/* Specification. Add one delayed repeat at half amplitude. 
With the proposed defaults, the equation is y[n] = x[n] + 0.5 × x[n - 4000]. At 16 kHz, 4,000 samples is 250 ms.
Store the original input samples in a 4,096-entry circular BRAM buffer. 
On each valid input, request the delayed sample and keep a registered copy of the current sample. 
When the synchronous BRAM read returns, add the two with a wider signed sum, saturate to 16 bits, and assert output_valid. 
Until you've collected 4,000 samples of history, use zero for the delayed term. 
Track how much history is valid so you can clear the echo without clearing every RAM entry.
*/
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module echo_effect #(
    parameter int DATA_W = 16, 
    parameter int BUFFER_DEPTH = 4096, 
    parameter int DELAY_SAMPLES = 4000
)(
    input logic clk, // Shared 100 MHz FPGA clock. 
    input logic rst, // Active-high synchronous reset. Clears pointers, history validity, and pending output.
    input logic clear_history, // One-clock pulse that starts a fresh delay history, such as when a new clip begins. If a valid sample arrives on the same edge, treat it as sample zero of the new history.
    input logic signed [DATA_W-1:0] sample_in, // Signed PCM sample to store and mix with the delayed sample.
    input logic sample_valid, // High on a rising edge when a new PCM sample arrives. Advances the write pointer once.
    output logic signed [DATA_W-1:0] sample_out, // Registered, saturated sum of the current sample and the attenuated delayed sample.
    output logic output_valid //	High for one clock when the mixed result is ready after the BRAM read.
);
    // Add the circular BRAM buffer, history count, and output mixer here.
      localparam int ADDR_W  = $clog2(BUFFER_DEPTH);
    localparam int COUNT_W = $clog2(DELAY_SAMPLES + 1);

    localparam logic [ADDR_W-1:0]  DELAY_OFFSET = ADDR_W'(DELAY_SAMPLES);
    localparam logic [COUNT_W-1:0] HISTORY_FULL = COUNT_W'(DELAY_SAMPLES);

    // Extended signed limits for the wider mixer.
    localparam logic signed [DATA_W:0] PCM_MAX = {2'b00, {(DATA_W-1){1'b1}}};
    localparam logic signed [DATA_W:0] PCM_MIN = {2'b11, {(DATA_W-1){1'b0}}};

    (* ram_style = "block" *)
    logic signed [DATA_W-1:0] history_ram [0:BUFFER_DEPTH-1];

    logic [ADDR_W-1:0]  write_pointer;
    logic [COUNT_W-1:0] history_count; // Saturates once one full delay is stored

    logic [ADDR_W-1:0] write_addr_q, read_addr_q;
    logic signed [DATA_W-1:0] input_q;
    logic request_valid_q, history_ready_q;

    logic signed [DATA_W-1:0] dry_q, delayed_q;
    logic mix_valid_q, use_delayed_q;

    // Address truncation implements wraparound for a power-of-two BRAM depth.
    wire [ADDR_W-1:0] current_addr = clear_history ? '0 : write_pointer;

    wire signed [DATA_W:0] dry_wide     = {dry_q[DATA_W-1], dry_q};
    wire signed [DATA_W:0] delayed_wide = {delayed_q[DATA_W-1], delayed_q};
    // Shift the signed sample before the mux to preserve its sign.
    wire signed [DATA_W:0] half_delayed = delayed_wide >>> 1;
    wire signed [DATA_W:0] echo_term    = use_delayed_q ? half_delayed : '0;
    wire signed [DATA_W:0] mixed        = dry_wide + echo_term;
    // Stage 1: accept a new sample and register the BRAM addresses.
    always_ff @(posedge clk) begin
        if (rst) begin
            write_pointer   <= '0;
            history_count   <= '0;
            request_valid_q <= 1'b0;
            history_ready_q <= 1'b0;
            write_addr_q    <= '0;
            read_addr_q     <= '0;
            input_q         <= '0;
        end else begin
            request_valid_q <= sample_valid;

            if (sample_valid) begin
                write_addr_q    <= current_addr;
                read_addr_q     <= current_addr - DELAY_OFFSET;
                input_q         <= sample_in;
                history_ready_q <= !clear_history && (history_count == HISTORY_FULL);
                write_pointer   <= current_addr + 1'b1;

                if (clear_history)
                    history_count <= COUNT_W'(1);
                else if (history_count < HISTORY_FULL)
                    history_count <= history_count + 1'b1;
            end else if (clear_history) begin
                write_pointer <= '0;
                history_count <= '0;
            end
        end
    end

    // Stage 2: store the original sample and synchronously read its echo.
    // Clearing history resets the bookkeeping above, so the RAM needs no reset.
    always_ff @(posedge clk) begin
        if (!rst && !clear_history && request_valid_q) begin
            history_ram[write_addr_q] <= input_q;

            if (history_ready_q)
                delayed_q <= history_ram[read_addr_q];
        end
    end

    always_ff @(posedge clk) begin
        if (rst || clear_history) begin
            dry_q         <= '0;
            mix_valid_q   <= 1'b0;
            use_delayed_q <= 1'b0;
            sample_out    <= '0;
            output_valid  <= 1'b0;
        end else begin
            mix_valid_q  <= request_valid_q;
            output_valid <= mix_valid_q;

            if (request_valid_q) begin
                dry_q         <= input_q;
                use_delayed_q <= history_ready_q;
            end

            // Stage 3: mix the aligned dry and delayed samples, then saturate.
            if (mix_valid_q) begin
                if (mixed > PCM_MAX)
                    sample_out <= PCM_MAX[DATA_W-1:0];
                else if (mixed < PCM_MIN)
                    sample_out <= PCM_MIN[DATA_W-1:0];
                else
                    sample_out <= mixed[DATA_W-1:0];
            end
        end
    end
endmodule
