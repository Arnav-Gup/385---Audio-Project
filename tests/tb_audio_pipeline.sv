`timescale 1ns / 1ps

module tb_audio_pipeline;
    localparam int STARTUP_BITS = 4; // Keep the board clock rate, shorten startup for simulation.
    localparam int WINDOWS = 10;

    logic clk = 0;
    always #5 clk = ~clk;

    logic rst, mic_data, enable;
    logic [2:0] mode;
    logic [2:0] playback_speed=2;
    logic [7:0] volume;
    logic mute, clean_enable, noise_inject_enable=0, lms_cancel_enable=0, coeff_we;
    logic [3:0] coeff_addr;
    logic signed [15:0] coeff_data;
    logic [1:0] clip_slot=0;
    logic clip_record_toggle=0, clip_play_command=0, clip_delete_command=0;
    wire [2:0] clip_occupied;
    wire clip_recording, clip_playing, clip_library_full;
    wire [1:0] clip_active_slot;
    wire [16:0] clip_sample_count;
    wire [9:0] clip_duration_hundredths;
    wire [29:0] clip_durations;

    wire mic_clk, pwm_out;
    wire signed [15:0] pcm_in, pcm_out;
    wire pcm_in_valid, pcm_out_valid, fir_busy, overrun;
    wire [31:0] deadline_misses;

    audio_pipeline #(.MIC_STARTUP_BITS(STARTUP_BITS), .URBANA_HEADPHONE_OUTPUT(1)) dut (.compress_enable(1'b0), .reverb_enable(1'b0), .memory_ready(1'b0), .request_valid(), .request_write(),
        .request_address(), .request_data(), .request_ready(1'b0), .response_valid(1'b0),
        .response_error(1'b0), .response_data(64'd0), .*);

    int mic_periods = 0;  // Number of falling microphone edges modeled
    int bit_pulses = 0;   // Number of valid bits delivered after startup
    int input_count = 0;
    int output_count = 0;
    int last_mic_fall = 0;

    // Each count gives a distinct PCM word. Include both density endpoints.
    function automatic int ones_for_window(input int n);
        case (n)
            0: return 62;
            1: return 125;
            2: return 0;
            3: return 90;
            4: return 35;
            5: return 63;
            6: return 100;
            7: return 15;
            8: return 87;
            default: return 50;
        endcase
    endfunction

    // Model the pin driving after the falling edge and releasing after rising.
    always @(negedge mic_clk) begin : MIC_DRIVE
        int bit_index, window_index;
        if (!rst) begin
            last_mic_fall = $time;
            bit_index = mic_periods - STARTUP_BITS;
            window_index = bit_index / 125;
            mic_periods++;
            #50;
            mic_data = (bit_index >= 0) && ((bit_index % 125) < ones_for_window(window_index));
        end
    end

    always @(posedge mic_clk) begin
        #5;
        mic_data = 1'bz;
    end

    // Calculated from three independent length-25 moving averages and the Q17 FIR.
    localparam int EXPECTED_PCM [0:WINDOWS-1] = '{-2, 1, -2, 2, -1, -24, 110, -291, 537, -696};

    // Verify startup discard, phase and one valid event per 500 ns period.
    time last_bit_time = 0;
    always @(posedge dut.pdm_valid) begin
        assert (mic_periods == STARTUP_BITS + bit_pulses + 1 &&
                !mic_clk && $time - last_mic_fall == 120)
            else $fatal(1, "PDM strobe had wrong phase or startup count");
        if (bit_pulses != 0)
            assert ($time - last_bit_time == 500) else $fatal(1, "PDM period mismatch");
        last_bit_time = $time;
        bit_pulses++;
    end

    // The reference tracks the raw PCM history independently from DUT registers.
    int reference_history [0:15];
    int expected_output [0:WINDOWS-1];
    logic expected_silence [0:WINDOWS-1];
    time accepted_at [0:WINDOWS-1];
    time last_input_at = 0;
    int raw_expected, raw_mac, selected_expected;

    always @(posedge clk) begin
        if (!rst && pcm_in_valid) begin
            assert (!fir_busy && input_count < WINDOWS)
                else $fatal(1, "Unexpected PCM arrival");
            assert (bit_pulses >= (input_count + 1) * 125 && bit_pulses < (input_count + 1) * 125 + 25)
                else $fatal(1, "Incorrect number of PDM bits per PCM word");
            if (input_count != 0)
                assert ($time - last_input_at == 62500) else $fatal(1, "Wrong PCM rate");
            last_input_at = $time;

            raw_expected = EXPECTED_PCM[input_count];
            assert (pcm_in === 16'(raw_expected))
                else $fatal(1, "Raw PCM %0d: expected %0d, got %0d", input_count, raw_expected, pcm_in);

            for (int k = 15; k > 0; k--)
                reference_history[k] = reference_history[k-1];
            reference_history[0] = raw_expected;

            // Default +1/16 taps, except tap 0 is +1/4 and tap 4 is -1/8.
            raw_mac = 0;
            for (int k = 0; k < 16; k++) begin
                case (k)
                    0: raw_mac += reference_history[k] * 8192;
                    4: raw_mac -= reference_history[k] * 4096;
                    default: raw_mac += reference_history[k] * 2048;
                endcase
            end
            selected_expected = (mode == 1) ? (raw_mac >>> 15) : raw_expected;
            if (mute)
                selected_expected = 0;
            else if (volume != 255)
                selected_expected = (selected_expected * int'(volume)) >>> 8;

            expected_output[input_count] = selected_expected;
            expected_silence[input_count] = mute || (volume == 0);
            accepted_at[input_count] = $time;
            input_count++;
        end
    end

    time last_output_at = 0;
    always @(posedge pcm_out_valid) begin
        #1; // Read the registered PCM word after the valid transition.
        assert (output_count < input_count &&
                pcm_out === 16'(expected_output[output_count]) && overrun === 1'b0)
            else $fatal(1, "Output %0d: expected %0d, got %0d",
                        output_count, expected_output[output_count], pcm_out);
        last_output_at = $time - 1;
        // The shared array adds a launch cycle per group, and volume may need a pass.
        assert (last_output_at - accepted_at[output_count] <= 500)
            else $fatal(1, "Unexpected PCM input-to-output latency");
        $display("AUDIO n=%0d in=%0d out=%0d accepted_ns=%0t output_ns=%0t",
                 output_count, reference_history[0], pcm_out,
                 accepted_at[output_count], last_output_at);
        output_count++;
        @(negedge pcm_out_valid);
        assert ($time - last_output_at == 10)
            else $fatal(1, "PCM output valid was not one clock");
    end

    // Track PWM slots independently from the DUT. Sample the pin after each
    // clock and compare its exact edge position with the most recent PCM word.
    int phase, pending, active, fraction;
    int dc, headphone_amplitude;
    int pwm_checks = 0;
    always @(posedge clk) begin
        if (rst) begin
            phase = 0;
            pending = 32768;
            fraction = 0;
            dc = 0;
            active = 512;
        end else begin
            phase = (phase + 1) % 1024;
            if (phase == 0) begin
                active = (pending + fraction) / 64;
                fraction = (pending + fraction) % 64;
                pwm_checks++;
            end
            if (pcm_out_valid) begin
                if (expected_silence[output_count-1]) begin
                    dc = 0;
                    pending = 32768;
                end else begin
                    headphone_amplitude = 4 * (int'(pcm_out) - (dc >>> 7));
                    if (headphone_amplitude > 2048)
                        headphone_amplitude = 2048;
                    else if (headphone_amplitude < -2048)
                        headphone_amplitude = -2048;
                    pending = headphone_amplitude + 32768;
                    dc += ((128 * int'(pcm_out) - dc) >>> 7);
                end
            end
        end
        #1;
        assert (pwm_out === (phase < active)) else $fatal(1, "Integrated PWM mismatch");
    end

    initial begin : TEST_VECTORS
        $timeformat(-9, 0, "", 8);
        rst = 1;
        enable = 0;
        mic_data = 0;
        mode = 0;
        volume = 255;
        mute = 0;
        clean_enable = 0;
        coeff_we = 0;
        coeff_addr = 0;
        coeff_data = 0;
        for (int k = 0; k < 16; k++) reference_history[k] = 0;

        repeat (2) @(negedge clk);
        rst = 0;
        coeff_we = 1;
        coeff_data = 8192;
        @(negedge clk);
        coeff_addr = 4;
        coeff_data = -4096;
        @(negedge clk);
        coeff_we = 0;
        enable = 1;

        wait (input_count == 2);
        @(negedge clk); mode = 1; // Change during processing of the last bypass sample.
        wait (input_count == 5);
        @(negedge clk); volume = 128;
        wait (input_count == 7);
        @(negedge clk); mute = 1;
        wait (input_count == 8);
        @(negedge clk); mute = 0; volume = 255; mode = 0;

        wait (output_count == WINDOWS);
        repeat (2048) @(negedge clk); // Observe final PCM reaching PWM.
        assert (pwm_checks > 50) else $fatal(1, "Not enough PWM periods checked");
        $display("PASS: tb_audio_pipeline (%0d PWM periods)", pwm_checks);
        $finish;
    end

    initial begin
        #1000000;
        $fatal(1, "Audio pipeline test timed out");
    end
endmodule
