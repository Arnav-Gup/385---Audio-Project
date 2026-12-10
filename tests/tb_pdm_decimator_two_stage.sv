`timescale 1ns / 1ps
module tb_pdm_decimator_two_stage;
    logic clk=0, rst=1, pdm_bit=0, pdm_valid=0;
    always #5 clk = ~clk;
    wire signed [15:0] sample;
    wire sample_valid;
    pdm_decimator_two_stage dut (.mac_valid(), .mac_ready(1'b0), .mac_done(1'b0), .mac_samples(),
        .mac_coefficients(), .mac_initial_sum(), .mac_result(42'sd0), .*);

    int output_count, magnitude_sum;
    time last_sample;
    always @(posedge sample_valid) begin
        if (output_count != 0 && $time - last_sample != 25000)
            $fatal(1, "Output sample period was incorrect");
        last_sample = $time;
        if (output_count >= 32)
            magnitude_sum += sample < 0 ? -int'(sample) : int'(sample);
        output_count++;
    end

    task automatic drive_tone(input int frequency, input int min_level, input int max_level);
        real error_integral;
        real signal_value;
        int average;
        @(negedge clk);
        rst = 1;
        output_count=0;
        magnitude_sum=0;
        error_integral=0.0;
        @(negedge clk);
        rst = 0;
        for (int n=0; n<125*128; n++) begin
            signal_value = 0.25 * $sin(6.283185307179586 * frequency * n / 2000000.0);
            pdm_bit = (error_integral + signal_value >= 0.0);
            error_integral += signal_value - (pdm_bit ? 1.0 : -1.0);
            pdm_valid = 1;
            @(negedge clk);
            pdm_valid = 0;
            repeat (19) @(negedge clk);
        end
        repeat (390) @(negedge clk);
        if (output_count != 128) $fatal(1, "Expected 128 samples, got %0d", output_count);
        average = magnitude_sum / (output_count - 32);
        $display("Tone %0d Hz, mean absolute PCM %0d", frequency, average);
        if (average < min_level || average > max_level)
            $fatal(1, "Frequency response outside expected range");
    endtask

    initial begin
        drive_tone(0, 0, 2);
        drive_tone(1000, 4500, 5400);
        drive_tone(20000, 0, 60);
        $display("PASS: tb_pdm_decimator_two_stage silence, sample rate, voice band and alias rejection");
        $finish;
    end
endmodule
