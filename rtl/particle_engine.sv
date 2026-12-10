`timescale 1ns / 1ps

// Updates 24 particles in the first 24 clocks of vertical blank. During
// active video, the raster reads stable positions directly without a buffer.
module particle_engine (
    input logic pixel_clk, reset, frame_start,
    input logic [15:0] peak_level,
    input logic [1:0] dominant_band,
    input logic [9:0] drawX, drawY,
    output wire particle_on,
    output logic [11:0] particle_color
);
    localparam int PARTICLES = 24;
    localparam int X_MIN = 24, X_MAX = 304;
    localparam int Y_MIN = 82, Y_MAX = 172;
    localparam logic signed [11:0] ORIGIN_X = 12'sd656, ORIGIN_Y = 12'sd488;

    // Q10.2 position and quarter-pixel velocity. Life is in video frames.
    logic signed [11:0] position_x [0:PARTICLES-1], position_y [0:PARTICLES-1];
    logic signed [6:0] velocity_x [0:PARTICLES-1], velocity_y [0:PARTICLES-1];
    logic [4:0] life [0:PARTICLES-1];
    logic [1:0] hue [0:PARTICLES-1], size_code [0:PARTICLES-1];
    logic [15:0] random_q;
    logic updating;
    logic [4:0] index_q, spawn_head, spawn_first;
    logic [2:0] emissions, emissions_q;
    logic [1:0] band_q;

    wire [5:0] spawn_after = {1'b0,spawn_head} + 6'(emissions);
    wire [5:0] spawn_distance = (index_q >= spawn_first) ?
        6'(index_q) - 6'(spawn_first) : 6'(PARTICLES) + 6'(index_q) - 6'(spawn_first);
    wire signed [11:0] next_x = position_x[index_q] + 12'(velocity_x[index_q]);
    wire signed [11:0] next_y = position_y[index_q] + 12'(velocity_y[index_q]);
    wire outside = next_x < 12'(X_MIN << 2) || next_x >= 12'(X_MAX << 2) ||
                   next_y < 12'(Y_MIN << 2) || next_y >= 12'(Y_MAX << 2);
    wire signed [6:0] speed_x = 7'sd5 + 7'(random_q[9:6]) + (7'(emissions_q) <<< 2);
    wire signed [6:0] speed_y = 7'sd2 + 7'(random_q[12:10]) + 7'(emissions_q);

    always_comb begin
        if (peak_level >= 4096) emissions = 4;
        else if (peak_level >= 1024) emissions = 3;
        else if (peak_level >= 256) emissions = 2;
        else if (peak_level >= 64) emissions = 1;
        else emissions = 0;
    end

    always_ff @(posedge pixel_clk) begin
        if (reset) begin
            random_q <= 16'hace1;
            updating <= 0;
            index_q <= 0;
            spawn_head <= 0;
            spawn_first <= 0;
            emissions_q <= 0;
            band_q <= 0;
            for (int i = 0; i < PARTICLES; i++) life[i] <= 0;
        end else if (frame_start) begin
            updating <= 1;
            index_q <= 0;
            spawn_first <= spawn_head;
            spawn_head <= spawn_after >= 6'(PARTICLES) ? 5'(spawn_after - 6'(PARTICLES)) : 5'(spawn_after);
            emissions_q <= emissions;
            band_q <= dominant_band;
        end else if (updating) begin
            if (spawn_distance < 6'(emissions_q)) begin
                random_q <= {random_q[14:0], random_q[15] ^ random_q[13] ^ random_q[12] ^ random_q[10]};
                position_x[index_q] <= ORIGIN_X - 12'sd32 + $signed({1'b0, random_q[8:4], 1'b0});
                position_y[index_q] <= ORIGIN_Y - 12'sd16 + $signed({1'b0, random_q[12:8]});
                velocity_x[index_q] <= random_q[0] ? speed_x : -speed_x;
                velocity_y[index_q] <= random_q[1] ? speed_y : -speed_y;
                life[index_q] <= 5'd13 + 5'(random_q[5:3]);
                hue[index_q] <= band_q;
                size_code[index_q] <= emissions_q >= 3 ? {1'b1,random_q[2]} : {1'b0,random_q[2]};
            end else if (life[index_q] != 0) begin
                position_x[index_q] <= next_x;
                position_y[index_q] <= next_y;
                life[index_q] <= outside ? 5'd0 : life[index_q] - 1'b1;
            end

            if (index_q == 5'(PARTICLES-1)) updating <= 0;
            else index_q <= index_q + 1'b1;
        end
    end

    // Compare each sprite in parallel. Combine overlapping sprite colors
    // before the compositor gives precedence to waveform and text pixels.
    wire [PARTICLES-1:0] covering;
    wire [11:0] ink [0:PARTICLES-1];
    wire in_panel = drawX >= X_MIN && drawX < X_MAX && drawY >= Y_MIN && drawY < Y_MAX;
    for (genvar i = 0; i < PARTICLES; i++) begin : g_sprite
        wire [9:0] x = position_x[i][11:2];
        wire [9:0] y = position_y[i][11:2];
        wire [9:0] delta_x = drawX - x, delta_y = drawY - y;
        // Only signed offsets in [-8,7] can hit a sprite of radius at most four.
        wire near_x = (delta_x[9:3] == 0) || (&delta_x[9:3]);
        wire near_y = (delta_y[9:3] == 0) || (&delta_y[9:3]);
        wire [3:0] dx = delta_x[9] ? -delta_x[3:0] : delta_x[3:0];
        wire [3:0] dy = delta_y[9] ? -delta_y[3:0] : delta_y[3:0];
        wire [2:0] radius = life[i] > 5 ? 3'd1 + 3'(size_code[i]) : 3'd1;
        wire [4:0] distance = dx >= dy ? 5'(dx) + (5'(dy) >> 1) : 5'(dy) + (5'(dx) >> 1);
        wire bright = life[i] > 9;
        wire [11:0] dot_color = hue[i] == 0 ? (bright ? 12'hb8f : 12'h658) :
                                hue[i] == 1 ? (bright ? 12'h6ef : 12'h378) :
                                              (bright ? 12'hf8c : 12'h745);
        assign covering[i] = life[i] != 0 && near_x && near_y && distance <= 5'(radius);
        assign ink[i] = covering[i] ? dot_color : 12'd0;
    end
    assign particle_on = in_panel && (|covering);
    always_comb begin
        particle_color = '0;
        for (int i = 0; i < PARTICLES; i++)
            particle_color = particle_color | ink[i];
    end
endmodule
