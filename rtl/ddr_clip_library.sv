`timescale 1ns / 1ps
// Four signed PCM samples per aligned 64-bit word. Each slot owns 16 MiB.
module ddr_clip_library #(
    parameter int SAMPLE_RATE = 40000,
    parameter int CLIP_SECONDS = 120
) (
    input logic clk, reset, memory_ready,
    input logic [1:0] selected_slot,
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
    logic [SEC_W-1:0] samples_this_second;
    logic [9:0] seconds, durations [0:2];
    logic [63:0] pack, word_buffer;
    logic word_valid, outstanding, failed;
    logic [20:0] next_word;
    logic [63:0] packed_sample;
    wire transfer = request_valid && request_ready;
    wire valid_slot = selected_slot < 3;
    wire last_capture = count == 23'(MAX_SAMPLES-1);
    wire finish_capture = record_toggle || (live_valid && last_capture);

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
        request_address = {1'b0, active_slot, next_word, 3'b000};
        request_data = word_buffer;
        request_valid = !outstanding && memory_ready &&
                        ((recording && word_valid) || (playing && !word_valid));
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
                next_word <= next_word + 1'b1;
                if (request_write) word_valid <= 0;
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
                            next_word <= 0;
                            failed <= 0;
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
                    if (response_valid) begin
                        if (response_error) begin
                            failed <= 1;
                            state <= DRAIN;
                        end
                        else begin
                            word_buffer <= response_data;
                            word_valid <= 1;
                        end
                    end
                    if (live_valid) begin
                        if (word_valid) begin
                            source_sample <= word_buffer[count[1:0]*16 +: 16];
                            // Tag only decoded samples actually published from DDR.
                            // Prefetch and underrun fallback continue to be live audio.
                            source_is_clip <= 1'b1;
                            source_clip_start <= (count == 0);
                            count <= count + 1'b1;
                            if (count[1:0] == 3) word_valid <= 0;
                            if (count + 1'b1 == lengths[active_slot]) state <= DRAIN;
                        end else if (count != 0) begin
                            failed <= 1;
                            state <= DRAIN;
                        end
                    end
                end
                DRAIN: begin
                    word_valid <= 0;
                    if (!outstanding) state <= IDLE;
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
