`timescale 1ns / 1ps
module tb_audio_clip_library;
    logic clk=0, reset=1;
    always #5 clk=~clk;
    logic [1:0] selected_slot=0;
    logic [2:0] playback_speed=2;
    logic record_toggle=0, play_command=0, delete_command=0;
    logic signed [15:0] live_sample=0;
    logic live_valid=0;
    wire signed [15:0] source_sample;
    wire source_valid;
    wire source_is_clip, source_clip_start;
    wire [2:0] occupied;
    wire recording,playing,library_full;
    wire [1:0] active_slot;
    wire [16:0] sample_count;
    wire [9:0] duration_hundredths;
    wire [29:0] slot_durations;
    audio_clip_library #(.SAMPLE_RATE(40),.CLIP_SECONDS(4)) dut (.*);
    logic full_reset=1, full_record_toggle=0, full_live_valid=0;
    logic signed [15:0] full_live_sample=16'sd1234;
    wire signed [15:0] full_source_sample;
    wire full_source_valid;
    wire full_source_is_clip, full_source_clip_start;
    wire [2:0] full_occupied;
    wire full_recording, full_playing, full_library_full;
    wire [1:0] full_active_slot;
    wire [16:0] full_sample_count;
    wire [9:0] full_duration_hundredths;
    wire [29:0] full_slot_durations;
    audio_clip_library full_clip (
        .clk(clk), .reset(full_reset), .selected_slot(2'd0), .playback_speed(3'd2),
        .record_toggle(full_record_toggle), .play_command(1'b0), .delete_command(1'b0),
        .live_sample(full_live_sample), .live_valid(full_live_valid),
        .source_sample(full_source_sample), .source_valid(full_source_valid),
        .source_is_clip(full_source_is_clip), .source_clip_start(full_source_clip_start),
        .occupied(full_occupied), .recording(full_recording), .playing(full_playing),
        .library_full(full_library_full), .active_slot(full_active_slot),
        .sample_count(full_sample_count), .duration_hundredths(full_duration_hundredths),
        .slot_durations(full_slot_durations)
    );

    integer received=0;
    logic collect=0;
    logic signed [15:0] expected[0:3];
    always @(posedge clk) if (collect && source_valid) begin
        if ($signed(source_sample) !== expected[received])
            $fatal(1,"play sample %0d got %0d expected %0d",received,$signed(source_sample),expected[received]);
        if (source_is_clip !== 1'b1 || source_clip_start !== (received == 0))
            $fatal(1,"BRAM replay source/start tag mismatch at sample %0d",received);
        received <= received+1;
    end
    task automatic command(input integer which);
        @(negedge clk);
        if (which==0) record_toggle=1;
        else if (which==1) play_command=1;
        else delete_command=1;
        @(negedge clk); record_toggle=0; play_command=0; delete_command=0;
    endtask
    task automatic input_tick(input logic signed [15:0] sample);
        @(negedge clk); live_sample=sample; live_valid=1;
        @(negedge clk); live_valid=0;
    endtask

    task automatic check_rate(input logic [2:0] speed_code, input integer expected_outputs, input integer index_step_quarters);
        integer n, source_index;
        begin
            wait (!source_valid && !dut.pending_valid && !dut.decode_valid_q);
            playback_speed = speed_code;
            command(1);
            n = 0;
            while (n < expected_outputs) begin
                input_tick(16'sd0); // The BRAM playback read advances on a source sample tick.
                do begin @(posedge clk); #1; end while (!source_valid);
                source_index = (n * index_step_quarters) / 4;
                if ($signed(source_sample) !== expected[source_index])
                    $fatal(1,"speed %0d output %0d sample %0d expected source %0d value %0d",
                        speed_code,n,$signed(source_sample),source_index,$signed(expected[source_index]));
                if (source_clip_start !== (n == 0))
                    $fatal(1,"speed %0d clip-start pulse repeated/missing at output %0d",speed_code,n);
                n++;
            end
            wait (!playing && !dut.pending_valid && !dut.decode_valid_q);
        end
    endtask

    initial begin
        if (dut.encode_mulaw(16'sd0)!==8'hff) $fatal(1,"mu-law zero code must be FF");
        if (dut.encode_mulaw(16'sd32767)!==8'h80) $fatal(1,"positive full scale code must be 80");
        if (dut.encode_mulaw(-16'sd32768)!==8'h00) $fatal(1,"negative full scale code must be 00");
        begin
            integer last_magnitude, current_magnitude;
            logic signed [15:0] decoded;
            last_magnitude=-1;
            for (integer value=0; value<=32767; value+=257) begin
                decoded=dut.decode_mulaw(dut.encode_mulaw(16'(value)));
                current_magnitude=decoded;
                if (current_magnitude<last_magnitude) $fatal(1,"mu-law magnitude is not monotonic");
                last_magnitude=current_magnitude;
            end
        end
        expected[0]=dut.decode_mulaw(dut.encode_mulaw(16'sd0));
        expected[1]=dut.decode_mulaw(dut.encode_mulaw(16'sd10000));
        expected[2]=dut.decode_mulaw(dut.encode_mulaw(-16'sd10000));
        expected[3]=dut.decode_mulaw(dut.encode_mulaw(16'sd32767));
        repeat(3) @(negedge clk); reset=0;
        command(0);
        if (!recording) $fatal(1,"empty selected slot did not start recording");
        input_tick(0); input_tick(10000); input_tick(-10000); input_tick(32767);
        command(0); // If a valid sample coincides with this edge it is included in count.
        if (recording || !occupied[0] || dut.lengths[0] != 4)
            $fatal(1,"record stop/length/occupied state incorrect");

        command(0); // Existing clip must not be overwritten.
        if (recording || dut.lengths[0] != 4) $fatal(1,"occupied slot was overwritten");
        command(1);
        collect=1;
        repeat(2) @(negedge clk);
        input_tick(0); input_tick(0); input_tick(0); input_tick(0);
        wait(received==4);
        collect=0;
        if (playing) $fatal(1,"playback did not stop at recorded length");

        // Stop while a synchronous read is pending, forwarding the same-edge
        // live input and flushing the decoded clip marker before a restart.
        command(1);
        repeat(2) @(negedge clk);
        input_tick(16'sd0);
        if (!dut.pending_valid) $fatal(1,"test did not reach the pending BRAM read stage");
        @(negedge clk); live_sample=16'sd2222; live_valid=1; play_command=1;
        @(posedge clk); #1;
        if (playing || !source_valid || source_sample !== 16'sd2222 || source_is_clip || source_clip_start)
            $fatal(1,"BRAM stop did not prioritize live PCM over its pending clip sample");
        @(negedge clk); live_valid=0; play_command=0;
        repeat(3) begin
            @(posedge clk); #1;
            if (source_valid && source_is_clip)
                $fatal(1,"stale BRAM decode escaped after stop");
        end

        received=0; collect=1;
        command(1);
        repeat(2) @(negedge clk);
        input_tick(16'sd0); input_tick(16'sd0); input_tick(16'sd0);
        wait(received==1);
        collect=0;
        if (!playing) $fatal(1,"P did not restart BRAM replay from its first sample");
        command(1);
        if (playing || dut.pending_valid || dut.decode_valid_q)
            $fatal(1,"BRAM replay stop/restart left pending clip state");

        check_rate(3'd0,8,2); // 0.50x repeats each source index; start marker must stay one-shot.
        check_rate(3'd1,6,3); // 0.75x fractional stepping.
        check_rate(3'd2,4,4); // 1.00x retains the original sample sequence.
        check_rate(3'd3,4,5); // 1.25x fractional stepping.
        check_rate(3'd4,3,6); // 1.50x fractional stepping.
        check_rate(3'd5,3,7); // 1.75x fractional stepping.
        check_rate(3'd6,2,8); // 2.00x skips every other source index.
        command(2);
        if (occupied[0] || dut.lengths[0] != 0) $fatal(1,"delete did not clear clip metadata");
        selected_slot=1;
        command(0); input_tick(1234); command(0);
        if (!occupied[1] || dut.lengths[1]!=1 || dut.memory[65536]!==dut.encode_mulaw(16'sd1234))
            $fatal(1,"clip slot 1 storage/isolation failed");
        selected_slot=2;
        command(0); input_tick(-2345); command(0);
        if (!occupied[2] || dut.lengths[2]!=1 || dut.memory[131072]!==dut.encode_mulaw(-16'sd2345) ||
            occupied[0] || dut.memory[65536]===dut.memory[131072])
            $fatal(1,"clip slot 2 storage/isolation failed");
        selected_slot=0;
        command(0);
        repeat (159) input_tick(16'sd100);
        command(0);
        if (dut.lengths[0] != 159 || slot_durations[9:0] != 0 || duration_hundredths != 0)
            $fatal(1,"early stop must floor a 159-sample clip to 0.00 seconds");
        command(2);
        command(0);
        repeat (160) input_tick(16'sd100);
        repeat (3) @(negedge clk);
        if (recording || dut.lengths[0] != 160 || slot_durations[9:0] != 1 ||
            duration_hundredths != 1)
            $fatal(1,"160 captured samples must report exactly 0.01 seconds");
        $display("PASS tb_audio_clip_library (encoding, no overwrite, three-slot isolation, replay, delete)");
        repeat (4) @(negedge clk); full_reset=0;
        @(negedge clk); full_record_toggle=1;
        @(negedge clk); full_record_toggle=0;
        full_live_valid=1;
        repeat (64000) @(negedge clk);
        full_live_valid=0;
        repeat (2) @(negedge clk);
        if (full_recording || !full_occupied[0] || full_sample_count!=64000 ||
            full_slot_durations[9:0]!=400 || full_duration_hundredths!=400)
            $fatal(1,"full clip was not exactly 64,000 samples / 4.00 s");
        $display("PASS tb_audio_clip_capacity (64,000 samples, 4.00 s)");
        $finish;
    end
    initial begin #10000000; $fatal(1,"clip library watchdog"); end
endmodule
