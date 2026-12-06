`timescale 1ns / 1ps

module tb_audio_pwm;
    logic clk = 0;
    always #5 clk = ~clk;

    logic rst, sample_valid;
    logic signed [15:0] sample_in;
    wire pwm_out;
    audio_pwm dut (.*);

    // Check every slot and optionally offer a sample halfway through.
    task automatic check_period(
        input int high_slots,
        input logic offer_sample,
        input logic signed [15:0] new_sample
    );
        for (int slot = 0; slot < 1024; slot++) begin
            if (pwm_out !== (slot < high_slots))
                $fatal(1, "PWM slot %0d in period with duty %0d", slot, high_slots);
            sample_valid = offer_sample && (slot == 511);
            if (sample_valid)
                sample_in = new_sample;
            @(negedge clk);
        end
        $display("PWM edge check: %0d high clocks, %0d low clocks", high_slots, 1024-high_slots);
    endtask

    initial begin : TEST_VECTORS
        rst = 1;
        sample_valid = 0;
        sample_in = 0;
        @(negedge clk);
        rst = 0;

        // New sample at mid-period changes the following period only.
        check_period(512, 1, 16'sh8000);
        check_period(0,   1, 16'sh7fff);
        check_period(1023, 0, 0);

        // A sample arriving exactly at wrap waits one additional period.
        repeat (1023) @(negedge clk);
        sample_in = 0;
        sample_valid = 1;
        @(negedge clk);
        sample_valid = 0;
        check_period(1023, 0, 0);
        check_period(512,  0, 0);

        $display("PASS: tb_audio_pwm");
        $finish;
    end
endmodule
