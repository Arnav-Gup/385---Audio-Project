module tb_systolic_array();
    timeunit 1ns;
    timeprecision 1ps;

    localparam int NUM_PE = 4;

    logic clk, rst, start, done;
    logic signed [15:0] samples [0:NUM_PE-1];
    logic signed [15:0] coefficients [0:NUM_PE-1];
    logic signed [35:0] initial_sum, result;

    systolic_array #(.NUM_PE(NUM_PE)) dut (.*);


    // A separate DUT exercises the minimum supported array size.
    logic single_start, single_done;
    logic signed [15:0] single_sample [0:0];
    logic signed [15:0] single_coefficient [0:0];
    logic signed [35:0] single_result;

    systolic_array #(.NUM_PE(1)) single_dut (
        .clk(clk), .rst(rst), .start(single_start),
        .samples(single_sample), .coefficients(single_coefficient),
        .initial_sum(36'sd10), .result(single_result), .done(single_done)
    );

    initial begin : CLOCK_INITIALIZATION
        clk = 0;
    end

    always begin : CLOCK_GENERATION
        #5 clk = ~clk;
    end

    initial begin : TEST_VECTORS
        rst = 1;
        start = 0;
        initial_sum = 0;

        single_start = 0;
        single_sample[0] = 3;
        single_coefficient[0] = 4;

        samples[0] = 8;
        samples[1] = 6;
        samples[2] = 4;
        samples[3] = 2;
        coefficients[0] = 1;
        coefficients[1] = 2;
        coefficients[2] = 3;
        coefficients[3] = 4;

        @(posedge clk); #1;
        assert (done === 1'b0 && result === 36'sd0)
            else $fatal(1, "Reset should clear done and result");

        // Test 1: 8*1 + 6*2 + 4*3 + 2*4 = 40.
        @(negedge clk);
        rst = 0;
        start = 1;

        @(posedge clk); #1; // Edge 1: PE0
        assert (done === 1'b0) else $fatal(1, "Done came early at PE0");
        @(negedge clk);
        start = 0;

        repeat (NUM_PE - 2) begin // Edges 2 and 3: PE1 and PE2
            @(posedge clk); #1;
            assert (done === 1'b0) else $fatal(1, "Done came early");
        end

        @(posedge clk); #1; // Edge 4: PE3
        assert (done === 1'b1 && result === 36'sd40)
            else $fatal(1, "Test 1: expected done=1 and result=40, got %0d", result);

        @(posedge clk); #1;
        assert (done === 1'b0) else $fatal(1, "Done should last one clock");

        // Test 2: Keep the operands and start the sum at 100.
        @(negedge clk);
        initial_sum = 100;
        start = 1;
        @(negedge clk); // Launch edge has passed. Drop start.
        start = 0;

        repeat (NUM_PE - 1) @(posedge clk);
        #1;
        assert (done === 1'b1 && result === 36'sd140)
            else $fatal(1, "Test 2: expected done=1 and result=140, got %0d", result);

        // Test 3: Four maximum positive products add up to 2**32.
        @(negedge clk);
        initial_sum = 0;
        for (int i = 0; i < NUM_PE; i++) begin
            samples[i] = 16'sh8000;
            coefficients[i] = 16'sh8000;
        end
        start = 1;
        @(negedge clk);
        start = 0;
        repeat (NUM_PE - 1) @(posedge clk);
        #1;
        assert (done === 1'b1 && result === 36'sd4294967296)
            else $fatal(1, "Test 3: expected valid sum 4294967296, got %0d", result);

        // Test 4: A negative sum travels through every PE.
        @(negedge clk);
        samples[0] = -8;
        samples[1] = 6;
        samples[2] = 4;
        samples[3] = 2;
        coefficients[0] = 10;
        coefficients[1] = 2;
        coefficients[2] = 3;
        coefficients[3] = 4;
        start = 1;
        @(negedge clk);
        start = 0;
        repeat (NUM_PE - 1) @(posedge clk);
        #1;
        assert (done === 1'b1 && result === -36'sd48)
            else $fatal(1, "Test 4: expected valid sum -48, got %0d", result);

        // Test 5: Reset on the edge that would have produced done.
        @(negedge clk);
        start = 1;
        @(negedge clk); // Edge 1 has passed.
        start = 0;
        repeat (NUM_PE - 2) @(posedge clk); // Edges 2 and 3.
        @(negedge clk);
        rst = 1;
        @(posedge clk); #1; // Edge 4.
        assert (done === 1'b0 && result === 36'sd0)
            else $fatal(1, "Test 5: reset did not cancel the pass");

        @(negedge clk);
        rst = 0;
        repeat (NUM_PE) begin
            @(posedge clk); #1;
            assert (done === 1'b0)
                else $fatal(1, "Test 5: canceled pass produced a stale done");
        end

        // Test 6: Launch a fresh pass after reset using the same operands.
        @(negedge clk);
        start = 1;
        @(negedge clk);
        start = 0;
        repeat (NUM_PE - 1) @(posedge clk);
        #1;
        assert (done === 1'b1 && result === -36'sd48)
            else $fatal(1, "Test 6: expected valid sum -48 after reset, got %0d", result);

        // Test 7: With one PE, launch and completion share a rising edge.
        @(negedge clk);
        single_start = 1;
        @(posedge clk); #1;
        assert (single_done === 1'b1 && single_result === 36'sd22)
            else $fatal(1, "Test 7: expected 10 + 3*4 = 22 at launch, got %0d", single_result);

        @(negedge clk);
        single_start = 0;
        @(posedge clk); #1;
        assert (single_done === 1'b0)
            else $fatal(1, "Test 7: single-PE done should last one clock");

        $display("PASS: tb_systolic_array");
        $finish;
    end
endmodule
