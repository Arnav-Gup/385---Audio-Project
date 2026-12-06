`timescale 1ns / 1ps

module tb_pdm_decimator;
    logic clk = 0;
    always #5 clk = ~clk;

    logic rst, pdm_bit, pdm_valid;
    wire signed [15:0] sample_out;
    wire sample_valid;
    pdm_decimator dut (.*);

    // Check a full window, including bubbles and the last incoming bit.
    task automatic check_window(input int ones, input int expected);
        for (int i = 0; i < 125; i++) begin
            @(negedge clk);
            pdm_valid = 0;
            pdm_bit = 1; // This invalid bit must be ignored.
            @(posedge clk); #1;
            assert (sample_valid === 1'b0) else $fatal(1, "Unexpected valid during gap");

            @(negedge clk);
            pdm_valid = 1;
            pdm_bit = (i >= 125 - ones);
            @(posedge clk); #1;
            assert (sample_valid === (i == 124)) else $fatal(1, "Wrong boundary at bit %0d", i);
        end
        assert (sample_out === 16'(expected))
            else $fatal(1, "%0d ones: got %0d, expected %0d", ones, sample_out, expected);
        @(negedge clk);
        pdm_valid = 0;
    endtask

    initial begin : TEST_VECTORS
        rst = 1;
        pdm_valid = 0;
        pdm_bit = 0;
        @(negedge clk);
        rst = 0;
        check_window(0, -32768);
        check_window(62, -263);
        check_window(63, 262);
        check_window(125, 32767);

        // Reset with a partially accumulated window.
        @(negedge clk);
        pdm_bit = 1;
        pdm_valid = 1;
        repeat (10) @(negedge clk);
        rst = 1;
        @(negedge clk);
        rst = 0;
        pdm_valid = 0;
        check_window(1, -32244);

        $display("PASS: tb_pdm_decimator");
        $finish;
    end
endmodule
