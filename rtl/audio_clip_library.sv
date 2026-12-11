`timescale 1ns / 1ps
// Three volatile four-second PCM clips, stored as 8-bit G.711 mu-law.
// Samples expand to signed 16-bit PCM before the existing FIR and PWM path.
// BRAM is never reset. Clip lengths and valid bits mark initialized contents.
module audio_clip_library #(
    parameter integer SAMPLE_RATE = 16000,
    parameter integer CLIP_SECONDS = 4,
    parameter integer NUM_CLIPS = 3
) (
    input logic clk, reset,
    input logic [1:0] selected_slot,
    input logic [2:0] playback_speed,
    input logic record_toggle, play_command, delete_command,
    input logic signed [15:0] live_sample,
    input logic live_valid,
    output logic signed [15:0] source_sample,
    output logic source_valid,
    output logic source_is_clip, // Sideband aligned with source_valid; remains set for final pending decoded sample.
    output logic source_clip_start, // One pulse with the first decoded sample of every replay.
    output logic [2:0] occupied,
    output logic recording, playing, library_full,
    output logic [1:0] active_slot,
    output logic [16:0] sample_count,
    output logic [9:0] duration_hundredths,
    output logic [29:0] slot_durations
);
    localparam integer CLIP_SAMPLES = SAMPLE_RATE * CLIP_SECONDS;
    localparam integer SLOT_STRIDE = 65536;
    (* ram_style = "block" *) logic [7:0] memory [0:NUM_CLIPS*SLOT_STRIDE-1];
    logic [16:0] lengths [0:NUM_CLIPS-1];
    logic [16:0] write_count, source_index;
    logic [1:0] source_phase;
    wire [3:0] source_step_quarters;
    wire [18:0] source_position_next = {source_index, source_phase} + {15'd0, source_step_quarters};
    logic encode_en_q, wr_en_q;
    logic [17:0] encode_addr_q;
    logic encode_sign_q;
    logic [15:0] encode_magnitude_q;
    logic [17:0] wr_addr_q;
    logic [7:0] wr_data_q;
    logic [7:0] pending_code;
    logic pending_valid;
    logic decode_valid_q, decode_sign_q;
    logic first_clip_pending;
    logic [15:0] decode_magnitude_q;
    // Hundredth-second display state. Keeping this count beside the sample
    // counters avoids a wide sample_count / 160 divider in the audio clock.
    logic [7:0] samples_in_hundredth;
    logic [9:0] recording_hundredths;
    logic [9:0] length_hundredths [0:NUM_CLIPS-1];

    playback_rate_step rate_step (.speed_code(playback_speed), .step_quarters(source_step_quarters));

    // Stage one of the encoder does only sign/magnitude, clipping and bias.
    // Keeping the magnitude at 16 bits avoids the long 32-bit integer path.
    function automatic logic [15:0] prepare_mulaw_magnitude(input logic signed [15:0] pcm);
        logic [15:0] magnitude;
        begin
            magnitude = pcm[15] ? (~pcm + 16'd1) : pcm;
            if (magnitude > 16'd32635) magnitude = 16'd32635;
            return magnitude + 16'd132;
        end
    endfunction

    // Stage two selects the exponent from the biased magnitude's leading bit,
    // then picks the corresponding four mantissa bits without a barrel shift.
    function automatic logic [7:0] finish_mulaw_encode(
        input logic sign_bit, input logic [15:0] magnitude
    );
        logic [2:0] exponent;
        logic [3:0] mantissa;
        begin
            casez (magnitude[14:8])
                7'b1??????: exponent = 3'd7;
                7'b01?????: exponent = 3'd6;
                7'b001????: exponent = 3'd5;
                7'b0001???: exponent = 3'd4;
                7'b00001??: exponent = 3'd3;
                7'b000001?: exponent = 3'd2;
                7'b0000001: exponent = 3'd1;
                default:   exponent = 3'd0;
            endcase
            case (exponent)
                3'd0: mantissa = magnitude[6:3];
                3'd1: mantissa = magnitude[7:4];
                3'd2: mantissa = magnitude[8:5];
                3'd3: mantissa = magnitude[9:6];
                3'd4: mantissa = magnitude[10:7];
                3'd5: mantissa = magnitude[11:8];
                3'd6: mantissa = magnitude[12:9];
                default: mantissa = magnitude[13:10];
            endcase
            return ~{sign_bit, exponent, mantissa};
        end
    endfunction

    // Compact one-call wrapper used by codec self-checks; the production
    // write path uses the same two functions on consecutive clock stages.
    function automatic logic [7:0] encode_mulaw(input logic signed [15:0] pcm);
        return finish_mulaw_encode(pcm[15], prepare_mulaw_magnitude(pcm));
    endfunction

    // Expand the exponent and mantissa into an unsigned PCM magnitude. This
    // 16-bit stage feeds a separate sign/output register in the playback path.
    function automatic logic [15:0] expand_mulaw_magnitude(input logic [7:0] code);
        logic [7:0] value;
        logic [15:0] magnitude;
        begin
            value = ~code;
            magnitude = ({12'd0, value[3:0]} << 3) + 16'd132;
            magnitude = magnitude << value[6:4];
            return magnitude - 16'd132;
        end
    endfunction

    function automatic logic signed [15:0] decode_mulaw(input logic [7:0] code);
        logic [15:0] magnitude;
        begin
            magnitude = expand_mulaw_magnitude(code);
            return code[7] ? $signed(magnitude) : -$signed(magnitude);
        end
    endfunction

    always_comb begin
        library_full = &occupied;
        duration_hundredths = recording ? recording_hundredths : length_hundredths[active_slot];
        for (integer i = 0; i < NUM_CLIPS; i = i + 1)
            slot_durations[i*10 +: 10] = length_hundredths[i];
    end

    // Pipeline μ-law encoding over two registers so the 100 MHz path stays
    // short. Keep address and valid aligned with the sample through both stages.
    always_ff @(posedge clk) begin
        if (reset) begin
            encode_en_q <= 1'b0;
            encode_addr_q <= '0;
            encode_sign_q <= 1'b0;
            encode_magnitude_q <= '0;
            wr_en_q <= 1'b0;
            wr_addr_q <= '0;
            wr_data_q <= '0;
        end else begin
            encode_en_q <= recording && live_valid && write_count < CLIP_SAMPLES;
            if (recording && live_valid && write_count < CLIP_SAMPLES) begin
                encode_addr_q <= {active_slot, 16'(write_count)};
                encode_sign_q <= live_sample[15];
                encode_magnitude_q <= prepare_mulaw_magnitude(live_sample);
            end
            wr_en_q <= encode_en_q;
            if (encode_en_q) begin
                wr_addr_q <= encode_addr_q;
                wr_data_q <= finish_mulaw_encode(encode_sign_q, encode_magnitude_q);
            end
        end
    end
    always_ff @(posedge clk) begin
        if (wr_en_q) memory[wr_addr_q] <= wr_data_q;
    end

    // Synchronous playback read. Decode the returned byte and pulse valid once
    // per source sample interval, not once per 100 MHz fabric clock.
    always_ff @(posedge clk) begin
        if (reset) begin
            occupied <= '0;
            recording <= 1'b0;
            playing <= 1'b0;
            active_slot <= 0;
            write_count <= 0;
            source_index <= 0;
            source_phase <= 0;
            sample_count <= 0;
            source_sample <= 0;
            source_valid <= 0;
            source_is_clip <= 0;
            source_clip_start <= 0;
            first_clip_pending <= 0;
            pending_valid <= 0;
            decode_valid_q <= 0;
            decode_sign_q <= 0;
            decode_magnitude_q <= 0;
            samples_in_hundredth <= 0;
            recording_hundredths <= 0;
            for (integer i = 0; i < NUM_CLIPS; i = i + 1) begin
                lengths[i] <= 0;
                length_hundredths[i] <= 0;
            end
        end else begin
            source_valid <= 0;
            source_clip_start <= 0;
            decode_valid_q <= pending_valid;
            if (!playing && !play_command && !pending_valid && !decode_valid_q && live_valid) begin
                source_sample <= live_sample;
                source_valid <= 1;
                source_is_clip <= 0;
            end
            // The PLAY key uses the existing play command as a toggle. Flush
            // the synchronous BRAM read/decode stages so stopped clip data can
            // never leak into the live source stream.
            if (play_command && playing) begin
                playing <= 1'b0;
                pending_valid <= 1'b0;
                decode_valid_q <= 1'b0;
                first_clip_pending <= 1'b0;
                source_is_clip <= 1'b0;
                source_clip_start <= 1'b0;
                // Return this same-edge source tick to live audio instead of
                // inserting a gap while the replay decoder is flushed.
                if (live_valid) begin
                    source_sample <= live_sample;
                    source_valid <= 1'b1;
                end
            end
            if (record_toggle) begin
                if (recording) begin
                    recording <= 0;
                    lengths[active_slot] <= write_count + (live_valid ? 1'b1 : 1'b0);
                    length_hundredths[active_slot] <= recording_hundredths +
                        ((live_valid && samples_in_hundredth == 8'd159) ? 10'd1 : 10'd0);
                    occupied[active_slot] <= (write_count != 0) || live_valid;
                    sample_count <= write_count + (live_valid ? 1'b1 : 1'b0);
                end else if (selected_slot < NUM_CLIPS && !occupied[selected_slot] && !playing) begin
                    active_slot <= selected_slot;
                    write_count <= 0;
                    sample_count <= 0;
                    samples_in_hundredth <= 0;
                    recording_hundredths <= 0;
                    lengths[selected_slot] <= 0;
                    length_hundredths[selected_slot] <= 0;
                    recording <= 1;
                    occupied[selected_slot] <= 1;
                end
            end
            if (recording && live_valid) begin
                if (write_count < CLIP_SAMPLES) begin
                    write_count <= write_count + 1'b1;
                    sample_count <= write_count + 1'b1;
                    if (samples_in_hundredth == 8'd159) begin
                        samples_in_hundredth <= 0;
                        recording_hundredths <= recording_hundredths + 1'b1;
                    end else begin
                        samples_in_hundredth <= samples_in_hundredth + 1'b1;
                    end
                    if (write_count == CLIP_SAMPLES-1) begin
                        recording <= 0;
                        lengths[active_slot] <= CLIP_SAMPLES;
                        length_hundredths[active_slot] <= recording_hundredths +
                            ((samples_in_hundredth == 8'd159) ? 10'd1 : 10'd0);
                        occupied[active_slot] <= 1;
                    end
                end
            end
            if (delete_command && selected_slot < NUM_CLIPS && !recording && !playing) begin
                occupied[selected_slot] <= 0;
                lengths[selected_slot] <= 0;
                length_hundredths[selected_slot] <= 0;
            end
            if (play_command && !playing && selected_slot < NUM_CLIPS && occupied[selected_slot] &&
                !recording && !encode_en_q && !wr_en_q &&
                !pending_valid && !decode_valid_q && !source_valid) begin
                active_slot <= selected_slot;
                source_index <= 0;
                source_phase <= 0;
                sample_count <= lengths[selected_slot];
                playing <= 1;
                first_clip_pending <= 1;
            end
            if (playing && live_valid && !play_command) begin
                // The synchronous BRAM byte is available one clock after address.
                pending_code <= memory[{active_slot, 16'(source_index)}];
                pending_valid <= (source_index < lengths[active_slot]);
                source_index <= source_position_next[18:2];
                source_phase <= source_position_next[1:0];
                if (source_position_next[18:2] >= lengths[active_slot])
                    playing <= 0;
            end
            if (pending_valid) begin
                decode_sign_q <= ~pending_code[7];
                decode_magnitude_q <= expand_mulaw_magnitude(pending_code);
                pending_valid <= 0;
            end
            if (decode_valid_q && !(play_command && playing)) begin
                source_sample <= decode_sign_q ? -$signed(decode_magnitude_q) : $signed(decode_magnitude_q);
                source_valid <= 1;
                source_is_clip <= 1;
                source_clip_start <= first_clip_pending;
                first_clip_pending <= 0;
            end
        end
    end
endmodule
