`timescale 1ns / 1ps

// Four parallel feedback combs followed by two serial all-pass sections.
// One synchronous RAM stores all six delay lines. Every coefficient product
// is submitted to a shared MAC as a signed, scalar Q15 operation.
module schroeder_reverb #(
    parameter bit RATE_40K = 0,
    parameter int COEFF_W = 18,
    parameter int ACC_W = 42
)(
    input logic clk, rst, clear,
    input logic sample_valid,
    input logic signed [15:0] sample_in,
    output logic signed [15:0] sample_out,
    output logic output_valid,
    output wire busy,
    output wire mac_valid,
    input logic mac_ready, mac_done,
    output logic signed [15:0] mac_sample,
    output logic signed [COEFF_W-1:0] mac_coefficient,
    input logic signed [ACC_W-1:0] mac_result
);
    localparam int D0 = RATE_40K ? 1193 : 479;
    localparam int D1 = RATE_40K ? 1487 : 593;
    localparam int D2 = RATE_40K ? 1711 : 683;
    localparam int D3 = RATE_40K ? 2017 : 809;
    localparam int D4 = RATE_40K ? 197 : 79;
    localparam int D5 = RATE_40K ? 73 : 29;
    localparam int DEPTH = D0+D1+D2+D3+D4+D5;
    localparam int ADDR_W = $clog2(DEPTH);
    localparam logic [ADDR_W-1:0] BASE [0:5] =
        '{0, ADDR_W'(D0), ADDR_W'(D0+D1), ADDR_W'(D0+D1+D2),
          ADDR_W'(D0+D1+D2+D3), ADDR_W'(DEPTH-D5)};
    localparam logic [ADDR_W-1:0] LAST [0:5] =
        '{ADDR_W'(D0-1), ADDR_W'(D0+D1-1), ADDR_W'(D0+D1+D2-1),
          ADDR_W'(D0+D1+D2+D3-1), ADDR_W'(DEPTH-D5-1), ADDR_W'(DEPTH-1)};
    // Longer combs use higher feedback to keep their decay times similar.
    localparam logic signed [15:0] COEFF [0:5] =
        '{16'sd21299, 16'sd22938, 16'sd23921, 16'sd25231, 16'sd16384, 16'sd16384};

    typedef enum logic [3:0] {IDLE, ADDRESS, READ_DELAY, REQUEST_FIRST,
        WAIT_FIRST, APPLY_FIRST, REQUEST_SECOND, WAIT_SECOND, APPLY_SECOND,
        WRITE_DELAY, FINISH} state_t;
    state_t state;
    logic [2:0] section;
    logic [5:0] filled;
    logic [ADDR_W-1:0] pointer [0:5];
    logic [ADDR_W-1:0] address_q;
    (* ram_style = "block" *) logic signed [15:0] delay_ram [0:DEPTH-1];
    logic signed [15:0] read_q, write_q;
    logic signed [15:0] dry, stage_in, stage_out;
    logic signed [17:0] comb_sum;
    logic signed [17:0] product_q;
    wire signed [15:0] delayed = filled[section] ? read_q : 16'sd0;
    wire signed [31:0] product = 32'(mac_result);
    // Truncating toward zero avoids a persistent negative one-LSB feedback tail.
    wire signed [31:0] rounded_product = product + (product[31] ? 32'sd32767 : 32'sd0);
    wire comb = section < 4;

    assign busy = state != IDLE;
    assign mac_valid = !rst && !clear && (state == REQUEST_FIRST || state == REQUEST_SECOND);
    assign mac_coefficient = COEFF_W'(COEFF[section]);
    assign mac_sample = comb ? delayed :
                        ((state == REQUEST_SECOND || state == WAIT_SECOND) ? stage_out : stage_in);

    function automatic logic signed [15:0] sat16(input logic signed [17:0] value);
        if (value > 18'sd32767) return 16'sh7fff;
        if (value < -18'sd32768) return 16'sh8000;
        return value[15:0];
    endfunction

    // Logical clearing invalidates history immediately without resetting RAM.
    always_ff @(posedge clk) begin
        if (!rst && !clear && state == WRITE_DELAY)
            delay_ram[address_q] <= write_q;
        else if (state == READ_DELAY)
            read_q <= delay_ram[address_q];
    end

    always_ff @(posedge clk) begin
        if (rst || clear) begin
            state <= IDLE;
            section <= 0;
            output_valid <= 0;
            sample_out <= '0;
            filled <= '0;
            for (int i = 0; i < 6; i++) pointer[i] <= BASE[i];
        end else begin
            output_valid <= 0;
            case (state)
                IDLE: if (sample_valid) begin
                    dry <= sample_in;
                    comb_sum <= '0;
                    section <= 0;
                    state <= ADDRESS;
                end
                ADDRESS: begin
                    address_q <= pointer[section];
                    state <= READ_DELAY;
                end
                READ_DELAY: state <= REQUEST_FIRST;
                REQUEST_FIRST: if (mac_ready) state <= WAIT_FIRST;
                WAIT_FIRST: if (mac_done) begin
                    product_q <= 18'(rounded_product >>> 15);
                    state <= APPLY_FIRST;
                end
                APPLY_FIRST: if (comb) begin
                    write_q <= sat16((18'(dry) >>> 2) + product_q);
                    comb_sum <= comb_sum + 18'(delayed);
                    state <= WRITE_DELAY;
                end else begin
                    stage_out <= sat16(18'(delayed) - product_q);
                    state <= REQUEST_SECOND;
                end
                REQUEST_SECOND: if (mac_ready) state <= WAIT_SECOND;
                WAIT_SECOND: if (mac_done) begin
                    product_q <= 18'(rounded_product >>> 15);
                    state <= APPLY_SECOND;
                end
                APPLY_SECOND: begin
                    write_q <= sat16(18'(stage_in) + product_q);
                    state <= WRITE_DELAY;
                end
                WRITE_DELAY: begin
                    if (address_q == LAST[section]) begin
                        pointer[section] <= BASE[section];
                        filled[section] <= 1'b1;
                    end else begin
                        pointer[section] <= address_q + 1'b1;
                    end
                    if (section == 3) stage_in <= sat16(comb_sum);
                    else if (!comb) stage_in <= stage_out;
                    if (section == 5) state <= FINISH;
                    else begin
                        section <= section + 1'b1;
                        state <= ADDRESS;
                    end
                end
                FINISH: begin
                    sample_out <= sat16(18'(dry) - (18'(dry) >>> 2) + (18'(stage_in) >>> 2));
                    output_valid <= 1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
