`timescale 1ns / 1ps
module tb_ddr_clip_library;
    logic clk = 0;
    always #5 clk = ~clk;
    logic reset = 1, memory_ready = 0;
    logic [1:0] selected_slot = 2;
    logic [2:0] playback_speed = 2;
    logic record_toggle = 0, play_command = 0, delete_command = 0;
    logic signed [15:0] live_sample = 0, source_sample;
    logic live_valid = 0, source_valid, source_is_clip, source_clip_start;
    logic recording, playing, library_full;
    logic [2:0] occupied;
    logic [1:0] active_slot;
    logic [16:0] sample_count;
    logic [29:0] slot_durations;
    logic [7:0] active_seconds;
    logic storage_error;
    logic request_valid, request_write, request_ready, response_valid = 0;
    logic response_error = 0, inject_error = 0;
    logic [26:0] request_address;
    logic [63:0] request_data, response_data = 0;

    ddr_clip_library #(.SAMPLE_RATE(8), .CLIP_SECONDS(2)) dut (.*);
    logic [63:0] memory [0:7];
    integer cycle = 0, delay_cycles = 0, writes = 0, reads = 0;
    assign request_ready = (cycle % 3 == 0) && delay_cycles == 0;

    always @(posedge clk) begin
        cycle <= cycle + 1;
        response_valid <= 0;
        response_error <= 0;
        if (!reset && request_valid && request_ready) begin
            if (!memory_ready || request_address[26:24] != 2 ||
                request_address[2:0] != 0 || request_address[23:3] >= 8)
                $fatal(1,"Unexpected DDR address %h",request_address);
            delay_cycles <= 6;
            if (request_write) begin
                memory[request_address[5:3]] <= request_data;
                writes <= writes + 1;
            end else begin
                response_data <= memory[request_address[5:3]];
                reads <= reads + 1;
            end
        end else if (delay_cycles > 0) begin
            delay_cycles <= delay_cycles - 1;
            response_valid <= delay_cycles == 1;
            response_error <= delay_cycles == 1 && inject_error;
        end
    end

    task automatic pulse(input int command);
        @(negedge clk);
        {delete_command, play_command, record_toggle} = 3'(command);
        @(negedge clk);
        {delete_command, play_command, record_toggle} = 0;
    endtask

    task automatic sample(input int value, input int expected,
                          input bit expect_clip = 0, input bit expect_start = 0);
        repeat(16) @(negedge clk);
        live_sample = 16'(value);
        live_valid = 1;
        @(posedge clk); #1;
        if (!source_valid || source_sample != 16'(expected))
            $fatal(1,"Audio source expected %0d got %0d",expected,source_sample);
        if (source_is_clip !== expect_clip || source_clip_start !== expect_start)
            $fatal(1,"Source tag clip=%b start=%b expected clip=%b start=%b",
                source_is_clip,source_clip_start,expect_clip,expect_start);
        @(negedge clk);
        live_valid = 0;
    endtask

    initial begin
        repeat(4) @(negedge clk);
        reset = 0;
        pulse(1);
        sample(10,10);
        if (recording || writes) $fatal(1,"Used DDR before calibration");
        memory_ready = 1;
        pulse(1);
        for (int i = 0; i < 9; i++) sample(-7000+i*1234,-7000+i*1234);
        pulse(1);
        wait (!recording);
        if (writes != 3 || occupied != 3'b100 || sample_count != 9 ||
            slot_durations[29:20] != 1) $fatal(1,"Clip tail or metadata incorrect");
        pulse(2);
        for (int i = 0; i < 9; i++) sample(8000,-7000+i*1234,1'b1,(i==0));
        sample(9000,9000);
        if (playing || reads != 3) $fatal(1,"Playback did not finish at exact clip length");
        playback_speed = 0; pulse(2);
        for (int i = 0; i < 4; i++) sample(9000,-7000+(i/2)*1234,1'b1,(i==0));
        // Change rate while playing. The 2x skip crosses the 64-bit boundary
        // from source index 2 to 4; output must come from the prefetched word.
        playback_speed = 6;
        for (int i = 4; i < 8; i++) sample(9000,-7000+((i==4)?2:(i==5)?4:(i==6)?6:8)*1234,1'b1,1'b0);
        sample(9000,9000);
        if (playing) $fatal(1,"mixed-rate DDR playback did not stop at source length");
        playback_speed = 0; pulse(2);
        sample(9000,-7000,1'b1,1'b1);
        force dut.count = 23'h7fffff; // Full 120s clip at half-speed exceeds this display counter.
        sample(9000,-7000,1'b1,1'b0);
        if (dut.count !== 23'h7fffff) $fatal(1,"DDR playback tick counter wrapped at its maximum");
        release dut.count;
        for (int i = 2; i < 18; i++) sample(9000,-7000+(i/2)*1234,1'b1,1'b0);
        sample(9000,9000);
        if (playing) $fatal(1,"0.50x DDR playback did not stop at source length");
        playback_speed = 6; pulse(2);
        for (int i = 0; i < 5; i++) sample(9000,-7000+(i*2)*1234,1'b1,(i==0));
        sample(9000,9000);
        if (playing) $fatal(1,"2.00x DDR playback did not stop at source length");

        // Stop on the exact edge that a DDR read is accepted. The command
        // also forwards that edge's live PCM; a second P during DRAIN queues
        // a clean replay start after the stale response has been discarded.
        pulse(2);
        wait(request_valid && request_ready);
        @(negedge clk); play_command=1; live_valid=1; live_sample=16'sd9000;
        @(posedge clk); #1;
        if (playing || dut.state !== 3'd4 || !dut.outstanding || !source_valid ||
            source_sample !== 16'sd9000 || source_is_clip || source_clip_start)
            $fatal(1,"DDR stop did not drain the accepted read and publish live PCM");
        @(negedge clk); play_command=0; live_valid=0;
        pulse(2); // Queue restart while the accepted read is still outstanding.
        wait(dut.state == 3'd3);
        sample(9000,-7000,1'b1,1'b1);
        pulse(2);
        if (playing) $fatal(1,"DDR P command did not stop the restarted replay");
        sample(9000,9000,1'b0,1'b0);
        if (source_is_clip || source_clip_start)
            $fatal(1,"DDR stopped playback did not return to the live source");

        pulse(4);
        if (occupied) $fatal(1,"Delete did not clear metadata");
        pulse(1);
        for (int i = 0; i < 16; i++) sample(i,i);
        wait(!recording);
        if (sample_count != 16 || writes != 7 || slot_durations[29:20] != 2 || storage_error)
            $fatal(1,"Recording did not stop at the slot cap");
        pulse(4);
        inject_error = 1;
        pulse(1);
        sample(91,91);
        pulse(1);
        wait (!recording);
        if (!storage_error || occupied) $fatal(1,"Failed DDR write published a clip");
        $display("PASS tb_ddr_clip_library exact PCM, tail, backpressure, capacity and write error");
        $finish;
    end
    initial begin #30000; $fatal(1,"DDR clip timeout"); end
endmodule
