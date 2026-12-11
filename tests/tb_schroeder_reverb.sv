`timescale 1ns / 1ps
module tb_schroeder_reverb;
    wire passed_16k, passed_40k;

    reverb_pipeline_test #(.RATE_40K(0)) base (.passed(passed_16k));
    reverb_pipeline_test #(.RATE_40K(1)) ddr (.passed(passed_40k));

    initial begin
        wait (passed_16k && passed_40k);
        $display("PASS: tb_schroeder_reverb");
        $finish;
    end
    initial begin
        #30000000;
        $fatal(1, "Reverb watchdog expired");
    end
endmodule

module reverb_pipeline_test #(parameter bit RATE_40K = 0)(output logic passed = 0);
    logic clk = 0;
    always #5 clk = !clk;
    logic rst = 1, reverb_enable = 0, compress_enable = 0, mute = 0;
    logic enable = 1;
    wire signed [15:0] pcm_out;
    wire pcm_out_valid, busy;
    wire [31:0] deadline_misses;
    logic signed [15:0] injection;
    int launches = 0, capture_launches = 0, longest = 0;

    audio_pipeline #(.DDR_CLIPS(RATE_40K), .MIC_STARTUP_BITS(0)) dut (
        .clk(clk), .rst(rst), .mic_data(1'b0), .mic_clk(), .pwm_out(),
        .enable(enable), .mode(3'd0), .volume(8'd255), .playback_speed(3'd2), .mute(mute),
        .clean_enable(1'b0), .compress_enable(compress_enable), .reverb_enable(reverb_enable),
        .noise_inject_enable(1'b0), .lms_cancel_enable(1'b0),
        .coeff_we(1'b0), .coeff_addr(4'd0), .coeff_data(16'sd0),
        .clip_slot(2'd0), .clip_record_toggle(1'b0), .clip_play_command(1'b0), .clip_delete_command(1'b0),
        .memory_ready(1'b0), .request_ready(1'b0), .response_valid(1'b0),
        .response_error(1'b0), .response_data(64'd0),
        .pcm_out(pcm_out), .pcm_out_valid(pcm_out_valid),
        .fir_busy(busy), .deadline_misses(deadline_misses)
    );
    always @(posedge clk) begin
        if (dut.reverb_mac_valid && dut.reverb_mac_ready) launches <= launches + 1;
        if (dut.capture_request && dut.capture_ready) capture_launches <= capture_launches + 1;
    end

    localparam int DELAYS[0:5] = RATE_40K ? '{1193,1487,1711,2017,197,73} : '{479,593,683,809,79,29};
    localparam int GAIN[0:5] = '{21299,22938,23921,25231,16384,16384};
    int model_ram[0:5][0:2016];
    int index = 0;

    function automatic int limit(input int x);
        if (x > 32767) return 32767;
        if (x < -32768) return -32768;
        return x;
    endfunction
    function automatic int expected(input int x);
        int y, delayed, ap, slot;
        y = 0;
        for (int i=0; i<6; i++) begin
            slot = index % DELAYS[i];
            delayed = model_ram[i][slot];
            if (i < 4) begin
                model_ram[i][slot] = limit((x >>> 2) + (delayed * GAIN[i]) / 32768);
                y += delayed;
            end else begin
                y = limit(y);
                ap = limit(delayed - (y * GAIN[i]) / 32768);
                model_ram[i][slot] = limit(y + (ap * GAIN[i]) / 32768);
                y = ap;
            end
        end
        index++;
        return limit(x - (x >>> 2) + (y >>> 2));
    endfunction

    task automatic check_pcm(input int x, input int wanted, input int jobs);
        int previous;
        previous = launches;
        @(negedge clk);
        injection = 16'(x);
        force dut.live_pcm = injection;
        force dut.live_pcm_valid = 1'b1;
        @(negedge clk);
        force dut.live_pcm_valid = 1'b0;
        for (int clocks=0; clocks<400; clocks++) begin
            @(negedge clk);
            if (pcm_out_valid) begin
                if (clocks+1 > longest) longest = clocks+1;
                if (pcm_out !== 16'(wanted) || launches-previous != jobs)
                    $fatal(1, "rate40=%b n=%d expected=%d got=%d MACs=%d",
                           RATE_40K, index, wanted, $signed(pcm_out), launches-previous);
                return;
            end
        end
        $fatal(1, "Reverb output did not complete within 400 clocks");
    endtask

    task automatic abort_inflight_reverb;
        int clocks;
        // Accept a real reverb MAC request, then disable immediately after its
        // grant. This exercises abort/clear while the sample owns the pipeline.
        @(negedge clk);
        injection = 16'sd19000;
        force dut.live_pcm = injection;
        force dut.live_pcm_valid = 1'b1;
        @(negedge clk);
        force dut.live_pcm_valid = 1'b0;
        clocks = 0;
        while (!(dut.reverb_mac_valid && dut.reverb_mac_ready) && clocks < 300) begin
            @(negedge clk);
            clocks++;
        end
        if (clocks == 300) $fatal(1, "Reverb MAC request was never accepted");
        @(posedge clk); // The request is granted on this edge.
        enable <= 1'b0;
        repeat (8) @(negedge clk);
        if (pcm_out_valid && pcm_out !== 16'sd0)
            $fatal(1, "Disabled in-flight reverb leaked a stale output");
        enable = 1'b1;
        repeat (5) begin
            @(negedge clk);
            if (pcm_out_valid && pcm_out !== 16'sd0)
                $fatal(1, "Re-enable published stale reverb output");
        end
    endtask

    initial begin
        int target, wet_hits;
        foreach (model_ram[i,j]) model_ram[i][j] = 0;
        repeat (3) @(negedge clk);
        rst = 0;
        check_pcm(-32768,-32768,0);
        reverb_enable = 1;
        check_pcm(24000,expected(24000),8);
        wet_hits = 0;
        for (int n=1; n<3*DELAYS[3]; n++) begin
            target = expected(0);
            if (n < DELAYS[0] && target != 0) $fatal(1, "Early reflection");
            if (n == DELAYS[0] && target == 0) $fatal(1, "Missing first reflection");
            if (target != 0) wet_hits++;
            check_pcm(0,target,8);
        end
        if (wet_hits < 12) $fatal(1, "Missing diffuse tail");
        // Exercise both output rails and then clear memory containing audio.
        repeat (80) begin
            check_pcm(-32768,expected(-32768),8);
            check_pcm(32767,expected(32767),8);
        end
        mute = 1;
        check_pcm(25000,0,8);
        mute = 0;
        reverb_enable = 0;
        check_pcm(1234,1234,0);
        reverb_enable = 1;
        repeat (DELAYS[3]+DELAYS[4]+DELAYS[5]+1) check_pcm(0,0,8);
        // With all delay lines silent, compression receives 3/4 of 24000.
        compress_enable = 1;
        target = (18000 * ((10644 * 16384) / 18000)) >>> 14;
        check_pcm(24000,target,8);
        // A disable during an accepted shared-MAC transaction must discard
        // its output and clear the tail before a later fresh sample.
        compress_enable = 0;
        foreach (model_ram[i,j]) model_ram[i][j] = 0;
        index = 0;
        abort_inflight_reverb();
        target = expected(2345);
        check_pcm(2345,target,8);
        if (capture_launches == 0 || deadline_misses != 0)
            $fatal(1, "Capture did not share the MAC or the pipeline dropped PCM");
        $display("Reverb rate40=%b max latency=%d clocks, capture passes=%d", RATE_40K, longest, capture_launches);
        passed = 1;
    end
endmodule
