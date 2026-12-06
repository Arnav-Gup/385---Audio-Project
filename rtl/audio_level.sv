`timescale 1ns / 1ps
module audio_level #(parameter integer WINDOW_SAMPLES = 256) (
    input logic clk, reset,
    input logic signed [15:0] sample_in,
    input logic sample_valid,
    output logic [15:0] level
);
    localparam integer COUNT_WIDTH = (WINDOW_SAMPLES < 2) ? 1 : $clog2(WINDOW_SAMPLES);
    logic [COUNT_WIDTH-1:0] count;
    logic [15:0] peak, magnitude, next_peak;
    // Unsigned magnitude represents 32768 exactly, including 16'h8000.
    assign magnitude = sample_in[15] ? (~sample_in + 16'd1) : sample_in;
    assign next_peak = (magnitude > peak) ? magnitude : peak;
    always_ff @(posedge clk)
    begin
        if (reset) begin count <= 0; peak <= 0; level <= 0; end
        else if (sample_valid)
        begin
            if (count == WINDOW_SAMPLES-1)
            begin level <= next_peak; peak <= 0; count <= 0; end
            else begin peak <= next_peak; count <= count + 1'b1; end
        end
    end
endmodule
