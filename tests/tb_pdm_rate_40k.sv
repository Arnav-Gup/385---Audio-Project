`timescale 1ns / 1ps
module tb_pdm_rate_40k;
    logic clk = 0, rst = 1, pdm_bit = 0, pdm_valid = 0;
    always #5 clk = ~clk;
    wire signed [15:0] sample;
    wire sample_valid;
    pdm_decimator_two_stage #(.OUTPUT_DECIMATION(2)) dut (.mac_valid(), .mac_ready(1'b0), .mac_done(1'b0), .mac_samples(),
        .mac_coefficients(), .mac_initial_sum(), .mac_result(42'sd0), .*);
    time last_sample = 0;
    int samples = 0;
    always @(posedge sample_valid) begin
        if (samples > 0 && $time - last_sample != 25000)
            $fatal(1,"Incorrect 40 kHz interval");
        samples++;
        last_sample = $time;
    end
    initial begin
        repeat (5) @(negedge clk);
        rst = 0;
        repeat (1200) begin
            repeat (49) @(negedge clk);
            pdm_bit = ~pdm_bit;
            pdm_valid = 1;
            @(negedge clk);
            pdm_valid = 0;
        end
        repeat(500) @(posedge clk);
        if (samples != 24) $fatal(1,"Wrong output sample count %0d",samples);
        $display("PASS tb_pdm_rate_40k exactly 2500 clocks per sample");
        $finish;
    end
endmodule
