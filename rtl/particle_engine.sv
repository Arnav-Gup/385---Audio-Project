`timescale 1ns / 1ps

// Updates one particle per clock during vertical blank. Position is Q10.2
// and all sprite state is stable throughout the visible part of a frame.
module particle_engine (
    input logic clk, reset, frame_start,
    input logic [7:0] amplitude, bass, mid, treble, beat,
    input logic [55:0] contour,
    input logic [9:0] drawX, drawY,
    output wire visible,
    output logic [11:0] color
);
    localparam int COUNT = 32;
    logic [7:0] smooth_amplitude, smooth_bass, smooth_mid, smooth_treble, smooth_beat;
    logic signed [6:0] shape_wave [0:7];
    logic signed [11:0] pos_x [0:COUNT-1], pos_y [0:COUNT-1];
    logic signed [6:0] vel_x [0:COUNT-1], vel_y [0:COUNT-1];
    logic [4:0] life [0:COUNT-1];
    logic [2:0] radius [0:COUNT-1], glint_phase [0:COUNT-1];
    logic [1:0] hue [0:COUNT-1];
    logic [4:0] index_q, spawn_head, spawn_first;
    logic [2:0] spawn_count, spawn_q;
    logic [15:0] noise_q;
    logic [2:0] frame_phase;
    logic updating;
    logic [1:0] dominant, kind;
    wire [4:0] spawn_distance = index_q - spawn_first;
    wire signed [6:0] push_x = 7'(smooth_beat[7:6]);
    wire signed [6:0] push_y = 7'(smooth_beat[7]);
    wire signed [11:0] next_x = pos_x[index_q] + 12'(vel_x[index_q]) +
                               (vel_x[index_q][6] ? -12'(push_x) : 12'(push_x));
    wire signed [11:0] next_y = pos_y[index_q] + 12'(vel_y[index_q]) +
                               (vel_y[index_q][6] ? -12'(push_y) : 12'(push_y));
    wire escaped = next_x < 12'sd100 || next_x >= 12'sd1212 ||
                   next_y < 12'sd220 || next_y >= 12'sd548;
    wire signed [6:0] speed_x = 7'sd3 + 7'(noise_q[6:3]) +
                               (kind == 0 ? 7'(smooth_bass[7:4]) : 7'(smooth_treble[7:6]));
    wire signed [6:0] speed_y = 7'sd2 + 7'(noise_q[9:7]) +
                               (kind == 0 ? 7'(smooth_bass[7:6]) : 7'(smooth_treble[7:7]));
    wire signed [11:0] birth_x = 12'sd30 + 12'(noise_q[14:10]);
    wire signed [11:0] birth_y = 12'sd18 + 12'(noise_q[9:5]);

    function automatic logic signed [9:0] ease(
        input logic signed [9:0] current, goal
    );
        logic signed [9:0] delta;
        delta = goal - current;
        if (delta >= -10'sd3 && delta <= 10'sd3) return goal;
        return current + (delta >>> 2);
    endfunction

    always_comb begin
        if (amplitude < 8) spawn_count = 0;
        else if (beat >= 128 || amplitude >= 160) spawn_count = 4;
        else if (amplitude >= 80) spawn_count = 3;
        else if (amplitude >= 24) spawn_count = 2;
        else spawn_count = 1;

        if (smooth_bass >= smooth_mid && smooth_bass >= smooth_treble) dominant = 0;
        else if (smooth_mid >= smooth_treble) dominant = 1;
        else dominant = 2;
        kind = dominant;
        if (noise_q[15:14] == 2'b00 && smooth_treble >= 8'd12) kind = 2;
        else if (noise_q[15:14] == 2'b01 && smooth_mid >= 8'd12) kind = 1;
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            smooth_amplitude <= 0; smooth_bass <= 0; smooth_mid <= 0;
            smooth_treble <= 0; smooth_beat <= 0;
            updating <= 0; index_q <= 0; spawn_head <= 0; spawn_first <= 0;
            spawn_q <= 0; noise_q <= 16'hace1; frame_phase <= 0;
            for (int i=0; i<COUNT; i++) life[i] <= 0;
            for (int i=0; i<8; i++) shape_wave[i] <= 0;
        end else if (frame_start && !updating) begin
            smooth_amplitude <= 8'(ease(10'(smooth_amplitude), 10'(amplitude)));
            smooth_bass <= 8'(ease(10'(smooth_bass), 10'(bass)));
            smooth_mid <= 8'(ease(10'(smooth_mid), 10'(mid)));
            smooth_treble <= 8'(ease(10'(smooth_treble), 10'(treble)));
            smooth_beat <= beat > smooth_beat ? beat : 8'(ease(10'(smooth_beat), 10'(beat)));
            for (int i=0; i<8; i++)
                shape_wave[i] <= 7'(ease(10'(shape_wave[i]), 10'($signed(contour[i*7 +: 7]))));
            updating <= 1; index_q <= 0; spawn_first <= spawn_head;
            spawn_head <= spawn_head + 5'(spawn_count); spawn_q <= spawn_count;
            frame_phase <= frame_phase + 1'b1;
        end else if (updating) begin
            if (spawn_distance < 5'(spawn_q)) begin
                noise_q <= {noise_q[14:0],noise_q[15]^noise_q[13]^noise_q[12]^noise_q[10]};
                pos_x[index_q] <= 12'sd656 + (noise_q[0] ? birth_x : -birth_x);
                pos_y[index_q] <= 12'sd384 + (noise_q[1] ? birth_y : -birth_y);
                vel_x[index_q] <= noise_q[0] ? speed_x : -speed_x;
                vel_y[index_q] <= noise_q[1] ? speed_y : -speed_y;
                life[index_q] <= 5'd17 + 5'(noise_q[4:2]);
                hue[index_q] <= kind;
                glint_phase[index_q] <= noise_q[13:11];
                radius[index_q] <= kind == 0 ? 3'd3 + 3'(smooth_bass[7:6]) :
                                   kind == 1 ? 3'd2 + 3'(smooth_mid[7]) :
                                               3'd1 + 3'(smooth_treble[7] && noise_q[2]);
            end else if (life[index_q] != 0) begin
                pos_x[index_q] <= next_x;
                pos_y[index_q] <= next_y;
                life[index_q] <= escaped ? 5'd0 : life[index_q] - 1'b1;
            end
            if (&index_q) updating <= 0;
            else index_q <= index_q + 1'b1;
        end
    end

    wire [11:0] shape_color;
    particle_shape shape (
        .drawX(drawX), .drawY(drawY), .amplitude(smooth_amplitude), .bass(smooth_bass),
        .treble(smooth_treble), .beat(smooth_beat), .wave(shape_wave), .color(shape_color)
    );

    wire [11:0] ink [0:COUNT-1];
    for (genvar i=0; i<COUNT; i++) begin : g_sprite
        wire [9:0] dx = drawX - pos_x[i][11:2];
        wire [9:0] dy = drawY - pos_y[i][11:2];
        // Radii and halos fit in [-8,7]. Test the upper bits before narrowing.
        wire close_x = dx[9:3] == 0 || (&dx[9:3]);
        wire close_y = dy[9:3] == 0 || (&dy[9:3]);
        wire [3:0] ax = dx[9] ? -dx[3:0] : dx[3:0];
        wire [3:0] ay = dy[9] ? -dy[3:0] : dy[3:0];
        wire [4:0] distance = ax >= ay ? 5'(ax) + (5'(ay)>>1) : 5'(ay) + (5'(ax)>>1);
        wire [4:0] body = life[i] < 5 ? 5'd1 : 5'(radius[i]);
        wire twinkle = hue[i] == 2 && smooth_treble >= 8'd16 &&
                       (frame_phase + glint_phase[i] == 3'd0);
        wire bright = life[i] >= 12 || twinkle ||
                      (life[i] >= 5 && (smooth_amplitude[7] || smooth_beat[7]));
        wire [11:0] solid = hue[i] == 0 ? (bright ? 12'hc8f : 12'h758) :
                             hue[i] == 1 ? (bright ? 12'h6ef : 12'h368) :
                                           (bright ? 12'hfac : 12'h845);
        wire [11:0] halo = hue[i] == 0 ? 12'h324 : hue[i] == 1 ? 12'h134 : 12'h412;
        assign ink[i] = (life[i] == 0 || !close_x || !close_y) ? 12'h000 :
                        distance <= body ? solid :
                        distance <= body + 5'd2 && life[i] >= 5 ? halo : 12'h000;
    end
    wire [11:0] particle_color;
    for (genvar bit_index=0; bit_index<12; bit_index++) begin : g_blend
        wire [COUNT-1:0] channel;
        for (genvar i=0; i<COUNT; i++) assign channel[i] = ink[i][bit_index];
        assign particle_color[bit_index] = |channel;
    end
    assign visible = drawX >= 24 && drawX < 304 && drawY >= 54 && drawY < 138 &&
                     (|color);
    always_comb color = shape_color | particle_color;
endmodule
