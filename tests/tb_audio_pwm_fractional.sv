`timescale 1ns / 1ps
module tb_audio_pwm_fractional;
    logic clk=0, rst=1, sample_valid=0;
    logic signed [15:0] sample_in;
    wire pwm_out;
    always #5 clk=~clk;

    audio_pwm #(.FRACTIONAL_DUTY(1)) dut (.*);

    task automatic count_slots(input logic signed [15:0] value, input int expected);
        int high_slots = 0;
        @(negedge clk);
        rst=1;
        sample_valid=0;
        @(negedge clk);
        rst=0;
        sample_in=value;
        sample_valid=1;
        @(negedge clk);
        sample_valid=0;
        do begin
            @(posedge clk); #1;
        end while (dut.phase != 0);
        for (int i=0; i<65536; i++) begin
            if (pwm_out === 1'b1) high_slots++;
            else if (pwm_out !== 1'b0) $fatal(1, "Unknown PWM value");
            if (i != 65535) begin
                @(posedge clk); #1;
            end
        end
        if (high_slots != expected)
            $fatal(1, "PCM %0d: got %0d slots, expected %0d", value, high_slots, expected);
    endtask

    initial begin
        count_slots(16'sd0,32768);
        count_slots(16'sd1,32769);
        count_slots(-16'sd1,32767);
        count_slots(16'sh8000,0);
        count_slots(16'sh7fff,65535);
        $display("PASS: tb_audio_pwm_fractional silence, +/-1 PCM bit and full scale");
        $finish;
    end
endmodule
