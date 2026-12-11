`timescale 1ns / 1ps
module tb_playback_rate_step;
    logic [2:0] speed_code=0;
    wire [3:0] step_quarters;
    playback_rate_step dut (.*);
    initial begin
        for (int code=0; code<=6; code++) begin
            speed_code=3'(code); #1;
            if (step_quarters !== 4'(2+code))
                $fatal(1,"speed code %0d produced quarter-step %0d",code,step_quarters);
        end
        speed_code=7; #1;
        if (step_quarters !== 4'd4) $fatal(1,"invalid code must safely default to 1x");
        $display("PASS tb_playback_rate_step"); $finish;
    end
endmodule
