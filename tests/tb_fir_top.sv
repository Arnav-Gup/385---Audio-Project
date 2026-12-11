`timescale 1ns / 1ps

module tb_fir_top;
    wire passed_4pe, passed_3pe;

    // Both configurations run the same PCM and coefficient vectors.
    fir_top_test #(.NUM_PE(4)) baseline (.passed(passed_4pe));
    fir_top_test #(.NUM_PE(3)) padded   (.passed(passed_3pe));

    initial begin
        wait (passed_4pe && passed_3pe);
        $display("PASS: tb_fir_top");
        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "FIR testbench timed out");
    end
endmodule

module fir_top_test #(parameter int NUM_PE = 4)(
    output logic passed
);
    localparam int NUM_TAPS = 16;
    localparam int NUM_GROUPS = (NUM_TAPS + NUM_PE - 1) / NUM_PE;
    // One signed 1 kHz period at the baseline 16 kHz sample rate.
    localparam logic signed [15:0] TONE [0:15] = '{
        0, 3061, 5657, 7391, 8000, 7391, 5657, 3061,
        0, -3061, -5657, -7391, -8000, -7391, -5657, -3061
    };

    logic clk, reset;
    logic sample_valid, coeff_we;
    logic [3:0] coeff_addr;
    logic signed [15:0] sample_in, coeff_data;
    wire signed [15:0] sample_out;
    wire output_valid, busy, lms_sample_ready, lms_output_valid;
    wire signed [15:0] lms_cleaned_sample;

    fir_top #(.NUM_TAPS(NUM_TAPS), .NUM_PE(NUM_PE)) dut (
        .clk(clk), .reset(reset),
        .sample_in(sample_in), .sample_valid(sample_valid),
        .coeff_we(coeff_we), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .sample_out(sample_out), .output_valid(output_valid), .busy(busy),
        .lms_noisy_sample(16'sd0), .lms_reference_sample(16'sd0),
        .lms_sample_valid(1'b0), .lms_adapt_enable(1'b0),
        .lms_sample_ready(lms_sample_ready), .lms_cleaned_sample(lms_cleaned_sample),
        .lms_output_valid(lms_output_valid),
        .reverb_request(1'b0), .reverb_reserved(1'b0), .reverb_sample(16'sd0),
        .reverb_coefficient(18'sd0)
    );

    initial begin : CLOCK_INITIALIZATION
        clk = 0;
    end

    always begin : CLOCK_GENERATION
        #5 clk = ~clk;
    end

    // Drive on a falling edge. Return after the accepting rising edge.
    task automatic send_sample(input logic signed [15:0] value);
        @(negedge clk);
        assert (busy === 1'b0)
            else $fatal(1, "%0d PEs: FIR was busy at sample launch", NUM_PE);
        sample_in = value;
        sample_valid = 1;
        @(posedge clk); #1;
        assert (busy === 1'b1 && output_valid === 1'b0)
            else $fatal(1, "%0d PEs: sample acceptance failed", NUM_PE);
        @(negedge clk);
        sample_valid = 0;
    endtask

    // Check one output and the one-clock valid pulse.
    task automatic expect_sample(input logic signed [15:0] expected);
        wait (output_valid === 1'b1);
        #1;
        assert (sample_out === expected && busy === 1'b0)
            else $fatal(1, "%0d PEs: expected %0d, got %0d", NUM_PE, expected, sample_out);
        @(posedge clk); #1;
        assert (output_valid === 1'b0)
            else $fatal(1, "%0d PEs: output_valid should last one clock", NUM_PE);
    endtask

    task automatic write_coefficient(
        input logic [3:0] address,
        input logic signed [15:0] value
    );
        @(negedge clk);
        assert (busy === 1'b0)
            else $fatal(1, "%0d PEs: preset write attempted while busy", NUM_PE);
        coeff_addr = address;
        coeff_data = value;
        coeff_we = 1;
        @(negedge clk);
        coeff_we = 0;
    endtask

    // Count real array launches to check both the fold and final-group timing.
    int launch_count;
    always @(posedge clk) begin
        if (reset || (sample_valid && !busy))
            launch_count <= 0;
        else if (dut.array_start)
            launch_count <= launch_count + 1;
    end

    always @(negedge clk) begin
        if (output_valid === 1'b1)
            assert (launch_count == NUM_GROUPS)
                else $fatal(1, "%0d PEs: expected %0d array launches, got %0d",
                            NUM_PE, NUM_GROUPS, launch_count);
    end

    initial begin : TEST_VECTORS
        passed = 0;
        reset = 1;
        sample_in = 0;
        sample_valid = 0;
        coeff_we = 0;
        coeff_addr = 0;
        coeff_data = 0;

        repeat (2) @(negedge clk);
        reset = 0;

        // Test 1: Moving-average step response from zero history.
        send_sample(1600);
        expect_sample(100);

        // Test 2: A sample and a coefficient write offered while busy are ignored.
        send_sample(1600);
        sample_in = 9999;
        sample_valid = 1;
        coeff_addr = 15;
        coeff_data = -32768;
        coeff_we = 1;
        @(negedge clk);
        sample_valid = 0;
        coeff_we = 0;
        expect_sample(200);
        for (int n = 3; n <= NUM_TAPS; n++) begin
            send_sample(1600);
            expect_sample(16'(n * 100));
        end
        send_sample(1600);
        expect_sample(1600);

        // Test 3: Cancel an active transaction and check recovery and reset history.
        send_sample(-1600);
        repeat (3) @(negedge clk);
        reset = 1;
        @(posedge clk); #1;
        assert (busy === 1'b0 && output_valid === 1'b0 && sample_out === 16'sd0)
            else $fatal(1, "%0d PEs: reset failed", NUM_PE);
        @(negedge clk);
        reset = 0;
        repeat (40) begin
            @(posedge clk); #1;
            assert (output_valid === 1'b0)
                else $fatal(1, "%0d PEs: stale output after reset", NUM_PE);
        end
        send_sample(-1600);
        expect_sample(-100);

        // Test 4: Program distinct taps across passes and check the impulse response.
        // Flush the previous sample from history before injecting the impulse.
        for (int k = 0; k < NUM_TAPS; k++)
            write_coefficient(4'(k), 0);
        write_coefficient(0, 8192);   // +1/4
        write_coefficient(4, -4096);  // -1/8
        write_coefficient(15, 2048);  // +1/16, alone in the last 3-PE group

        for (int n = 1; n <= NUM_TAPS; n++) begin
            send_sample(0);
            case (n)
                4:       expect_sample(200);
                15:      expect_sample(-100);
                default: expect_sample(0);
            endcase
        end

        send_sample(16000);
        expect_sample(4000);
        for (int n = 1; n <= NUM_TAPS; n++) begin
            send_sample(0);
            case (n)
                4:       expect_sample(-2000);
                15:      expect_sample(1000);
                default: expect_sample(0);
            endcase
        end

        // Test 5: Arithmetic shift rounds a tiny negative result down.
        write_coefficient(0, 1);
        send_sample(-1);
        expect_sample(-1);

        // Test 6: Force positive and negative clipping with two near-unity taps.
        write_coefficient(0, 32767);
        write_coefficient(1, 32767);
        send_sample(32767);
        expect_sample(32765); // Prior history entry is -1.
        send_sample(32767);
        expect_sample(32767);

        send_sample(-32768);
        expect_sample(-1); // The two newest samples sum to -1.
        send_sample(-32768);
        expect_sample(-32768);

        // Sixteen equal taps reject a full 1 kHz period while retaining DC.
        for (int k = 0; k < NUM_TAPS; k++)
            write_coefficient(4'(k), 2048);
        for (int k = 0; k < 32; k++) begin
            send_sample(TONE[k % 16] + 16'sd3000);
            if (k >= 15) expect_sample(3000);
            else wait (output_valid);
        end

        // Identity minus moving average cancels that DC and retains the tone.
        for (int k = 0; k < NUM_TAPS; k++)
            write_coefficient(4'(k), (k == 0) ? 30720 : -2048);
        for (int k = 0; k < 32; k++) begin
            send_sample(TONE[k % 16] + 16'sd3000);
            expect_sample(TONE[k % 16]);
        end
        $display("PASS: 1 kHz and DC separation with %0d PEs", NUM_PE);

        $display("PASS: FIR pipeline with %0d PEs", NUM_PE);
        passed = 1;
    end
endmodule
