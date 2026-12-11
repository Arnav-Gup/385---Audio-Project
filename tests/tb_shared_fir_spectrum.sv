`timescale 1ns / 1ps

module tb_shared_fir_spectrum;
    logic clk = 0, reset = 1, sample_valid = 0;
    logic signed [15:0] sample_in = 0;
    wire signed [15:0] shared_out, fir_out;
    wire shared_valid, fir_valid, shared_busy, fir_busy;
    wire shared_lms_ready, fir_lms_ready, shared_lms_valid, fir_lms_valid;
    wire signed [15:0] shared_lms_clean, fir_lms_clean;
    int compared_samples = 0, bin_count = 0;
    logic saw_contention = 0;

    always #5 clk = ~clk;

    fir_top #(.ENABLE_SPECTRUM(1)) shared (
        .clk(clk), .reset(reset), .sample_in(sample_in), .sample_valid(sample_valid),
        .coeff_we(1'b0), .coeff_addr(4'd0), .coeff_data(16'sd0),
        .sample_out(shared_out), .output_valid(shared_valid), .busy(shared_busy),
        .lms_noisy_sample(16'sd0), .lms_reference_sample(16'sd0),
        .lms_sample_valid(1'b0), .lms_adapt_enable(1'b0),
        .lms_sample_ready(shared_lms_ready), .lms_cleaned_sample(shared_lms_clean),
        .lms_output_valid(shared_lms_valid),
        .reverb_request(1'b0), .reverb_reserved(1'b0), .reverb_sample(16'sd0),
        .reverb_coefficient(18'sd0)
    );

    fir_top fir_only (
        .clk(clk), .reset(reset), .sample_in(sample_in), .sample_valid(sample_valid),
        .coeff_we(1'b0), .coeff_addr(4'd0), .coeff_data(16'sd0),
        .sample_out(fir_out), .output_valid(fir_valid), .busy(fir_busy),
        .lms_noisy_sample(16'sd0), .lms_reference_sample(16'sd0),
        .lms_sample_valid(1'b0), .lms_adapt_enable(1'b0),
        .lms_sample_ready(fir_lms_ready), .lms_cleaned_sample(fir_lms_clean),
        .lms_output_valid(fir_lms_valid),
        .reverb_request(1'b0), .reverb_reserved(1'b0), .reverb_sample(16'sd0),
        .reverb_coefficient(18'sd0)
    );

    always @(posedge clk) begin
        if (!reset && shared.array_start && !shared.array_ready)
            saw_contention <= 1'b1;
        #1;
        if (shared.g_spectrum.bin_valid) begin
            if (shared.g_spectrum.bin_real !== 39'sd262136000 ||
                shared.g_spectrum.bin_imag !== 39'sd524272000)
                $fatal(1, "Unexpected DFT bin: %0d + j%0d",
                       shared.g_spectrum.bin_real, shared.g_spectrum.bin_imag);
            bin_count++;
        end
    end

    // Only one PCM sample is outstanding here. Capture each client's output
    // independently so a spectrum group may briefly delay the shared FIR.
    task automatic compare_sample(input logic signed [15:0] value);
        logic got_fir, got_shared;
        logic signed [15:0] expected, actual;
        int fir_cycle, shared_cycle;
        begin
            @(negedge clk);
            if (shared_busy || fir_busy) $fatal(1, "FIR busy before PCM acceptance");
            sample_in = value;
            sample_valid = 1;
            @(negedge clk);
            sample_valid = 0;
            got_fir = 0;
            got_shared = 0;
            for (int i = 0; i < 40 && !(got_fir && got_shared); i++) begin
                @(posedge clk); #1;
                if (fir_valid) begin
                    got_fir = 1;
                    expected = fir_out;
                    fir_cycle = i;
                end
                if (shared_valid) begin
                    got_shared = 1;
                    actual = shared_out;
                    shared_cycle = i;
                end
            end
            if (!got_fir || !got_shared || actual !== expected)
                $fatal(1, "Shared FIR mismatch for %0d: expected %0d, got %0d", value, expected, actual);
            if (shared_cycle < fir_cycle || shared_cycle - fir_cycle > 4)
                $fatal(1, "Unexpected FIR scheduling delay: %0d cycles", shared_cycle - fir_cycle);
            compared_samples++;
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        reset = 0;
        // Two impulses per 16 samples. Their phases give independently
        // predictable nonzero real and imaginary sums for 8 periods.
        for (int n = 0; n < 128; n++) begin
            case (n % 16)
                0: compare_sample(16'sd1000);
                4: compare_sample(-16'sd2000);
                default: compare_sample(16'sd0);
            endcase
        end
        wait (shared.mac.active && shared.mac.owner_is_spectrum);
        compare_sample(-16'sd3000);
        wait (bin_count == 1);
        repeat (2) @(negedge clk);
        if (compared_samples != 129 || !saw_contention)
            $fatal(1, "Did not exercise the shared MAC arbitration");
        $display("PASS tb_shared_fir_spectrum (129 matching FIR samples, contention, complex DFT bin)");
        $finish;
    end

    initial begin
        #1000000;
        $fatal(1, "Shared FIR/spectrum watchdog expired");
    end
endmodule
