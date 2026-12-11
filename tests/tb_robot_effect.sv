`timescale 1ns / 1ps

module tb_robot_effect;
    localparam int HALF_PERIOD_SAMPLES = 80;
    localparam int DC_SHIFT = 6;

    logic clk = 0, rst = 1, sample_valid = 0;
    logic signed [15:0] sample_in = 0;
    wire output_valid;
    wire signed [15:0] sample_out;
    always #5 clk = ~clk;

    robot_effect #(.HALF_PERIOD_SAMPLES(HALF_PERIOD_SAMPLES), .DC_SHIFT(DC_SHIFT)) dut (.*);

    integer signed ref_dc_q = 0, held_sample = 0;
    integer ref_phase = 0;
    logic ref_invert = 0;
    task automatic check_sample(input logic valid, input logic signed [15:0] value);
        integer signed input_q, error_q, centered, modulated;
        @(negedge clk);
        sample_valid = valid;
        sample_in = value;
        @(posedge clk);
        if (rst) begin
            ref_dc_q = 0;
            ref_phase = 0;
            ref_invert = 0;
            held_sample = 0;
        end else if (valid) begin
            input_q = $signed(value);
            input_q = input_q <<< 8;
            error_q = input_q - ref_dc_q;
            centered = error_q >>> 8;
            modulated = ref_invert ? -centered : centered;
            if (modulated > 32767) modulated = 32767;
            else if (modulated < -32768) modulated = -32768;
            held_sample = modulated;
            ref_dc_q = ref_dc_q + (error_q >>> DC_SHIFT);
            if (ref_phase == HALF_PERIOD_SAMPLES-1) begin
                ref_phase = 0;
                ref_invert = !ref_invert;
            end else ref_phase = ref_phase + 1;
        end
        #1;
        if (output_valid !== valid || $signed(sample_out) !== 16'(held_sample))
            $fatal(1,"Robot input=%0d valid=%b got=%0d valid=%b expected=%0d valid=%b",
                value,valid,$signed(sample_out),output_valid,held_sample,valid);
    endtask

    initial begin
        @(posedge clk); #1;
        if (output_valid !== 0 || sample_out !== 0)
            $fatal(1,"Robot reset did not clear output");
        @(negedge clk); rst = 0;

        // Alternate signs so the DC tracker stays near zero while four carrier
        // half-periods are checked. Idle clocks at a phase boundary do not count.
        for (int n=0; n<4*HALF_PERIOD_SAMPLES; n++) begin
            if (n == HALF_PERIOD_SAMPLES)
                repeat (5) check_sample(0,16'sd999);
            check_sample(1,(n%2) ? -16'sd1200 : 16'sd1200);
        end

        // Directed signed extremes, full negative half-period, reset and idle hold.
        @(negedge clk); rst = 1; sample_valid = 0;
        @(posedge clk); #1;
        ref_dc_q=0; ref_phase=0; ref_invert=0; held_sample=0;
        @(negedge clk); rst = 0;
        check_sample(1,-16'sd32768);
        repeat (79) check_sample(1,-16'sd32768);
        check_sample(1,-16'sd32768);
        check_sample(1,-16'sd42);
        check_sample(0,16'sd999);

        // A constant DC input must converge close to zero before modulation.
        @(negedge clk); rst = 1; sample_valid = 0;
        @(posedge clk); #1;
        ref_dc_q=0; ref_phase=0; ref_invert=0; held_sample=0;
        @(negedge clk); rst = 0;
        repeat (4096) check_sample(1,16'sd2000);
        if (held_sample > 10 || held_sample < -10)
            $fatal(1,"Robot DC tracker did not settle: residual=%0d",held_sample);

        $display("PASS tb_robot_effect (80-sample phases, idle gaps, signed extremes, DC settling, reset)");
        $finish;
    end

    initial begin
        #100000;
        $fatal(1,"Robot test watchdog expired");
    end
endmodule
