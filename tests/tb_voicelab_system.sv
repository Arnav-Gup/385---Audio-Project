`timescale 1ns / 1ps
// Integration boundary: real AXI control -> PDM/FIR/PWM -> graphics snapshots.
// Pixel scan is driven by the bench; complete video timing has its own bench.
module tb_voicelab_system;
    logic S_AXI_ACLK = 0, S_AXI_ARESETN = 0;
    always #5 S_AXI_ACLK = ~S_AXI_ACLK;
    logic [11:0] S_AXI_AWADDR = 0, S_AXI_ARADDR = 0;
    logic [2:0] S_AXI_AWPROT = 0, S_AXI_ARPROT = 0;
    logic S_AXI_AWVALID = 0, S_AXI_AWREADY;
    logic [31:0] S_AXI_WDATA = 0, S_AXI_RDATA;
    logic [3:0] S_AXI_WSTRB = 15;
    logic S_AXI_WVALID = 0, S_AXI_WREADY;
    logic [1:0] S_AXI_BRESP, S_AXI_RRESP;
    logic S_AXI_BVALID, S_AXI_BREADY = 0;
    logic S_AXI_ARVALID = 0, S_AXI_ARREADY, S_AXI_RVALID, S_AXI_RREADY = 0;
    wire busy, enable, mute, clean_enable, compress_enable, noise_inject_enable, lms_cancel_enable, reverb_enable, coeff_we;
    wire [31:0] deadline_misses;
    wire [15:0] input_level, output_level;
    wire [2:0] mode, playback_speed;
    wire [7:0] volume;
    wire [3:0] coeff_addr;
    wire signed [15:0] coeff_data;
    wire [1:0] clip_slot;
    wire clip_record_toggle, clip_play_command, clip_delete_command;
    logic [2:0] clip_occupied=0;
    logic clip_recording=0, clip_playing=0, clip_library_full=0;
    logic [1:0] clip_active_slot=0;
    logic [16:0] clip_sample_count=0;
    logic [9:0] clip_duration_hundredths=0;
    logic [29:0] clip_durations=0;
    audio_axi controls (.*);

    logic mic_data = 0;
    wire mic_clk, pwm_out, pcm_in_valid, pcm_out_valid, overrun;
    wire signed [15:0] pcm_in, pcm_out;
    audio_pipeline #(.MIC_STARTUP_BITS(0), .ENABLE_SPECTRUM(1)) audio (
        .clk(S_AXI_ACLK), .rst(!S_AXI_ARESETN), .mic_data(mic_data),
        .mic_clk(mic_clk), .pwm_out(pwm_out), .enable(enable), .mute(mute), .clean_enable(clean_enable), .compress_enable(compress_enable),
        .noise_inject_enable(noise_inject_enable), .lms_cancel_enable(lms_cancel_enable), .reverb_enable(reverb_enable),
        .mode(mode), .volume(volume), .playback_speed(playback_speed), .coeff_we(coeff_we),
        .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .clip_slot(clip_slot), .clip_record_toggle(1'b0), .clip_play_command(1'b0),
        .clip_delete_command(1'b0), .clip_occupied(), .clip_recording(),
        .clip_playing(), .clip_library_full(), .clip_active_slot(), .clip_sample_count(),
        .clip_duration_hundredths(), .clip_durations(),
        .memory_ready(1'b0), .request_valid(), .request_write(), .request_address(), .request_data(),
        .request_ready(1'b0), .response_valid(1'b0),
        .response_error(1'b0), .response_data(64'd0),
        .pcm_in(pcm_in), .pcm_out(pcm_out), .pcm_in_valid(pcm_in_valid),
        .pcm_out_valid(pcm_out_valid), .fir_busy(busy),
        .deadline_misses(deadline_misses), .overrun(overrun)
    );
    audio_level raw_level (.clk(S_AXI_ACLK), .reset(!S_AXI_ARESETN),
        .sample_in(pcm_in), .sample_valid(pcm_in_valid), .level(input_level));
    audio_level processed_level (.clk(S_AXI_ACLK), .reset(!S_AXI_ARESETN),
        .sample_in(pcm_out), .sample_valid(pcm_out_valid), .level(output_level));

    logic pixel_clk = 0;
    always #20 pixel_clk = ~pixel_clk;
    logic [9:0] scanX = 0, scanY = 0;
    wire [3:0] red, green, blue;
    wire hsync, vsync, vde;
    graphics_top graphics (
        .audio_clk(S_AXI_ACLK), .audio_reset(!S_AXI_ARESETN),
        .pcm_in(pcm_in), .pcm_out(pcm_out),
        .pcm_in_valid(pcm_in_valid), .pcm_out_valid(pcm_out_valid),
        .mode(mode), .volume(volume), .playback_speed(playback_speed), .enable(enable), .mute(mute), .clean_enable(clean_enable),
        .noise_inject_enable(noise_inject_enable), .lms_cancel_enable(lms_cancel_enable),
        .compress_enable(compress_enable), .reverb_enable(reverb_enable),
        .debug_source(1'b0), .input_level(input_level), .output_level(output_level),
        .clip_slot(clip_slot), .clip_active_slot(clip_active_slot), .clip_occupied(clip_occupied),
        .clip_recording(clip_recording), .clip_playing(clip_playing),
        .clip_library_full(clip_library_full), .clip_durations(clip_durations),
        .pixel_clk(pixel_clk), .pixel_reset(!S_AXI_ARESETN),
        .scanX(scanX), .scanY(scanY), .scan_hsync(1'b1),
        .scan_vsync(1'b1), .scan_vde(scanY < 480),
        .red(red), .green(green), .blue(blue), .hsync(hsync), .vsync(vsync), .vde(vde)
    );

    int mic_bits = 0;
    always @(negedge mic_clk) begin : microphone_model
        int n, density;
        if (S_AXI_ARESETN) begin
            n = mic_bits++;
            density = 25 + ((n / 125) % 32) * 2;
            #50; mic_data = ((n % 125) < density);
        end
    end
    always @(posedge mic_clk) begin #5; mic_data = 1'bz; end

    task automatic write_reg(input [11:0] addr, input [31:0] data,
                             input [1:0] response = 0);
        @(negedge S_AXI_ACLK);
        S_AXI_AWADDR = addr; S_AXI_WDATA = data;
        S_AXI_AWVALID = 1; S_AXI_WVALID = 1;
        fork
            begin
                do @(posedge S_AXI_ACLK); while (!S_AXI_AWREADY);
                @(negedge S_AXI_ACLK); S_AXI_AWVALID = 0;
            end
            begin
                do @(posedge S_AXI_ACLK); while (!S_AXI_WREADY);
                @(negedge S_AXI_ACLK); S_AXI_WVALID = 0;
            end
        join
        wait (S_AXI_BVALID);
        if (S_AXI_BRESP !== response) $fatal(1, "AXI write failed: %h", addr);
        @(negedge S_AXI_ACLK); S_AXI_BREADY = 1;
        @(negedge S_AXI_ACLK); S_AXI_BREADY = 0;
    endtask

    int history [0:15];
    int accepted = 0, checked = 0;
    int expected, selected;
    int spectrum_windows = 0;
    always @(posedge S_AXI_ACLK)
        if (S_AXI_ARESETN && audio.fir.g_spectrum.bin_valid)
            spectrum_windows++;
    longint signed mac, scaled;
    bit pending = 0;
    // Independent signed arithmetic, using actual microphone PCM as the input.
    always @(posedge S_AXI_ACLK) begin
        if (S_AXI_ARESETN && pcm_in_valid && enable) begin
            if (busy || pending) $fatal(1, "Audio missed its sample deadline");
            for (int k = 15; k > 0; k--) history[k] = history[k-1];
            history[0] = $signed(pcm_in);
            mac = 0;
            for (int k = 0; k < 16; k++)
                mac += longint'(history[k]) * ((k == 0) ? 30720 : -2048);
            scaled = mac >>> 15;
            selected = (scaled > 32767) ? 32767 : ((scaled < -32768) ? -32768 : int'(scaled));
            if (mode == 0) selected = $signed(pcm_in);
            expected = mute ? 0 : ((volume == 255) ? selected : ((selected * int'(volume)) >>> 8));
            pending = 1;
            accepted++;
        end
        #1;
        if (S_AXI_ARESETN && pcm_out_valid && enable) begin
            if (!pending || $signed(pcm_out) != expected)
                $fatal(1, "System PCM %0d got %0d expected %0d", checked, $signed(pcm_out), expected);
            pending = 0;
            checked++;
        end
    end

    int raw_pixels = 0, processed_pixels = 0;
    initial begin
        foreach (history[k]) history[k] = 0;
        repeat (8) @(negedge S_AXI_ACLK);
        S_AXI_ARESETN = 1;
        for (int k = 0; k < 16; k++)
            write_reg(12'h040 + 4*k, (k == 0) ? 30720 : 16'hf800);
        write_reg('h8, 255);
        write_reg('h0, 5); // Enable while retaining Clean; cleanup is default-off in this boundary bench.
        write_reg('h40, 1, 2); // Live coefficient write must be rejected.
        wait (accepted == 8 && busy);
        write_reg('h4, 1); // Change mode while a sample is in flight.
        wait (checked >= 20); write_reg('h8, 128);
        wait (checked >= 30); write_reg('h0, 7);
        wait (checked >= 40); write_reg('h0, 5);
        write_reg('h8, 255);
        wait (checked >= 300);
        @(negedge pixel_clk); scanY = 480;
        repeat (4) @(negedge pixel_clk);
        scanY = 0;
        repeat (4) @(negedge pixel_clk);
        if (!graphics.input_valid || !graphics.output_valid)
            $fatal(1, "Real PCM taps did not publish both waveform snapshots");
        if (graphics.frame_metadata[88] !== 1'b1)
            $fatal(1, "AXI Clean control did not reach the coherent HDMI snapshot");
        if (spectrum_windows < 2)
            $fatal(1, "Spectrum did not produce two windows at the board PCM cadence");
        if (input_level == 0 || output_level == 0 || deadline_misses != 0)
            $fatal(1, "Level/deadline integration failed");
        for (int y = 283; y < 370; y++) begin
            for (int x = 48; x < 592; x++) begin
                @(negedge pixel_clk); scanX = x; scanY = y;
                @(posedge pixel_clk); #1;
                if ({red,green,blue} == 12'h5af && x < 304) raw_pixels++;
                if ({red,green,blue} == 12'h3da && x >= 336) processed_pixels++;
            end
        end
        if (raw_pixels < 500 || processed_pixels < 500)
            $fatal(1, "Missing rendered live traces: %0d/%0d", raw_pixels, processed_pixels);
        $display("PASS tb_voicelab_system: %0d PCM results, %0d/%0d waveform pixels, %0d spectrum windows", checked, raw_pixels, processed_pixels, spectrum_windows);
        $finish;
    end
    initial begin #30000000; $fatal(1, "System integration watchdog"); end
endmodule
