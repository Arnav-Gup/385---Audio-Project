`timescale 1ns / 1ps

// Eight intersecting half planes give a continuous polygon even when the
// audio waveform moves each facet independently.
module particle_shape (
    input logic [9:0] drawX, drawY,
    input logic [7:0] amplitude, bass, treble, beat,
    input logic signed [6:0] wave [0:7],
    output logic [11:0] color
);
    wire signed [11:0] x = 12'(drawX) - 12'sd164;
    wire signed [11:0] y = 12'(drawY) - 12'sd96;
    wire signed [11:0] radius = 12'sd15 + 12'(amplitude[7:5]) +
                                                     12'(bass[7:5]) + 12'(beat[7:6]);
    wire signed [11:0] diagonal = radius + (radius >>> 1);
    wire signed [11:0] facet [0:7];
    assign facet[0] = x - radius - (12'(wave[0]) >>> 4);
    assign facet[1] = x + y - diagonal - (12'(wave[1]) >>> 3);
    assign facet[2] = y - radius - (12'(wave[2]) >>> 4);
    assign facet[3] = y - x - diagonal - (12'(wave[3]) >>> 3);
    assign facet[4] = -x - radius - (12'(wave[4]) >>> 4);
    assign facet[5] = -x - y - diagonal - (12'(wave[5]) >>> 3);
    assign facet[6] = -y - radius - (12'(wave[6]) >>> 4);
    assign facet[7] = x - y - diagonal - (12'(wave[7]) >>> 3);

    function automatic logic signed [11:0] greater(
        input logic signed [11:0] a, b
    );
        return a >= b ? a : b;
    endfunction
    wire signed [11:0] edge_distance = greater(
        greater(greater(facet[0], facet[1]), greater(facet[2], facet[3])),
        greater(greater(facet[4], facet[5]), greater(facet[6], facet[7])));
    wire [3:0] rim_red = 4'd7 + {1'b0,bass[7:5]};
    wire [3:0] rim_green = 4'd6 + {1'b0,treble[7:5]};
    wire signed [11:0] shading = x + y;
    always_comb begin
        color = 12'h000;
        if (edge_distance <= -12'sd5)
            color = shading < 0 ? 12'h248 : 12'h125;
        else if (edge_distance <= -12'sd2)
            color = 12'h479;
        else if (edge_distance <= 12'sd1)
            color = {rim_red, rim_green, 4'hf};
        else if (edge_distance <= 12'sd3)
            color = beat[7] ? 12'h76a : 12'h446;
        else if (edge_distance <= 12'sd6)
            color = 12'h213;
    end
endmodule
