`timescale 1ns / 1ps

module Top_Wrapper_ila_verify #(
    parameter MAIN_TAP          = 1,
    parameter TOTAL_TAP         = 71,
    parameter INPUT_DATA_WIDTH  = 12,
    parameter N_HIDDEN          = 64,
    parameter NUM_SAMPLES       = 60000,
    parameter SETTLE_CYCLES     = 32,
    parameter SAMPLE_IDX_WIDTH  = 16,
    parameter DONE_HOLD_CYCLES  = 10000000,
    parameter CLASSIFIER_MODE   = 0,
    parameter LOGIT_THRESH_Q    = 18,
    parameter CLASS_THRESH_05_Q = 8,
    parameter CLASS_THRESH_15_Q = 24,
    parameter CLASS_THRESH_25_Q = 40
)(
    input  wire clk_p,
    input  wire clk_n,
    input  wire reset,
    output wire [7:0] tx_result_led
);

    localparam INPUT_VEC_WIDTH = INPUT_DATA_WIDTH * TOTAL_TAP;
    localparam OUTPUT_WIDTH    = 2 * MAIN_TAP;
    localparam [7:0] SETTLE_CYCLES_U8 = SETTLE_CYCLES;
    localparam [SAMPLE_IDX_WIDTH-1:0] LAST_SAMPLE = NUM_SAMPLES - 1;

    wire clk_300m_raw;
    wire clk_100m_stable;
    wire locked;

    IBUFDS ibufds_inst (
        .O(clk_300m_raw),
        .I(clk_p),
        .IB(clk_n)
    );

    clk_wiz_0 inst_clk_wiz (
        .clk_in1(clk_300m_raw),
        .clk_out1(clk_100m_stable),
        .reset(1'b0),
        .locked(locked)
    );

    reg rst_sync_ff1;
    reg rst_sync_ff2;
    always @(posedge clk_100m_stable) begin
        rst_sync_ff1 <= reset;
        rst_sync_ff2 <= rst_sync_ff1;
    end

    wire sys_clk = clk_100m_stable;
    wire sys_rst = (rst_sync_ff2 | ~locked);

    (* rom_style = "block" *) reg [INPUT_VEC_WIDTH-1:0] x_rom [0:NUM_SAMPLES-1];
    (* rom_style = "block" *) reg [OUTPUT_WIDTH-1:0] y_pred_rom [0:NUM_SAMPLES-1];
    (* rom_style = "block" *) reg [OUTPUT_WIDTH-1:0] y_valid_rom [0:NUM_SAMPLES-1];

    initial begin
        $readmemb("x_valid_packed.mem", x_rom);
        $readmemb("y_pred_packed.mem", y_pred_rom);
        $readmemb("y_valid_packed.mem", y_valid_rom);
    end

    reg [SAMPLE_IDX_WIDTH-1:0] play_sample_idx;
    reg [SAMPLE_IDX_WIDTH-1:0] check_sample_idx;
    reg [7:0] settle_cnt;
    reg [INPUT_VEC_WIDTH-1:0] input_buffer;
    reg [OUTPUT_WIDTH-1:0] expected_pred_result;
    reg [OUTPUT_WIDTH-1:0] expected_valid_result;
    reg result_valid;
    reg pred_match;
    reg valid_match;
    reg [15:0] pred_mismatch_count;
    reg [31:0] valid_symbol_error_count;
    reg [31:0] valid_bit_error_count;
    reg [15:0] checked_count;
    reg dataset_done;
    reg [31:0] done_hold_cnt;

    wire [OUTPUT_WIDTH-1:0] core_result;
    wire sample_pred_match = (core_result == expected_pred_result);
    wire sample_valid_match = (core_result == expected_valid_result);

    integer lane_idx;
    reg [5:0] sample_valid_symbol_errors;
    reg [5:0] sample_valid_bit_errors;
    reg [1:0] symbol_xor;
    always @(*) begin
        sample_valid_symbol_errors = 6'd0;
        sample_valid_bit_errors = 6'd0;
        symbol_xor = 2'b00;
        for (lane_idx = 0; lane_idx < MAIN_TAP; lane_idx = lane_idx + 1) begin
            symbol_xor = core_result[2*lane_idx +: 2] ^ expected_valid_result[2*lane_idx +: 2];
            if (symbol_xor != 2'b00)
                sample_valid_symbol_errors = sample_valid_symbol_errors + 6'd1;
            sample_valid_bit_errors = sample_valid_bit_errors + symbol_xor[0] + symbol_xor[1];
        end
    end

    FP #(
        .MAIN_TAP(MAIN_TAP),
        .TOTAL_TAP(TOTAL_TAP),
        .INPUT_DATA_WIDTH(INPUT_DATA_WIDTH),
        .N_HIDDEN(N_HIDDEN),
        .LOGIT_THRESH_Q(LOGIT_THRESH_Q),
        .CLASSIFIER_MODE(CLASSIFIER_MODE),
        .CLASS_THRESH_05_Q(CLASS_THRESH_05_Q),
        .CLASS_THRESH_15_Q(CLASS_THRESH_15_Q),
        .CLASS_THRESH_25_Q(CLASS_THRESH_25_Q)
    ) u_core (
        .clk(sys_clk),
        .reset(sys_rst),
        .input_data_all(input_buffer),
        .output_result(core_result)
    );

    always @(posedge sys_clk) begin
        if (sys_rst) begin
            play_sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
            check_sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
            settle_cnt <= 8'd0;
            input_buffer <= {INPUT_VEC_WIDTH{1'b0}};
            expected_pred_result <= {OUTPUT_WIDTH{1'b0}};
            expected_valid_result <= {OUTPUT_WIDTH{1'b0}};
            result_valid <= 1'b0;
            pred_match <= 1'b0;
            valid_match <= 1'b0;
            pred_mismatch_count <= 16'd0;
            valid_symbol_error_count <= 32'd0;
            valid_bit_error_count <= 32'd0;
            checked_count <= 16'd0;
            dataset_done <= 1'b0;
            done_hold_cnt <= 32'd0;
        end else begin
            result_valid <= 1'b0;

            if (dataset_done) begin
                if (done_hold_cnt == DONE_HOLD_CYCLES - 1) begin
                    play_sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
                    check_sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
                    settle_cnt <= 8'd0;
                    input_buffer <= {INPUT_VEC_WIDTH{1'b0}};
                    expected_pred_result <= {OUTPUT_WIDTH{1'b0}};
                    expected_valid_result <= {OUTPUT_WIDTH{1'b0}};
                    pred_match <= 1'b0;
                    valid_match <= 1'b0;
                    pred_mismatch_count <= 16'd0;
                    valid_symbol_error_count <= 32'd0;
                    valid_bit_error_count <= 32'd0;
                    checked_count <= 16'd0;
                    dataset_done <= 1'b0;
                    done_hold_cnt <= 32'd0;
                end else begin
                    done_hold_cnt <= done_hold_cnt + 1'b1;
                end
            end else begin
                if (settle_cnt == 8'd0) begin
                    input_buffer <= x_rom[play_sample_idx];
                    expected_pred_result <= y_pred_rom[play_sample_idx];
                    expected_valid_result <= y_valid_rom[play_sample_idx];
                    check_sample_idx <= play_sample_idx;
                    settle_cnt <= SETTLE_CYCLES_U8;
                end else if (settle_cnt == 8'd1) begin
                    settle_cnt <= 8'd0;
                    result_valid <= 1'b1;
                    pred_match <= sample_pred_match;
                    valid_match <= sample_valid_match;
                    checked_count <= checked_count + 1'b1;
                    if (!sample_pred_match)
                        pred_mismatch_count <= pred_mismatch_count + 1'b1;
                    valid_symbol_error_count <= valid_symbol_error_count + sample_valid_symbol_errors;
                    valid_bit_error_count <= valid_bit_error_count + sample_valid_bit_errors;

                    if (play_sample_idx == LAST_SAMPLE) begin
                        dataset_done <= 1'b1;
                        done_hold_cnt <= 32'd0;
                    end else begin
                        play_sample_idx <= play_sample_idx + 1'b1;
                    end
                end else begin
                    settle_cnt <= settle_cnt - 1'b1;
                end
            end
        end
    end

    reg [31:0] heartbeat_cnt;
    always @(posedge sys_clk) begin
        if (sys_rst)
            heartbeat_cnt <= 32'd0;
        else
            heartbeat_cnt <= heartbeat_cnt + 1'b1;
    end

    assign tx_result_led = {
        heartbeat_cnt[26],
        locked,
        ~sys_rst,
        result_valid,
        pred_mismatch_count == 16'd0,
        dataset_done,
        valid_bit_error_count == 32'd0,
        heartbeat_cnt[24]
    };

    ila_0 u_ila (
        .clk(sys_clk),
        .probe0(result_valid),
        .probe1(check_sample_idx),
        .probe2(core_result),
        .probe3(expected_pred_result),
        .probe4(pred_match),
        .probe5(pred_mismatch_count),
        .probe6(expected_valid_result),
        .probe7(valid_match),
        .probe8(valid_symbol_error_count),
        .probe9(checked_count),
        .probe10(dataset_done),
        .probe11(locked),
        .probe12(sys_rst),
        .probe13(settle_cnt),
        .probe14(input_buffer),
        .probe15(valid_bit_error_count)
    );

endmodule
