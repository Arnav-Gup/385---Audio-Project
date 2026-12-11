`timescale 1ns / 1ps
// Four signed PCM samples per aligned 64-bit word. Each slot owns 16 MiB.
module ddr_clip_library #(
    parameter int SAMPLE_RATE = 40000,
    parameter int CLIP_SECONDS = 120
) (
    input logic clk, reset, memory_ready,
    input logic [1:0] selected_slot,
    input logic [2:0] playback_speed,
    input logic record_toggle, play_command, delete_command,
    input logic signed [15:0] live_sample,
    input logic live_valid,
    output logic signed [15:0] source_sample,
    output logic source_valid,
    output logic source_is_clip,
    output logic source_clip_start,
    output logic [2:0] occupied,
    output logic recording, playing, library_full,
    output logic [1:0] active_slot,
    output logic [16:0] sample_count,
    output logic [29:0] slot_durations,
    output logic [7:0] active_seconds,
    output logic storage_error,
    output logic request_valid, request_write,
    output logic [26:0] request_address,
    output logic [63:0] request_data,
    input logic request_ready, response_valid, response_error,
    input logic [63:0] response_data
);
    localparam int MAX_SAMPLES = SAMPLE_RATE * CLIP_SECONDS;
    localparam int SEC_W = $clog2(SAMPLE_RATE+1);
    typedef enum logic [2:0] {IDLE, RECORD, FLUSH, PLAY, DRAIN} state_t;
    state_t state;
    logic [22:0] count, lengths [0:2];
    logic [22:0] source_index;
    logic [1:0] source_phase;
    wire [3:0] source_step_quarters;
    wire [24:0] source_position_next = {source_index, source_phase} + {21'd0, source_step_quarters};
    logic [SEC_W-1:0] samples_this_second;
    logic [9:0] seconds, durations [0:2];
    logic [63:0] pack, word_buffer;
    logic word_valid, outstanding, failed;
    logic playback_started;
    logic restart_pending;
    logic [1:0] restart_slot;
    logic signed [15:0] last_clip_sample;
    logic [20:0] next_word, request_word_q, word_index_q;
    logic [63:0] packed_sample;
    wire transfer = request_valid && request_ready;
    wire valid_slot = selected_slot < 3;
    wire last_capture = count == 23'(MAX_SAMPLES-1);
    wire finish_capture = record_toggle || (live_valid && last_capture);

    playback_rate_step rate_step (.speed_code(playback_speed), .step_quarters(source_step_quarters));

    always_comb begin
        packed_sample = pack;
        packed_sample[count[1:0]*16 +: 16] = live_sample;
        recording = state == RECORD || state == FLUSH;
        playing = state == PLAY;
        library_full = &occupied;
        sample_count = (count > 65535) ? 17'd65535 : 17'(count);
        active_seconds = recording ? seconds[7:0] : durations[active_slot][7:0];
        storage_error = failed;
        slot_durations = {durations[2], durations[1], durations[0]};
        request_write = recording;
        request_address = recording ? {1'b0, active_slot, next_word, 3'b000} :
                          {1'b0, active_slot, source_index[22:2], 3'b000};
        request_data = word_buffer;
        request_valid = !outstanding && memory_ready &&
                        ((recording && word_valid) ||
                         (playing && source_index < lengths[active_slot] &&
                          (!word_valid || word_index_q != source_index[22:2])));
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            count <= 0;
            seconds <= 0;
            samples_this_second <= 0;
            active_slot <= 0;
            occupied <= 0;
            pack <= 0;
            word_buffer <= 0;
            word_valid <= 0;
            outstanding <= 0;
            next_word <= 0;
            request_word_q <= 0;
            word_index_q <= 0;
            source_index <= 0;
            source_phase <= 0;
            playback_started <= 0;
            restart_pending <= 0;
            restart_slot <= 0;
            last_clip_sample <= 0;
            failed <= 0;
            source_sample <= 0;
            source_valid <= 0;
            source_is_clip <= 0;
            source_clip_start <= 0;
            for (int i = 0; i < 3; i++) begin
                lengths[i] <= 0;
                durations[i] <= 0;
            end
        end else begin
            source_valid <= live_valid;
            source_is_clip <= 1'b0;
            source_clip_start <= 1'b0;
            if (live_valid) source_sample <= live_sample;
            if (transfer) begin
                outstanding <= 1;
                if (request_write) begin
                    next_word <= next_word + 1'b1;
                    word_valid <= 0;
                end else begin
                    request_word_q <= source_index[22:2];
                end
            end
            if (response_valid) outstanding <= 0;

            case (state)
                IDLE: begin
                    if (valid_slot && delete_command) begin
                        occupied[selected_slot] <= 0;
                        durations[selected_slot] <= 0;
                    end else if (memory_ready && valid_slot) begin
                        if (record_toggle && !occupied[selected_slot]) begin
                            state <= RECORD;
                            active_slot <= selected_slot;
                            count <= 0;
                            seconds <= 0;
                            samples_this_second <= 0;
                            next_word <= 0;
                            pack <= 0;
                            failed <= 0;
                        end else if (play_command && occupied[selected_slot]) begin
                            state <= PLAY;
                            active_slot <= selected_slot;
                            count <= 0;
                            source_index <= 0;
                            source_phase <= 0;
                            playback_started <= 0;
                            next_word <= 0;
                            word_valid <= 0;
                            word_index_q <= 0;
                            failed <= 0;
                            restart_pending <= 0;
                        end
                    end
                end
                RECORD: begin
                    if (response_valid && response_error) failed <= 1;
                    if (live_valid) begin
                        pack <= packed_sample;
                        count <= count + 1'b1;
                        if (samples_this_second == SEC_W'(SAMPLE_RATE-1)) begin
                            samples_this_second <= 0;
                            seconds <= seconds + 1'b1;
                        end else samples_this_second <= samples_this_second + 1'b1;
                    end
                    if ((live_valid && (count[1:0] == 3 || finish_capture)) ||
                        (!live_valid && finish_capture && count[1:0] != 0)) begin
                        if (!word_valid || transfer) begin
                            word_buffer <= live_valid ? packed_sample : pack;
                            word_valid <= 1;
                        end else begin
                            // A full staging word could not drain before the next arrived.
                            failed <= 1;
                            state <= FLUSH;
                        end
                        pack <= 0;
                    end
                    if (finish_capture) state <= FLUSH;
                end
                FLUSH: begin
                    if (response_valid && response_error) failed <= 1;
                    if (!word_valid && !outstanding) begin
                        if (!failed && count != 0) begin
                            occupied[active_slot] <= 1;
                            lengths[active_slot] <= count;
                            durations[active_slot] <= seconds;
                        end
                        state <= IDLE;
                    end
                end
                PLAY: begin
                    // Stop wins over a same-edge sample or DDR response. A
                    // read accepted on this edge remains outstanding and is
                    // consumed in DRAIN, but its data is discarded.
                    if (play_command) begin
                        state <= DRAIN;
                        word_valid <= 0;
                        playback_started <= 0;
                        restart_pending <= 0;
                    end else begin
                        if (response_valid) begin
                            if (response_error) begin
                                failed <= 1;
                                state <= DRAIN;
                            end
                            else begin
                                word_buffer <= response_data;
                                word_valid <= 1;
                                word_index_q <= request_word_q;
                            end
                        end
                        if (live_valid) begin
                            if (word_valid && word_index_q == source_index[22:2] &&
                                source_index < lengths[active_slot]) begin
                                source_sample <= word_buffer[source_index[1:0]*16 +: 16];
                                source_valid <= 1'b1;
                                // Tag only decoded samples actually published from DDR.
                                source_is_clip <= 1'b1;
                                source_clip_start <= !playback_started;
                                playback_started <= 1'b1;
                                last_clip_sample <= word_buffer[source_index[1:0]*16 +: 16];
                                if (count != 23'h7fffff) count <= count + 1'b1;
                                source_index <= source_position_next[24:2];
                                source_phase <= source_position_next[1:0];
                                if (source_position_next[24:2] >= lengths[active_slot]) state <= DRAIN;
                            end else if (source_index < lengths[active_slot] && !playback_started) begin
                                // Wait through initial DDR prefetch instead of mixing
                                // a live microphone sample into the start of a clip.
                                source_valid <= 1'b0;
                                source_is_clip <= 1'b0;
                                source_clip_start <= 1'b0;
                            end else if (source_index < lengths[active_slot]) begin
                                // Keep the output cadence if a later word misses its
                                // deadline; do not advance the source position.
                                failed <= 1'b1;
                                source_sample <= last_clip_sample;
                                source_valid <= 1'b1;
                                source_is_clip <= 1'b1;
                                source_clip_start <= 1'b0;
                            end
                        end
                    end
                end
                DRAIN: begin
                    word_valid <= 0;
                    if (play_command && valid_slot && occupied[selected_slot]) begin
                        restart_pending <= 1'b1;
                        restart_slot <= selected_slot;
                    end
                    if (!outstanding) begin
                        if (restart_pending || (play_command && valid_slot && occupied[selected_slot])) begin
                            state <= PLAY;
                            active_slot <= restart_pending ? restart_slot : selected_slot;
                            count <= 0;
                            source_index <= 0;
                            source_phase <= 0;
                            playback_started <= 0;
                            word_index_q <= 0;
                            restart_pending <= 0;
                            failed <= 0;
                        end else begin
                            state <= IDLE;
                        end
                    end
                end
                default: state <= IDLE;
            endcase
            if (!memory_ready) begin
                state <= IDLE;
                word_valid <= 0;
                outstanding <= 0;
                occupied <= 0;
            end
        end
    end
endmodule
