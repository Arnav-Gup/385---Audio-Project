`timescale 1ns / 1ps
// Each column represents one of 256 consecutive PCM samples. At the DDR
// target's 40 kHz rate the complete view spans 6.4 ms instead of 16 ms.
module waveform_renderer (
    input logic [9:0] drawX, drawY,
    input logic signed [15:0] input_sample, output_sample,
    input logic signed [15:0] previous_input, previous_output,
    input logic input_valid, output_valid,
    output logic wave_on,
    output logic [11:0] wave_color
);
    localparam int CENTER_Y = 288;
    integer signed sample_y, prior_y, top_y, bottom_y, pixel_y;
    logic plot_valid;

    // Shared fixed zoom. Saturate at the plot edges, never wrap.
    function automatic integer signed plot_y(input logic signed [15:0] sample);
        integer signed delta;
        delta = int'(sample) / 128;
        if (delta > 42) delta = 42;
        if (delta < -42) delta = -42;
        return CENTER_Y - delta;
    endfunction

    always_comb
    begin
        wave_color = 12'h5af;
        plot_valid = 0;
        sample_y = CENTER_Y;
        prior_y = CENTER_Y;
        if (drawX >= 48 && drawX < 304)
        begin
            sample_y = plot_y(input_sample);
            prior_y = (drawX == 48) ? sample_y : plot_y(previous_input);
            plot_valid = input_valid;
        end
        else if (drawX >= 336 && drawX < 592)
        begin
            wave_color = 12'h3da;
            sample_y = plot_y(output_sample);
            prior_y = (drawX == 336) ? sample_y : plot_y(previous_output);
            plot_valid = output_valid;
        end
        top_y = (sample_y < prior_y) ? sample_y : prior_y;
        bottom_y = (sample_y > prior_y) ? sample_y : prior_y;
        pixel_y = int'(drawY);
        wave_on = plot_valid && pixel_y >= top_y-1 && pixel_y <= bottom_y+1;
    end
endmodule
