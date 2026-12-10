`timescale 1ns / 1ps
module tb_particle_engine;
    logic audio_clk = 0, pixel_clk = 0;
    always #5 audio_clk = !audio_clk;
    always #20 pixel_clk = !pixel_clk;
    logic audio_reset = 1, pixel_reset = 1, frame_start = 0;
    logic [15:0] peak = 0;
    logic [1:0] band_select = 0, band_16k, band_40k;
    logic [9:0] drawX = 0, drawY = 0;
    wire visible;
    wire [11:0] color;
    logic sample_valid = 0;
    logic signed [15:0] sample_16k, sample_40k;
    bit spectra_passed = 0;

    particle_engine engine (
        .pixel_clk(pixel_clk), .reset(pixel_reset), .frame_start(frame_start),
        .peak_level(peak), .dominant_band(band_select), .drawX(drawX), .drawY(drawY),
        .particle_on(visible), .particle_color(color)
    );
    particle_audio_bands meter_16k (
        .clk(audio_clk), .reset(audio_reset), .sample_in(sample_16k),
        .sample_valid(sample_valid), .dominant_band(band_16k)
    );
    particle_audio_bands #(.RATE_40K(1)) meter_40k (
        .clk(audio_clk), .reset(audio_reset), .sample_in(sample_40k),
        .sample_valid(sample_valid), .dominant_band(band_40k)
    );

    task automatic frame(input int level, input int band);
        @(negedge pixel_clk);
        peak = 16'(level);
        band_select = 2'(band);
        frame_start = 1;
        @(negedge pixel_clk);
        frame_start = 0;
        repeat (24) @(negedge pixel_clk);
        if (engine.updating !== 1'b0) $fatal(1,"Particle update ran past its blanking budget");
    endtask

    function automatic int active_count();
        int count;
        count = 0;
        for (int i = 0; i < 24; i++)
            if (engine.life[i] != 0) count++;
        return count;
    endfunction

    task automatic check_tone(input int rate_hz, input int expected);
        real radians;
        @(negedge audio_clk); audio_reset = 1;
        @(negedge audio_clk); audio_reset = 0;
        radians = 6.283185307179586 * rate_hz;
        for (int i = 0; i < 2048; i++) begin
            @(negedge audio_clk);
            sample_16k = 16'($rtoi(12000.0 * $sin(radians * i / 16000.0)));
            sample_40k = 16'($rtoi(12000.0 * $sin(radians * i / 40000.0)));
            sample_valid = 1;
            @(negedge audio_clk);
            sample_valid = 0;
            repeat (3) @(negedge audio_clk);
        end
        repeat (5) @(negedge audio_clk);
        if (band_16k !== 2'(expected) || band_40k !== 2'(expected))
            $fatal(1,"Tone %d Hz expected band %d, got 16 kHz=%d 40 kHz=%d", rate_hz, expected, band_16k, band_40k);
    endtask

    initial begin
        check_tone(55, 0);
        check_tone(650, 1);
        check_tone(6200, 2);
        spectra_passed = 1;
    end

    initial begin
        logic signed [11:0] start_x, start_y;
        repeat (3) @(negedge pixel_clk);
        pixel_reset = 0;
        frame(0, 0);
        if (active_count() != 0) $fatal(1,"Silence emitted a particle");
        frame(100, 0);
        if (active_count() != 1) $fatal(1,"Low-level emission count is wrong");
        start_x = engine.position_x[0];
        start_y = engine.position_y[0];
        drawX = start_x[11:2]; drawY = start_y[11:2]; #1;
        if (visible !== 1 || color !== 12'hb8f) $fatal(1,"Bass sprite center or palette wrong");
        drawX = 10'd310; #1;
        if (visible !== 0) $fatal(1,"A sprite painted across the panel boundary");

        // Changes to input and scan position alone cannot advance the state.
        peak = 16'd8192;
        band_select = 2;
        repeat (40) @(negedge pixel_clk);
        if (engine.position_x[0] !== start_x || engine.position_y[0] !== start_y || active_count() != 1)
            $fatal(1,"Particle state changed during active video");
        frame(8192, 2);
        if (active_count() != 5 || engine.position_x[0] == start_x ||
            engine.position_y[0] == start_y || engine.hue[1] != 2)
            $fatal(1,"Loud frame failed to move existing sprites or spawn four treble sprites");
        repeat (9) frame(8192, 1);
        if (engine.spawn_head >= 24 || active_count() < 10)
            $fatal(1,"Particle ring did not wrap or maintain a populated pool");
        repeat (25) frame(0, 1);
        if (active_count() != 0) $fatal(1,"Particles did not expire after silence");
        wait(spectra_passed);
        $display("PASS: tb_particle_engine");
        $finish;
    end

    initial begin
        #500000;
        $fatal(1,"Particle engine test watchdog");
    end
endmodule
