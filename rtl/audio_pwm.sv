`timescale 1ns / 1ps

// Converts signed PCM to a one-bit PWM stream for the audio output circuit.
// For a 100 MHz clock and PWM_W=10, each period is 1024 clocks (97.656 kHz).
// New samples update pending duty. Active duty changes only at period wrap,
// so a sample arriving mid-period cannot shorten or extend the current pulse.
module audio_pwm #(
    parameter int DATA_W = 16, // Signed PCM width
    parameter int PWM_W  = 10, // Counter width, from 1 through DATA_W
    parameter bit FRACTIONAL_DUTY = 0 // Use the lower PCM bits across PWM periods
)(
    input  logic                     clk,          // Shared system clock
    input  logic                     rst,          // Synchronous active-high reset
    input  logic signed [DATA_W-1:0] sample_in,    // Signed PCM amplitude
    input  logic                     sample_valid, // Capture sample_in on this edge
    output logic                     pwm_out       // Registered one-bit PWM output
);
    localparam logic [DATA_W-1:0] MID_PCM = {1'b1, {(DATA_W-1){1'b0}}};
    localparam logic [PWM_W:0] MID_DUTY = {2'b01, {(PWM_W-1){1'b0}}};

    wire [DATA_W-1:0] offset_pcm = sample_in ^ MID_PCM;
    logic [DATA_W-1:0] pending_pcm;
    logic [PWM_W-1:0] phase;
    wire [PWM_W-1:0] next_phase = phase + 1'b1;
    wire [PWM_W-1:0] whole_duty = pending_pcm[DATA_W-1 -: PWM_W];
    logic [PWM_W:0] active_duty;
    wire [PWM_W:0] duty_at_wrap;

    if (FRACTIONAL_DUTY && DATA_W > PWM_W) begin : g_fractional
        localparam int FRAC_W = DATA_W - PWM_W;
        logic [FRAC_W-1:0] remainder;
        wire [FRAC_W:0] fraction_sum =
            {1'b0, remainder} + {1'b0, pending_pcm[FRAC_W-1:0]};

        // Add an extra high slot whenever the accumulated fraction reaches
        // one slot. Hold that duty for the entire upcoming PWM period.
        assign duty_at_wrap = {1'b0, whole_duty} + fraction_sum[FRAC_W];

        always_ff @(posedge clk) begin
            if (rst)
                remainder <= '0;
            else if (next_phase == '0)
                remainder <= fraction_sum[FRAC_W-1:0];
        end
    end else begin : g_integer
        assign duty_at_wrap = {1'b0, whole_duty};
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            phase       <= '0;
            pending_pcm <= MID_PCM;
            active_duty <= MID_DUTY;
            pwm_out     <= 1'b1;
        end else begin
            phase <= next_phase;
            if (sample_valid)
                pending_pcm <= offset_pcm;

            if (next_phase == '0) begin
                // Samples arriving on the wrap edge take effect one period later.
                active_duty <= duty_at_wrap;
                pwm_out <= (duty_at_wrap != '0);
            end else begin
                pwm_out <= ({1'b0, next_phase} < active_duty);
            end
        end
    end
endmodule
