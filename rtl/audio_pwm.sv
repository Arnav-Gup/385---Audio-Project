`timescale 1ns / 1ps

// Converts signed PCM to a one-bit PWM stream for the audio output circuit.
// For a 100 MHz clock and PWM_W=10, each period is 1024 clocks (97.656 kHz).
// New samples update pending duty. Active duty changes only at period wrap,
// so a sample arriving mid-period cannot shorten or extend the current pulse.
module audio_pwm #(
    parameter int DATA_W = 16, // Signed PCM width
    parameter int PWM_W  = 10  // Counter width, from 1 through DATA_W
)(
    input  logic                     clk,          // Shared system clock
    input  logic                     rst,          // Synchronous active-high reset
    input  logic signed [DATA_W-1:0] sample_in,    // Signed PCM amplitude
    input  logic                     sample_valid, // Capture sample_in on this edge
    output logic                     pwm_out       // Registered one-bit PWM output
);
    localparam logic [PWM_W-1:0] MID_DUTY = {1'b1, {(PWM_W-1){1'b0}}};

    wire [DATA_W-1:0] offset_pcm;  // Unsigned PCM with zero at the midpoint
    wire [PWM_W-1:0] sample_duty;  // Upper PWM_W bits of offset PCM
    logic [PWM_W-1:0] phase;       // Slot currently driven at the PWM output
    wire [PWM_W-1:0] next_phase;   // Next slot, wrapping naturally at 2**PWM_W
    logic [PWM_W-1:0] pending_duty; // Most recent valid sample
    logic [PWM_W-1:0] active_duty;  // Duty held for the entire current period

    assign offset_pcm = sample_in ^ {1'b1, {(DATA_W-1){1'b0}}};
    assign sample_duty = offset_pcm[DATA_W-1 -: PWM_W];
    assign next_phase = phase + 1'b1;

    always_ff @(posedge clk) begin
        if (rst) begin
            phase        <= '0;
            pending_duty <= MID_DUTY;
            active_duty  <= MID_DUTY;
            pwm_out      <= 1'b1; // Slot zero of the initial 50% period
        end else begin
            phase <= next_phase;

            if (sample_valid)
                pending_duty <= sample_duty;

            if (next_phase == '0) begin
                // A sample captured on this same edge is applied one wrap later.
                active_duty <= pending_duty;
                pwm_out     <= (pending_duty != '0);
            end else begin
                pwm_out <= (next_phase < active_duty);
            end
        end
    end
endmodule
