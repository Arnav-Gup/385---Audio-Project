`timescale 1ns / 1ps
module tb_reactive_particles;
    logic clk = 0, pixel_clk = 0;
    always #5 clk = !clk;
    always #20 pixel_clk = !pixel_clk;
    logic reset = 1, pixel_reset = 1, sample_valid = 0, frame_start = 0;
    logic signed [15:0] pcm16, pcm40;
    wire [7:0] amp16, bass16, mid16, treble16, beat16;
    wire [7:0] amp40, bass40, mid40, treble40, beat40;
    wire [55:0] contour16, contour40;
    logic [7:0] level = 0, low = 0, middle = 0, high = 0, onset = 0;
    logic [55:0] shape_samples = 0;
    logic [9:0] x = 164, y = 96;
    wire visible;
    wire [11:0] color;
    bit audio_passed, pixel_passed;

    particle_audio_features audio16 (
        .clk(clk), .reset(reset), .sample_valid(sample_valid), .sample_in(pcm16),
        .amplitude(amp16), .bass(bass16), .mid(mid16), .treble(treble16), .beat(beat16), .contour(contour16)
    );
    particle_audio_features #(.RATE_40K(1)) audio40 (
        .clk(clk), .reset(reset), .sample_valid(sample_valid), .sample_in(pcm40),
        .amplitude(amp40), .bass(bass40), .mid(mid40), .treble(treble40), .beat(beat40), .contour(contour40)
    );
    particle_engine dut (
        .clk(pixel_clk), .reset(pixel_reset), .frame_start(frame_start),
        .amplitude(level), .bass(low), .mid(middle), .treble(high), .beat(onset),
        .contour(shape_samples), .drawX(x), .drawY(y), .visible(visible), .color(color)
    );

    function automatic int strongest(input int low_band, mid_band, high_band);
        if (low_band >= mid_band && low_band >= high_band) return 0;
        if (mid_band >= high_band) return 1;
        return 2;
    endfunction

    task automatic feed_tone(input int freq, input int gain, input int count);
        for (int n=0; n<count; n++) begin
            @(negedge clk);
            pcm16 = 16'($rtoi(gain * $sin(6.283185307179586 * freq * n / 16000.0)));
            pcm40 = 16'($rtoi(gain * $sin(6.283185307179586 * freq * n / 40000.0)));
            sample_valid = 1;
            @(negedge clk); sample_valid = 0;
            repeat (3) @(negedge clk);
        end
        repeat (6) @(negedge clk);
    endtask

    task automatic check_band(input int freq, input int expected);
        @(negedge clk); reset = 1;
        @(negedge clk); reset = 0;
        feed_tone(freq, 2400, 2048);
        if (strongest(bass16,mid16,treble16) != expected ||
            strongest(bass40,mid40,treble40) != expected)
            $fatal(1,"Incorrect dominant band for %0d Hz: %d/%d/%d %d/%d/%d",
                   freq,bass16,mid16,treble16,bass40,mid40,treble40);
        if (!amp16 || !amp40 || !contour16 || !contour40)
            $fatal(1,"No waveform or envelope from PCM");
    endtask

    task automatic frame();
        @(negedge pixel_clk); frame_start = 1;
        @(negedge pixel_clk); frame_start = 0;
        repeat (32) @(negedge pixel_clk);
        if (dut.updating !== 1'b0) $fatal(1,"Missed vertical blank budget");
    endtask

    function automatic int alive();
        int total;
        total = 0;
        for (int i=0; i<32; i++) if (dut.life[i] != 0) total++;
        return total;
    endfunction

    initial begin
        check_band(55,0);
        check_band(650,1);
        check_band(6200,2);
        @(negedge clk); reset = 1;
        @(negedge clk); reset = 0;
        feed_tone(200,0,256);
        if (amp16 || amp40 || beat16 || beat40) $fatal(1,"Silence triggered a beat");
        feed_tone(200,3000,256);
        if (beat16 < 128 || beat40 < 128) $fatal(1,"Onset did not create a pulse");
        feed_tone(200,0,12288);
        if (amp16 || amp40 || beat16 || beat40) $fatal(1,"Envelopes failed to decay");
        audio_passed = 1;
    end

    initial begin
        int quiet_radius, loaded_radius, bass_size, bass_speed, start_x;
        logic [11:0] quiet_color, flat_rim;
        repeat (3) @(negedge pixel_clk); pixel_reset = 0;
        frame();
        if (!visible || alive() != 0) $fatal(1,"Idle geometry or silence emission is wrong");
        quiet_radius = int'(dut.shape.radius);
        x = 195; #1; quiet_color = dut.shape_color;
        level = 240; low = 200; middle = 15; onset = 190;
        frame();
        if (dut.smooth_amplitude == 0 || dut.smooth_amplitude >= level ||
            dut.smooth_beat != onset || alive() != 4) $fatal(1,"Missing smoothing, pulse, or beat emission");
        bass_size = int'(dut.radius[0]);
        bass_speed = dut.vel_x[0][6] ? -int'(dut.vel_x[0]) : int'(dut.vel_x[0]);
        start_x = int'(dut.pos_x[0]);
        repeat (12) frame();
        loaded_radius = int'(dut.shape.radius);
        if (loaded_radius <= quiet_radius+8 || dut.shape_color == quiet_color)
            $fatal(1,"Amplitude and bass did not expand the rendered shape");
        x = 10'(164 + loaded_radius + 2); #1; flat_rim = dut.shape_color;
        shape_samples[6:0] = 7'd63;
        repeat (7) frame();
        if (dut.shape_wave[0] < 7'sd45 || dut.shape_color == flat_rim)
            $fatal(1,"Waveform did not deform the right facet in raster output");
        if (int'(dut.pos_x[0]) == start_x) $fatal(1,"Particle motion missing");
        x = 314; #1;
        if (visible) $fatal(1,"Particle layer leaked outside its viewport");
        level = 0; low = 0; middle = 0; onset = 0; shape_samples = 0;
        repeat (28) frame();
        if (alive() || int'(dut.shape.radius) != quiet_radius)
            $fatal(1,"Particles or pulse did not fade at silence");

        @(negedge pixel_clk); pixel_reset = 1;
        @(negedge pixel_clk); pixel_reset = 0;
        high = 210;
        repeat (8) frame(); // Precharge treble with emission disabled.
        level = 25;
        frame();
        if (dut.hue[0] != 2 || int'(dut.radius[0]) >= bass_size)
            $fatal(1,"Treble did not create a distinct finer particle");
        if ((dut.vel_x[0][6] ? -int'(dut.vel_x[0]) : int'(dut.vel_x[0])) > bass_speed + 3)
            $fatal(1,"Treble motion should stay finer than the comparable bass launch");
        pixel_passed = 1;
    end

    initial begin
        wait(audio_passed && pixel_passed);
        $display("PASS: tb_reactive_particles");
        $finish;
    end
    initial begin #2000000; $fatal(1,"Reactive particles watchdog"); end
endmodule
