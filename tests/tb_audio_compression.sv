`timescale 1ns / 1ps
module tb_audio_compression;
    logic clk = 0;
    always #5 clk = !clk;
    logic rst = 1, enable = 0, compress_enable = 0, coeff_we = 0, mute = 0;
    logic mic_clk;
    logic mic_data = 0;
    always @(negedge mic_clk) mic_data <= !mic_data;
    logic [3:0] coeff_addr = 0;
    logic signed [15:0] coeff_data = 0;
    logic [2:0] mode = 0;
    logic [7:0] volume = 255;
    wire signed [15:0] pcm_in, pcm_out;
    wire pcm_in_valid, pcm_out_valid, fir_busy;
    wire [31:0] deadline_misses;

    audio_pipeline #(.MIC_STARTUP_BITS(0), .DDR_CLIPS(1), .ENABLE_SPEECH_CLEANUP(1)) dut (
        .clk(clk), .rst(rst), .enable(enable), .compress_enable(compress_enable), .reverb_enable(1'b0),
        .mic_clk(mic_clk), .mic_data(mic_data), .pwm_out(),
        .coeff_we(coeff_we), .coeff_addr(coeff_addr), .coeff_data(coeff_data),
        .mode(mode), .volume(volume), .playback_speed(3'd2),
        .noise_inject_enable(1'b0), .lms_cancel_enable(1'b0), .mute(mute), .clean_enable(1'b0),
        .clip_slot(2'd0), .clip_record_toggle(1'b0), .clip_play_command(1'b0),
        .clip_delete_command(1'b0), .memory_ready(1'b0), .request_ready(1'b0),
        .response_valid(1'b0), .response_error(1'b0), .response_data(64'd0),
        .pcm_in(pcm_in), .pcm_in_valid(pcm_in_valid), .pcm_out(pcm_out),
        .pcm_out_valid(pcm_out_valid), .fir_busy(fir_busy), .deadline_misses(deadline_misses)
    );

    logic signed [15:0] injected_pcm;
    int model_envelope = 0;
    int jobs[0:2] = '{0, 0, 0};
    int cycle = 0;
    always @(posedge clk) begin
        cycle <= cycle + 1;
        if (dut.fir.mac.launch_capture) jobs[0] <= jobs[0] + 1;
        if (dut.fir.mac.launch_fir) jobs[1] <= jobs[1] + 1;
        if (dut.fir.mac.launch_gain) jobs[2] <= jobs[2] + 1;
        if (!$onehot0({dut.capture_done, dut.fir.array_done, dut.gain_done, dut.fir.lms_done, dut.fir.spectrum_done}))
            $fatal(1, "Shared result returned to multiple clients");
    end

    function automatic int model(input int pcm, input bit compress, input int gain);
        int peak, level, step_size, compressed;
        peak = (pcm < 0 ? -pcm : pcm) << 11;
        step_size = (model_envelope - peak) >> 11;
        model_envelope = !compress ? 0 :
            (peak >= model_envelope ? peak : model_envelope - (step_size == 0 ? 1 : step_size));
        level = model_envelope >> 11;
        compressed = pcm;
        if (level > 8192)
            compressed = (pcm * ((16384 * (8192 + ((level - 8192) >> 2))) / level)) >>> 14;
        return gain == 255 ? compressed : (compressed * gain) >>> 8;
    endfunction

    task automatic inject(input int pcm, input int expected, input bit change_config = 0);
        int started;
        @(negedge clk);
        started = cycle;
        injected_pcm = 16'(pcm);
        force dut.live_pcm = injected_pcm;
        force dut.live_pcm_valid = 1'b1;
        @(negedge clk);
        force dut.live_pcm_valid = 1'b0;
        wait (fir_busy);
        @(negedge clk);
        if (change_config) begin
            volume = 0;
            mute = 1;
            compress_enable = 0;
            mode = 1;
        end
        @(posedge pcm_out_valid);
        if ($signed(pcm_out) !== expected || cycle - started >= 1250)
            $fatal(1, "PCM %d expected %d got %d after %d clocks",
                   pcm, expected, $signed(pcm_out), cycle - started);
        wait (!fir_busy);
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst = 0;
        coeff_we = 1;
        // Program a one-tap filter with gain 1/2.
        for (int i = 0; i < 16; i++) begin
            coeff_addr = 4'(i);
            coeff_data = i == 0 ? 16'sd16384 : 16'sd0;
            @(negedge clk);
        end
        coeff_we = 0;
        enable = 1;
        // Real 40 kHz PDM-to-PCM path and shared capture FIR.
        repeat (4) @(posedge pcm_out_valid);
        if (jobs[0] != 4*33 || jobs[1] != 4*4 || deadline_misses != 0)
            $fatal(1, "Capture or programmable FIR failed to use their shared slots");

        @(negedge clk);
        inject(32767, 32767);
        compress_enable = 1;
        inject(8192, model(8192, 1, 255));
        inject(32767, model(32767, 1, 255));
        inject(-32768, model(-32768, 1, 255));
        volume = 128;
        inject(4096, model(4096, 1, 128));
        repeat (8) inject(-4096, model(-4096, 1, 128));
        mode = 1;
        inject(30000, model(15000, 1, 128), 1);
        inject(-30000, 0);
        mute = 0;
        volume = 150;
        inject(-30000, model(-15000, 0, 150));
        if (jobs[2] < 20 || deadline_misses != 0)
            $fatal(1, "Gain work missing from the shared array or sample dropped");
        $display("PASS: tb_audio_compression");
        $finish;
    end

    initial begin
        #500000;
        $fatal(1, "Compression test exceeded watchdog");
    end
endmodule
