`timescale 1ns / 1ps
// Two 256-pixel plots, at x=192..447, y=96..223 and 272..399.
module waveform_renderer (
    input logic [9:0] drawX, drawY,
    input logic signed [15:0] input_sample, output_sample,
    input logic input_valid, output_valid,
    output logic wave_on,
    output logic [11:0] wave_color
);
    integer signed input_y, output_y, pixel_y;
    always_comb
    begin
        input_y = 160 - ($signed(input_sample) >>> 10);
        output_y = 336 - ($signed(output_sample) >>> 10);
        pixel_y = {1'b0, drawY};
        wave_on = 0;
        wave_color = 12'h4df;
        if (drawX >= 192 && drawX < 448)
        begin
            if (input_valid && drawY >= 96 && drawY < 224 &&
                pixel_y >= input_y-1 && pixel_y <= input_y+1)
                wave_on = 1;
            if (output_valid && drawY >= 272 && drawY < 400 &&
                pixel_y >= output_y-1 && pixel_y <= output_y+1)
            begin wave_on = 1; wave_color = 12'h5f8; end
        end
    end
endmodule
