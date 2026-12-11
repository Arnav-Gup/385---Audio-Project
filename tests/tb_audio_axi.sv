`timescale 1ns / 1ps
module tb_audio_axi;
logic S_AXI_ACLK, S_AXI_ARESETN;
logic [11:0] S_AXI_AWADDR;
logic [2:0] S_AXI_AWPROT;
logic S_AXI_AWVALID;
logic S_AXI_AWREADY;
logic [31:0] S_AXI_WDATA;
logic [3:0] S_AXI_WSTRB;
logic S_AXI_WVALID;
logic S_AXI_WREADY;
logic [1:0] S_AXI_BRESP;
logic S_AXI_BVALID;
logic S_AXI_BREADY;
logic [11:0] S_AXI_ARADDR;
logic [2:0] S_AXI_ARPROT;
logic S_AXI_ARVALID;
logic S_AXI_ARREADY;
logic [31:0] S_AXI_RDATA;
logic [1:0] S_AXI_RRESP;
logic S_AXI_RVALID;
logic S_AXI_RREADY;
logic busy;
logic [31:0] deadline_misses;
logic [15:0] input_level, output_level;
logic enable, mute, clean_enable, compress_enable, noise_inject_enable, lms_cancel_enable, reverb_enable;
logic [2:0] mode;
logic [2:0] playback_speed;
logic [7:0] volume;
logic coeff_we;
logic [3:0] coeff_addr;
logic signed [15:0] coeff_data;
logic [1:0] clip_slot;
logic clip_record_toggle, clip_play_command, clip_delete_command;
logic [2:0] clip_occupied=0;
logic clip_recording=0, clip_playing=0, clip_library_full=0;
logic [1:0] clip_active_slot=0;
logic [16:0] clip_sample_count=0;
logic [9:0] clip_duration_hundredths=0;
logic [29:0] clip_durations=0;
wire [31:0] non_ddr_control_read;
wire non_ddr_enable, non_ddr_mute, non_ddr_clean, non_ddr_compress, non_ddr_noise, non_ddr_lms, non_ddr_reverb;
wire [2:0] non_ddr_mode, non_ddr_playback_speed;
wire [1:0] non_ddr_clip_slot;
wire [7:0] non_ddr_volume;
wire non_ddr_coeff_we, non_ddr_record, non_ddr_play, non_ddr_delete;
wire [3:0] non_ddr_coeff_addr;
wire signed [15:0] non_ddr_coeff_data;
    audio_axi #(.DDR_CLIPS(1)) dut (.*);
    audio_regs #(.DDR_CLIPS(0)) non_ddr_regs (
        .clk(S_AXI_ACLK), .reset(!S_AXI_ARESETN), .wr_en(dut.slv_reg_wren),
        .wr_addr(dut.axi_awaddr), .wr_data(dut.axi_wdata), .wr_strb(dut.axi_wstrb),
        .wr_error(), .rd_addr(S_AXI_ARADDR), .rd_data(non_ddr_control_read),
        .busy(busy), .deadline_misses(deadline_misses), .input_level(input_level), .output_level(output_level),
        .enable(non_ddr_enable), .mute(non_ddr_mute), .clean_enable(non_ddr_clean),
        .compress_enable(non_ddr_compress),
        .noise_inject_enable(non_ddr_noise), .lms_cancel_enable(non_ddr_lms),
        .reverb_enable(non_ddr_reverb),
        .mode(non_ddr_mode), .volume(non_ddr_volume), .playback_speed(non_ddr_playback_speed), .coeff_we(non_ddr_coeff_we),
        .coeff_addr(non_ddr_coeff_addr), .coeff_data(non_ddr_coeff_data), .clip_slot(non_ddr_clip_slot),
        .clip_record_toggle(non_ddr_record), .clip_play_command(non_ddr_play),
        .clip_delete_command(non_ddr_delete),
        .clip_occupied(clip_occupied), .clip_recording(clip_recording), .clip_playing(clip_playing),
        .clip_library_full(clip_library_full), .clip_active_slot(clip_active_slot),
        .clip_sample_count(clip_sample_count), .clip_duration_hundredths(clip_duration_hundredths),
        .clip_durations(clip_durations)
    );
    initial S_AXI_ACLK = 0;
    always #5 S_AXI_ACLK = !S_AXI_ACLK;
    integer coeff_pulses=0;
    always @(posedge S_AXI_ACLK) if (coeff_we) coeff_pulses <= coeff_pulses+1;
    integer clip_records=0, clip_plays=0, clip_deletes=0;
    always @(posedge S_AXI_ACLK) begin
        if (clip_record_toggle) clip_records <= clip_records+1;
        if (clip_play_command) clip_plays <= clip_plays+1;
        if (clip_delete_command) clip_deletes <= clip_deletes+1;
    end
    task automatic aw(input [11:0] addr, input integer delay_cycles);
        repeat(delay_cycles) @(negedge S_AXI_ACLK);
        S_AXI_AWADDR=addr; S_AXI_AWVALID=1;
        do @(posedge S_AXI_ACLK); while (!S_AXI_AWREADY);
        @(negedge S_AXI_ACLK); S_AXI_AWVALID=0;
    endtask
    task automatic wd(input [31:0] data, input [3:0] strb, input integer delay_cycles);
        repeat(delay_cycles) @(negedge S_AXI_ACLK);
        S_AXI_WDATA=data; S_AXI_WSTRB=strb; S_AXI_WVALID=1;
        do @(posedge S_AXI_ACLK); while (!S_AXI_WREADY);
        @(negedge S_AXI_ACLK); S_AXI_WVALID=0;
    endtask
    task automatic write_reg(input [11:0] addr,input [31:0] data,input [3:0] strb,
                             input integer ad,input integer dd,input [1:0] response);
        @(negedge S_AXI_ACLK);
        fork aw(addr,ad); wd(data,strb,dd); join
        wait(S_AXI_BVALID);
        repeat(4) begin
            @(negedge S_AXI_ACLK);
            if (!S_AXI_BVALID || S_AXI_BRESP !== response) $fatal(1,"B response failed addr=%h",addr);
            if (S_AXI_AWREADY || S_AXI_WREADY) $fatal(1,"Accepted extra write under B stall");
        end
        S_AXI_BREADY=1;
        @(negedge S_AXI_ACLK); S_AXI_BREADY=0;
    endtask
    task automatic read_reg(input [11:0] addr,input [31:0] expected);
        @(negedge S_AXI_ACLK); S_AXI_ARADDR=addr; S_AXI_ARVALID=1;
        do @(posedge S_AXI_ACLK); while(!S_AXI_ARREADY);
        @(negedge S_AXI_ACLK); S_AXI_ARVALID=0;
        wait(S_AXI_RVALID);
        repeat(4) begin
            @(negedge S_AXI_ACLK);
            if (!S_AXI_RVALID || S_AXI_RDATA !== expected) $fatal(1,"Read %h got %h expected %h",addr,S_AXI_RDATA,expected);
            if(S_AXI_ARREADY) $fatal(1,"Accepted extra read under R stall");
        end
        S_AXI_RREADY=1;
        @(negedge S_AXI_ACLK); S_AXI_RREADY=0;
    endtask
    initial begin
        S_AXI_ARESETN=0; S_AXI_AWADDR=0; S_AXI_AWPROT=0; S_AXI_AWVALID=0;
        S_AXI_WDATA=0; S_AXI_WSTRB=0; S_AXI_WVALID=0; S_AXI_BREADY=0;
        S_AXI_ARADDR=0; S_AXI_ARPROT=0; S_AXI_ARVALID=0; S_AXI_RREADY=0;
        busy=0; deadline_misses=0; input_level=16'h8000; output_level=123;
        repeat(4) @(negedge S_AXI_ACLK); S_AXI_ARESETN=1;
        write_reg('h0,'h24,1,0,0,0); read_reg('h0,'h24);
        if (!compress_enable || !clean_enable) $fatal(1,"Compression and Clean CONTROL bits must coexist");
        write_reg('h0,0,1,0,0,0);
        if (compress_enable) $fatal(1,"Compression CONTROL bit did not clear");
        read_reg('h0,0); read_reg('h8,64); read_reg('h40,'h800); read_reg('h7c,'h800);
        write_reg('h0,'h18,1,0,0,0); read_reg('h0,'h18);
        if (!noise_inject_enable || !lms_cancel_enable) $fatal(1,"DDR demo control bits were not set");
        write_reg('h0,'h40,1,0,0,0); read_reg('h0,'h40);
        if (!reverb_enable || !non_ddr_reverb || non_ddr_control_read != 'h40)
            $fatal(1,"Reverb CONTROL bit must be independently available in both targets");
        if (non_ddr_noise || non_ddr_lms || non_ddr_control_read != 'h40)
            $fatal(1,"16 kHz register variant must mask the DDR-only demo bits");
        write_reg('h0,'h08,1,0,0,0); read_reg('h0,'h08);
        if (!noise_inject_enable || lms_cancel_enable) $fatal(1,"Noise toggle did not remain independent");
        write_reg('h0,'h10,1,0,0,0); read_reg('h0,'h10);
        if (noise_inject_enable || !lms_cancel_enable) $fatal(1,"LMS toggle did not remain independent");
        write_reg('h0,0,1,0,0,0); read_reg('h0,0);
        write_reg('h0,4,1,0,0,0); read_reg('h0,4);
        write_reg('h0,4,1,0,0,0); read_reg('h0,4);
        write_reg('h8,200,1,0,5,0); read_reg('h8,200); // AW first
        write_reg('h4,1,1,6,0,0); read_reg('h4,1); // W first
        write_reg('h4,2,1,0,0,0); read_reg('h4,2); // Robot mode
        write_reg('h4,4,1,0,0,0); read_reg('h4,4); // Echo bit is independent
        write_reg('h4,7,1,0,0,0); read_reg('h4,7); // All three effects may stack
        write_reg('h4,'hffff0003,1,0,0,0); read_reg('h4,3); // Reserved upper bits ignored
        write_reg('h8,'hffff0000,12,0,0,0); read_reg('h8,200);
        write_reg('h40,'h000080ff,3,0,0,0); read_reg('h40,'h80ff);
        write_reg('h40,'h00001200,2,0,0,0); read_reg('h40,'h12ff);
        write_reg('h7c,'h0000f800,3,3,0,0); read_reg('h7c,'hf800);
        if(coeff_pulses != 3) $fatal(1,"Wrong coefficient pulse count");
        busy=1; write_reg('h40,1,3,0,0,2); busy=0; read_reg('h40,'h12ff);
        write_reg('h0,5,1,0,0,0);
        read_reg('h0,5); // CONTROL exposes enable and Clean together.
        write_reg('h40,1,3,0,0,2); read_reg('h40,'h12ff);
        write_reg('h1c,1,15,0,0,2); read_reg('h1c,'h8000);
        clip_occupied=3'b101; clip_recording=1; clip_playing=1; clip_library_full=1;
        clip_active_slot=2; clip_sample_count=17'h1234;
        read_reg('h28,{1'b1,7'd0,16'h1234,1'b1,1'b1,1'b1,2'd2,3'b101});
        clip_durations={10'd400,10'd184,10'd0};
        read_reg('h38,{2'd0,10'd400,10'd184,10'd0});
        write_reg('h10,2,1,0,0,0); read_reg('h34,2);
        read_reg('h14,2); write_reg('h14,0,1,0,0,0); read_reg('h14,0);
        write_reg('h14,6,1,0,0,0); read_reg('h14,6);
        write_reg('h14,7,1,0,0,2); read_reg('h14,6);
        write_reg('h14,2,1,0,0,0); read_reg('h14,2);
        write_reg('h0c,1,1,0,0,0);
        write_reg('h0c,2,1,0,0,0);
        write_reg('h0c,4,1,0,0,0);
        if (clip_records!=1 || clip_plays!=1 || clip_deletes!=1) $fatal(1,"Clip command pulses missing");
        clip_playing=1;
        write_reg('h0c,2,1,0,0,0);
        if (clip_plays!=2) $fatal(1,"AXI PLAY command did not pulse while status indicated active playback (stop)");
        clip_playing=0;
        write_reg('h0c,3,1,0,0,2);
        if (clip_records!=1 || clip_plays!=2 || clip_deletes!=1) $fatal(1,"Conflicting clip commands were not rejected");
        write_reg('h108,1,15,0,0,2); read_reg('h8,200); read_reg('h108,0);
        write_reg('h9,1,15,0,0,2); read_reg('h8,200);
        write_reg('h7c,1,0,0,0,0); read_reg('h7c,'hf800);
        deadline_misses=5; read_reg('h18,2); read_reg('h24,5);
        if(coeff_pulses != 3) $fatal(1,"Rejected writes caused a pulse");
        // Reset also discards a half accepted transaction.
        aw('h8,0); @(negedge S_AXI_ACLK); S_AXI_ARESETN=0;
        repeat(4) @(negedge S_AXI_ACLK); S_AXI_ARESETN=1;
        read_reg('h8,64);
        $display("PASS tb_audio_axi"); $finish;
    end
    initial begin #100000; $fatal(1,"AXI watchdog"); end
endmodule
