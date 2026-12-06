module tb_fir_pe();
    timeunit 1ns;
    timeprecision 1ps;

    logic clk, rst, valid_in, valid_out;
    logic signed [15:0] a, b;
    logic signed [35:0] psum_in, psum_out;

    fir_pe dut (.*);

    initial begin : CLOCK_INITIALIZATION
        clk = 0;
    end

    always begin : CLOCK_GENERATION
        #5 clk = ~clk;
    end

    initial begin : TEST_VECTORS
        rst = 1;
        valid_in = 0;
        a = 0;
        b = 0;
        psum_in = 0;

        // Drive on falling edges. Check after rising edges.
        @(negedge clk);

        // Test 1: 0 + 3*4 = 12.
        rst = 0;
        valid_in = 1;
        a = 3;
        b = 4;
        @(posedge clk); #1;
        assert (valid_out === 1'b1 && psum_out === 36'sd12)
            else $fatal(1, "Test 1: expected valid sum 12, got %0d", psum_out);

        // Test 2: Back-to-back valid input, 10 + (-3)*4 = -2.
        @(negedge clk);
        a = -3;
        psum_in = 10;
        @(posedge clk); #1;
        assert (valid_out === 1'b1 && psum_out === -36'sd2)
            else $fatal(1, "Test 2: expected valid sum -2, got %0d", psum_out);

        // Test 3: Change the inputs while invalid. The sum should hold.
        @(negedge clk);
        valid_in = 0;
        a = 99;
        psum_in = 100;
        @(posedge clk); #1;
        assert (valid_out === 1'b0 && psum_out === -36'sd2)
            else $fatal(1, "Test 3: expected valid=0 and held sum -2");

        // Test 4: Largest positive product, (-32768)*(-32768).
        @(negedge clk);
        valid_in = 1;
        a = 16'sh8000;
        b = 16'sh8000;
        psum_in = 0;
        @(posedge clk); #1;
        assert (valid_out === 1'b1 && psum_out === 36'sd1073741824)
            else $fatal(1, "Test 4: full-width product was %0d", psum_out);

        // Test 5: Reset takes priority even while valid_in is high.
        @(negedge clk);
        rst = 1;
        @(posedge clk); #1;
        assert (valid_out === 1'b0 && psum_out === 36'sd0)
            else $fatal(1, "Test 5: reset should clear both outputs");

        // Test 6: Most negative product of two signed 16-bit operands.
        @(negedge clk);
        rst = 0;
        a = 16'sh8000;
        b = 16'sh7fff;
        @(posedge clk); #1;
        assert (valid_out === 1'b1 && psum_out === -36'sd1073709056)
            else $fatal(1, "Test 6: expected valid sum -1073709056, got %0d", psum_out);

        // Test 7: Adding one reaches the largest signed 36-bit sum.
        @(negedge clk);
        a = 1;
        b = 1;
        psum_in = 36'sh7_ffff_fffe;
        @(posedge clk); #1;
        assert (valid_out === 1'b1 && psum_out === 36'sh7_ffff_ffff)
            else $fatal(1, "Test 7: expected the largest signed 36-bit sum");

        // Test 8: Adding negative one reaches the smallest signed 36-bit sum.
        @(negedge clk);
        a = -1;
        psum_in = 36'sh8_0000_0001;
        @(posedge clk); #1;
        assert (valid_out === 1'b1 && psum_out === 36'sh8_0000_0000)
            else $fatal(1, "Test 8: expected the smallest signed 36-bit sum");

        $display("PASS: tb_fir_pe");
        $finish;
    end
endmodule
