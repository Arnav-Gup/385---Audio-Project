`timescale 1ns / 1ps

module tb_echo_effect;
    localparam int DELAY_SAMPLES = 4000;
    localparam int BUFFER_DEPTH = 4096;

    logic clk = 0;
    logic rst = 1;
    logic clear_history = 0;
    logic sample_valid = 0;
    logic signed [15:0] sample_in = 0;
    wire output_valid;
    wire signed [15:0] sample_out;

    echo_effect dut (.*);

    always #5 clk = ~clk;

    // The reference uses a linear sample history, independent of BRAM
    // addresses and pointer wrap in the DUT.
    int signed history [0:3*DELAY_SAMPLES];
    int sample_index = 0;
    logic expected_valid_1 = 0, expected_valid_2 = 0;
    int signed expected_value_1 = 0, expected_value_2 = 0;

    task automatic step(
        input logic valid,
        input logic signed [15:0] value,
        input logic clear = 0,
        input logic reset = 0
    );
        logic expected_valid;
        int signed expected_value, sum, delayed;

        @(negedge clk);
        rst = reset;
        clear_history = clear;
        sample_in = value;
        sample_valid = valid;

        expected_valid = expected_valid_2 && !clear && !reset;
        expected_value = expected_value_2;
        expected_valid_2 = expected_valid_1 && !clear && !reset;
        expected_value_2 = expected_value_1;
        expected_valid_1 = valid && !reset;

        if (clear || reset)
            sample_index = 0;

        if (expected_valid_1) begin
            delayed = 0;
            if (sample_index >= DELAY_SAMPLES)
                delayed = history[sample_index - DELAY_SAMPLES];
            sum = int'(value) + (delayed >>> 1);
            if (sum > 32767)
                sum = 32767;
            else if (sum < -32768)
                sum = -32768;
            expected_value_1 = sum;
            history[sample_index] = int'(value);
            sample_index++;
        end

        @(posedge clk); #1;
        if (output_valid !== expected_valid)
            $fatal(1, "Echo valid mismatch at %0t: got %b, expected %b",
                   $time, output_valid, expected_valid);
        if (expected_valid && $signed(sample_out) !== expected_value)
            $fatal(1, "Echo sample mismatch at %0t: got %0d, expected %0d",
                   $time, $signed(sample_out), expected_value);
    endtask

    initial begin
        step(0, 0, 0, 1);

        // Two impulses cover the true 250 ms delay and negative attenuation.
        // A marker written after the pointer wraps must also echo once.
        step(1, 16'sd1000);
        step(1, -16'sd5);
        for (int n = 2; n <= BUFFER_DEPTH + DELAY_SAMPLES + 2; n++) begin
            if (n == DELAY_SAMPLES-1)
                repeat (4) step(0, 16'sd999);
            if (n == BUFFER_DEPTH + 1)
                step(1, 16'sd222);
            else
                step(1, 0);
        end
        repeat (3) step(0, 0);

        // Full-scale mix must saturate in both directions.
        step(1, 16'sd30000, 1);
        step(1, -16'sd30000);
        repeat (DELAY_SAMPLES-2) step(1, 0);
        step(1, 16'sd30000);
        step(1, -16'sd30000);
        repeat (3) step(0, 0);

        // Clear with a sample on the same edge. Flush old in-flight samples
        // and start a new history, without leaking old RAM data into it.
        step(1, 16'sd1111);
        step(1, 16'sd2222);
        step(1, 16'sd444, 1);
        repeat (DELAY_SAMPLES+1) step(1, 0);
        repeat (3) step(0, 0);

        // Clear without an input, and reset with an input pending.
        step(1, 16'sd4444);
        step(0, 0, 1);
        step(1, 16'sd5555);
        step(1, 16'sd6666, 0, 1);
        step(1, -16'sd123);
        repeat (3) step(0, 0);

        $display("PASS tb_echo_effect (4000-sample delay, wrap, signed saturation, clear/reset)");
        $finish;
    end

    initial begin
        #1000000;
        $fatal(1, "Echo test watchdog expired");
    end
endmodule
