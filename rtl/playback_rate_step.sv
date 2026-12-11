`timescale 1ns / 1ps
// Maps the user-visible seven speed choices to quarter-sample source advances.
// 2 quarters/sample is 0.50x and 8 quarters/sample is 2.00x. The default
// branch deliberately selects 1.00x so legacy/unconnected instances stay safe.
module playback_rate_step (
    input  logic [2:0] speed_code,
    output logic [3:0] step_quarters
);
    always_comb begin
        case (speed_code)
            3'd0: step_quarters = 4'd2; // 0.50x
            3'd1: step_quarters = 4'd3; // 0.75x
            3'd2: step_quarters = 4'd4; // 1.00x
            3'd3: step_quarters = 4'd5; // 1.25x
            3'd4: step_quarters = 4'd6; // 1.50x
            3'd5: step_quarters = 4'd7; // 1.75x
            3'd6: step_quarters = 4'd8; // 2.00x
            default: step_quarters = 4'd4;
        endcase
    end
endmodule
