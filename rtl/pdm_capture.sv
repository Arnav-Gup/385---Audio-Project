`timescale 1ns / 1ps

// Drives the Urbana microphone clock and captures one PDM bit per period.
// SELECT is tied low on the Urbana T3902. It drives DATA after the falling
// mic-clock edge. Sample near the middle of the low half, after DATA settles.
// The microphone clock goes to the pin only. All FPGA registers use clk.
module pdm_capture #(
    parameter int HALF_PERIOD_CYCLES = 25,    // 100 MHz / (2 * 25) = 2 MHz
    parameter int STARTUP_BITS       = 40000  // Discard 20 ms of data at 2 MHz
)(
    input  logic clk,       // Shared system clock
    input  logic rst,       // Synchronous active-high reset
    input  logic mic_data,  // One-bit data from the microphone pin
    output logic mic_clk,   // Square wave driven to the microphone pin
    output logic pdm_bit,   // Most recently captured PDM bit
    output logic pdm_valid  // One system-clock pulse per captured bit
);
    // Size the counters and choose a capture point within the low phase.
    localparam int PHASE_W = (HALF_PERIOD_CYCLES > 1) ? $clog2(HALF_PERIOD_CYCLES) : 1;
    localparam int STARTUP_W = (STARTUP_BITS > 0) ? $clog2(STARTUP_BITS + 1) : 1;
    localparam logic [PHASE_W-1:0] HALF_END = PHASE_W'(HALF_PERIOD_CYCLES - 1);
    localparam logic [PHASE_W-1:0] SAMPLE_PHASE = PHASE_W'(HALF_PERIOD_CYCLES / 2 - 1);

    logic [PHASE_W-1:0] phase_count; // System clocks within the current half-period
    logic [STARTUP_W-1:0] startup_left; // Number of microphone periods still to discard
    logic first_fall_seen; // The initial low half has no preceding microphone falling edge

    // Two stages resample the returned pin into clk before the capture point.
    (* ASYNC_REG = "TRUE" *) logic mic_meta, mic_sync; // First and second input stages

    always_ff @(posedge clk) begin
        if (rst) begin
            mic_meta        <= 1'b0;
            mic_sync        <= 1'b0;
            mic_clk         <= 1'b0;
            phase_count     <= '0;
            startup_left    <= STARTUP_W'(STARTUP_BITS);
            first_fall_seen <= 1'b0;
            pdm_bit         <= 1'b0;
            pdm_valid       <= 1'b0;
        end else begin
            mic_meta  <= mic_data;
            mic_sync  <= mic_meta;
            pdm_valid <= 1'b0;

            if (phase_count == HALF_END) begin
                phase_count <= '0;
                mic_clk     <= ~mic_clk;
                if (mic_clk)
                    first_fall_seen <= 1'b1;
            end else begin
                phase_count <= phase_count + 1'b1;
            end

            if (first_fall_seen && !mic_clk && phase_count == SAMPLE_PHASE) begin
                if (startup_left != '0)
                    startup_left <= startup_left - 1'b1;
                else begin
                    pdm_bit   <= mic_sync;
                    pdm_valid <= 1'b1;
                end
            end
        end
    end
endmodule
