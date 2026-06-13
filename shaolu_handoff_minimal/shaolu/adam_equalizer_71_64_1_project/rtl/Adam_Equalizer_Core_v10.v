`timescale 1ns/1ps

module Adam_Equalizer_Core_v10 #(
    parameter integer TOTAL_TAP = 71,
    parameter integer N_HIDDEN = 64,
    parameter integer LANES = 16,
    parameter integer DATA_WIDTH = 12,
    parameter integer STATE_WIDTH = 32,
    parameter integer ETA_ACC_WIDTH = 32,
    parameter integer MASTER_WIDTH = 32,
    parameter integer MASTER_SHIFT = 16,
    parameter integer BATCH_SIZE = 512,
    parameter integer LAST_BATCH_SIZE = 202,
    parameter integer NUM_BATCHES = 20,
    parameter integer NUM_EPOCHS = 200,
    parameter integer TRAIN_SAMPLES = 9930,
    parameter integer VALID_SUBSET_SAMPLES = 8192,
    parameter integer VALID_FULL_SAMPLES = 200000,
    parameter integer SAMPLE_IDX_WIDTH = 14,
    parameter integer UPDATE_IDX_WIDTH = 12,
    parameter integer VALID_INTERVAL = 10,
    parameter integer LR_PATIENCE = 3,
    parameter integer MAX_LR_DECAYS = 4,
    parameter integer SCALE_SHIFT_H = 9,
    parameter integer SCALE_SHIFT_O = 11,
    parameter integer LEAKY_DEN = 100,
    parameter integer BIAS_CORR_SHIFT = 16,
    parameter integer ETA_SHIFT = 16,
    // Adam eta is applied to master parameters that store quantized parameter
    // integers in Q16.  Convert eta=0.001 from real-parameter units into each
    // quantized integer domain: w scale 1/256, b1 scale 1/128, b2 scale 1/16.
    parameter integer ETA_Q16 = 16777,
    parameter integer ETA_Q16_B1 = 8389,
    parameter integer ETA_Q16_B2 = 1049,
    parameter X_TRAIN_FILE = "x_train_packed.mem",
    parameter Y_TRAIN_FILE = "y_train.mem",
    parameter W1_INIT_FILE = "w1_init.mem",
    parameter W2_INIT_FILE = "w2_init.mem",
    parameter B1_INIT_FILE = "b1_init.mem",
    parameter B2_INIT_FILE = "b2_init.mem",
    parameter BETA1_CORR_FILE = "beta1_corr_q16.mem",
    parameter BETA2_CORR_FILE = "beta2_corr_q16.mem"
) (
    input  wire clk,
    input  wire rst,
    input  wire start,
    input  wire validate_valid,
    input  wire [TOTAL_TAP*DATA_WIDTH-1:0] validate_x,
    input  wire [1:0] validate_y,
    output reg  busy,
    output reg  done,
    output reg  validate_busy,
    output reg  validate_done,
    output reg  validate_ready,
    output reg  [1:0] validate_phase,
    output reg  sample_done,
    output reg  batch_done,
    output reg  epoch_done,
    output reg  [SAMPLE_IDX_WIDTH-1:0] sample_index_done,
    output reg  [15:0] batch_count,
    output reg  [7:0] epoch_count,
    output reg  [31:0] sample_count,
    output reg  [31:0] valid_checked_count,
    output reg  [31:0] valid_symbol_error_count,
    output reg  [31:0] valid_bit_error_count,
    output reg  [31:0] best_bit_error_count,
    output reg  [31:0] best_symbol_error_count,
    output reg  [7:0] best_epoch,
    output reg  [7:0] lr_decay_count,
    output reg  [31:0] eta_q16_current,
    output reg  early_stop,
    output reg  [15:0] subset_validation_count,
    output reg  signed [15:0] output_before_q,
    output reg  signed [15:0] debug_delta2_q,
    output reg  signed [DATA_WIDTH-1:0] debug_hidden0_q,
    output reg  [63:0] mse_accum,
    output reg  [63:0] epoch_mse_last,
    output reg  [31:0] epoch_checksum,
    output reg  [63:0] cycle_count_last,
    output reg  [31:0] final_checksum
);
    localparam integer W1_DEPTH = TOTAL_TAP * N_HIDDEN;
    localparam integer INPUT_VEC_WIDTH = TOTAL_TAP * DATA_WIDTH;
    localparam integer W1_TAP_GROUPS = (TOTAL_TAP + LANES - 1) / LANES;
    localparam integer W1_BANK_DEPTH = N_HIDDEN * W1_TAP_GROUPS;

    localparam [5:0] S_IDLE             = 6'd0;
    localparam [5:0] S_CLEAR            = 6'd1;
    localparam [5:0] S_HIDDEN_INIT      = 6'd2;
    localparam [5:0] S_HIDDEN_MAC       = 6'd3;
    localparam [5:0] S_HIDDEN_STORE     = 6'd4;
    localparam [5:0] S_OUTPUT_INIT      = 6'd5;
    localparam [5:0] S_OUTPUT_MAC       = 6'd6;
    localparam [5:0] S_DELTA            = 6'd7;
    localparam [5:0] S_ACCUM_W2B1       = 6'd8;
    localparam [5:0] S_ACCUM_W1         = 6'd9;
    localparam [5:0] S_NEXT_SAMPLE      = 6'd10;
    localparam [5:0] S_UPDATE_LOAD      = 6'd11;
    localparam [5:0] S_UPDATE_MV        = 6'd12;
    localparam [5:0] S_UPDATE_SQRT_INIT = 6'd13;
    localparam [5:0] S_UPDATE_SQRT_STEP = 6'd14;
    localparam [5:0] S_UPDATE_DIV_INIT  = 6'd15;
    localparam [5:0] S_UPDATE_DIV_STEP  = 6'd16;
    localparam [5:0] S_UPDATE_FINISH    = 6'd17;
    localparam [5:0] S_NEXT_BATCH       = 6'd18;
    localparam [5:0] S_DONE             = 6'd19;
    localparam [5:0] S_VAL_WAIT         = 6'd20;
    localparam [5:0] S_BEST_SAVE        = 6'd21;
    localparam [5:0] S_BEST_RESTORE     = 6'd22;
    localparam [5:0] S_POST_SUBSET_VAL  = 6'd23;
    localparam [5:0] S_START_FULL_VAL   = 6'd24;

    localparam [1:0] VAL_NONE   = 2'd0;
    localparam [1:0] VAL_SUBSET = 2'd1;
    localparam [1:0] VAL_FULL   = 2'd2;

    localparam [1:0] UPD_B2 = 2'd0;
    localparam [1:0] UPD_W2 = 2'd1;
    localparam [1:0] UPD_B1 = 2'd2;
    localparam [1:0] UPD_W1 = 2'd3;

    reg [5:0] state;
    reg [SAMPLE_IDX_WIDTH-1:0] sample_idx;
    reg [9:0] sample_in_batch;
    reg [9:0] current_batch_size;
    reg [7:0] batch_idx;
    reg [7:0] epoch_idx;
    reg [7:0] epoch_since_valid;
    reg [7:0] no_improve_count;
    reg [UPDATE_IDX_WIDTH-1:0] update_step_idx;
    reg [31:0] eta_q16_current_b1;
    reg [31:0] eta_q16_current_b2;
    reg validate_mode;
    reg best_valid;
    reg [INPUT_VEC_WIDTH-1:0] validate_x_latched;
    reg [1:0] validate_y_latched;
    reg [31:0] active_valid_limit;
    reg [12:0] flat_idx;
    reg [7:0] hidden_idx;
    reg [7:0] tap_idx;
    reg [63:0] cycle_counter;
    reg signed [63:0] hidden_acc_scalar;
    reg signed [63:0] output_acc;
    reg signed [15:0] target_q;
    reg signed [15:0] delta2_q;
    reg signed [63:0] back_tmp;
    reg signed [63:0] grad_b2;
    reg [31:0] checksum_accum;
    reg [63:0] epoch_mse_work;
    reg [1:0] pred_class_tmp;
    reg [31:0] valid_symbol_next_tmp;
    reg [31:0] valid_bit_next_tmp;
    reg subset_improved_pending;

    (* ram_style = "block" *) reg [INPUT_VEC_WIDTH-1:0] x_rom [0:TRAIN_SAMPLES-1];
    (* ram_style = "block" *) reg [1:0] y_rom [0:TRAIN_SAMPLES-1];
    (* ram_style = "block" *) reg [31:0] beta1_corr_rom [0:NUM_EPOCHS*NUM_BATCHES-1];
    (* ram_style = "block" *) reg [31:0] beta2_corr_rom [0:NUM_EPOCHS*NUM_BATCHES-1];
    (* ram_style = "block" *) reg signed [DATA_WIDTH-1:0] w1_mem [0:W1_DEPTH-1];
    (* ram_style = "block" *) reg signed [MASTER_WIDTH-1:0] master_w1 [0:W1_DEPTH-1];
    (* ram_style = "block" *) reg signed [DATA_WIDTH-1:0] best_w1 [0:W1_DEPTH-1];
    (* ram_style = "block" *) reg signed [63:0] grad_w1 [0:W1_DEPTH-1];
    (* ram_style = "block" *) reg signed [STATE_WIDTH-1:0] m_w1 [0:W1_DEPTH-1];
    (* ram_style = "block" *) reg [STATE_WIDTH-1:0] v_w1 [0:W1_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank0  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank1  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank2  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank3  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank4  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank5  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank6  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank7  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank8  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank9  [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank10 [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank11 [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank12 [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank13 [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank14 [0:W1_BANK_DEPTH-1];
    (* ram_style = "distributed" *) reg signed [DATA_WIDTH-1:0] w1_fwd_bank15 [0:W1_BANK_DEPTH-1];

    reg signed [DATA_WIDTH-1:0] w2_mem [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] b1_mem [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] b2_mem [0:0];
    reg signed [MASTER_WIDTH-1:0] master_w2 [0:N_HIDDEN-1];
    reg signed [MASTER_WIDTH-1:0] master_b1 [0:N_HIDDEN-1];
    reg signed [MASTER_WIDTH-1:0] master_b2 [0:0];
    reg signed [DATA_WIDTH-1:0] best_w2 [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] best_b1 [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] best_b2 [0:0];
    reg signed [63:0] grad_w2 [0:N_HIDDEN-1];
    reg signed [63:0] grad_b1 [0:N_HIDDEN-1];
    reg signed [STATE_WIDTH-1:0] m_w2 [0:N_HIDDEN-1];
    reg signed [STATE_WIDTH-1:0] m_b1 [0:N_HIDDEN-1];
    reg signed [STATE_WIDTH-1:0] m_b2 [0:0];
    reg [STATE_WIDTH-1:0] v_w2 [0:N_HIDDEN-1];
    reg [STATE_WIDTH-1:0] v_b1 [0:N_HIDDEN-1];
    reg [STATE_WIDTH-1:0] v_b2 [0:0];
    reg signed [DATA_WIDTH-1:0] hidden_mem [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] z1_mem [0:N_HIDDEN-1];
    reg signed [63:0] back_base_mem [0:N_HIDDEN-1];

    reg signed [63:0] avg_tmp;
    reg signed [STATE_WIDTH-1:0] m_tmp;
    reg [STATE_WIDTH-1:0] v_tmp;
    reg signed [DATA_WIDTH-1:0] p_tmp;
    reg signed [MASTER_WIDTH-1:0] master_tmp;
    reg signed [63:0] delta_tmp;
    reg [31:0] checksum_tmp;
    reg [63:0] v_raw_tmp;
    reg signed [DATA_WIDTH-1:0] hidden_z_tmp;
    reg signed [DATA_WIDTH-1:0] hidden_act_tmp;
    reg signed [63:0] lane_sum_tmp;
    reg signed [63:0] lane_back_tmp;
    reg [7:0] lane_tap_idx;
    reg [7:0] lane_hidden_idx;
    reg [12:0] lane_flat_idx;
    reg [7:0] w1_bank_sel_tmp;
    reg [12:0] w1_bank_addr_tmp;
    reg [7:0] w1_hidden_calc_tmp;
    reg [7:0] w1_tap_calc_tmp;
    reg [7:0] w1_group_calc_tmp;

    reg [1:0] update_target;
    reg signed [DATA_WIDTH-1:0] upd_param_old;
    reg signed [MASTER_WIDTH-1:0] upd_master_old;
    reg signed [STATE_WIDTH-1:0] upd_m_old;
    reg [STATE_WIDTH-1:0] upd_v_old;
    reg signed [63:0] upd_grad_avg;
    reg signed [DATA_WIDTH-1:0] upd_param_next;
    reg signed [MASTER_WIDTH-1:0] upd_master_next;
    reg signed [STATE_WIDTH-1:0] upd_m_next;
    reg [STATE_WIDTH-1:0] upd_v_next;
    reg signed [63:0] upd_m_hat;
    reg [STATE_WIDTH-1:0] upd_v_hat;
    reg signed [63:0] upd_delta_signed;
    reg [31:0] sqrt_root;
    reg [4:0] sqrt_bit;
    reg [31:0] sqrt_trial_tmp;
    reg [31:0] sqrt_next_tmp;
    reg [63:0] sqrt_square_tmp;
    reg [63:0] div_abs_num;
    reg [31:0] div_denom;
    reg [63:0] div_quot;
    reg [63:0] div_rem;
    reg [5:0] div_bit;
    reg div_sign;
    reg signed [63:0] m_next_wide_tmp;
    reg [63:0] v_hat_raw_tmp;
    reg signed [63:0] resid_sum_tmp;
    reg [64:0] div_rem_shift_tmp;
    reg [63:0] div_rem_next_tmp;
    reg [63:0] div_quot_next_tmp;
    reg [31:0] eta_update_tmp;

    integer i;
    integer lane_i;

    initial begin
        $readmemb(X_TRAIN_FILE, x_rom);
        $readmemb(Y_TRAIN_FILE, y_rom);
        $readmemb(W1_INIT_FILE, w1_mem);
        $readmemb(W2_INIT_FILE, w2_mem);
        $readmemb(B1_INIT_FILE, b1_mem);
        $readmemb(B2_INIT_FILE, b2_mem);
        $readmemb(BETA1_CORR_FILE, beta1_corr_rom);
        $readmemb(BETA2_CORR_FILE, beta2_corr_rom);
        for (i = 0; i < W1_DEPTH; i = i + 1) begin
            master_w1[i] = {{(MASTER_WIDTH-DATA_WIDTH){w1_mem[i][DATA_WIDTH-1]}}, w1_mem[i]} <<< MASTER_SHIFT;
            best_w1[i] = w1_mem[i];
            grad_w1[i] = 64'sd0;
            m_w1[i] = {STATE_WIDTH{1'b0}};
            v_w1[i] = {STATE_WIDTH{1'b0}};
            case ((i % TOTAL_TAP) % LANES)
                0:  w1_fwd_bank0 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                1:  w1_fwd_bank1 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                2:  w1_fwd_bank2 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                3:  w1_fwd_bank3 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                4:  w1_fwd_bank4 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                5:  w1_fwd_bank5 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                6:  w1_fwd_bank6 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                7:  w1_fwd_bank7 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                8:  w1_fwd_bank8 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                9:  w1_fwd_bank9 [(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                10: w1_fwd_bank10[(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                11: w1_fwd_bank11[(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                12: w1_fwd_bank12[(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                13: w1_fwd_bank13[(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                14: w1_fwd_bank14[(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
                default: w1_fwd_bank15[(i / TOTAL_TAP) * W1_TAP_GROUPS + ((i % TOTAL_TAP) / LANES)] = w1_mem[i];
            endcase
        end
        for (i = 0; i < N_HIDDEN; i = i + 1) begin
            master_w2[i] = {{(MASTER_WIDTH-DATA_WIDTH){w2_mem[i][DATA_WIDTH-1]}}, w2_mem[i]} <<< MASTER_SHIFT;
            master_b1[i] = {{(MASTER_WIDTH-DATA_WIDTH){b1_mem[i][DATA_WIDTH-1]}}, b1_mem[i]} <<< MASTER_SHIFT;
            best_w2[i] = w2_mem[i];
            best_b1[i] = b1_mem[i];
            grad_w2[i] = 64'sd0;
            grad_b1[i] = 64'sd0;
            m_w2[i] = {STATE_WIDTH{1'b0}};
            m_b1[i] = {STATE_WIDTH{1'b0}};
            v_w2[i] = {STATE_WIDTH{1'b0}};
            v_b1[i] = {STATE_WIDTH{1'b0}};
            hidden_mem[i] = {DATA_WIDTH{1'b0}};
            z1_mem[i] = {DATA_WIDTH{1'b0}};
            back_base_mem[i] = 64'sd0;
        end
        master_b2[0] = {{(MASTER_WIDTH-DATA_WIDTH){b2_mem[0][DATA_WIDTH-1]}}, b2_mem[0]} <<< MASTER_SHIFT;
        best_b2[0] = b2_mem[0];
        m_b2[0] = {STATE_WIDTH{1'b0}};
        v_b2[0] = {STATE_WIDTH{1'b0}};
    end

    function signed [63:0] round_shift_signed;
        input signed [63:0] in_val;
        input integer shift_bits;
        reg signed [63:0] abs_val;
        reg signed [63:0] offset;
        begin
            offset = 64'sd1 <<< (shift_bits - 1);
            if (in_val >= 0)
                round_shift_signed = (in_val + offset) >>> shift_bits;
            else begin
                abs_val = -in_val;
                round_shift_signed = -((abs_val + offset) >>> shift_bits);
            end
        end
    endfunction

    function signed [63:0] round_div_signed_const;
        input signed [63:0] in_val;
        input integer denom;
        reg signed [63:0] abs_val;
        reg signed [63:0] offset;
        begin
            offset = denom / 2;
            if (in_val >= 0)
                round_div_signed_const = (in_val + offset) / denom;
            else begin
                abs_val = -in_val;
                round_div_signed_const = -((abs_val + offset) / denom);
            end
        end
    endfunction

    function [63:0] round_div_unsigned_const;
        input [63:0] in_val;
        input integer denom;
        begin
            round_div_unsigned_const = (in_val + (denom / 2)) / denom;
        end
    endfunction

    function signed [63:0] round_mul_shift_signed;
        input signed [63:0] in_val;
        input [31:0] mult;
        input integer shift_bits;
        reg signed [95:0] prod;
        reg signed [95:0] abs_prod;
        reg signed [95:0] offset;
        begin
            prod = in_val * $signed({1'b0, mult});
            offset = 96'sd1 <<< (shift_bits - 1);
            if (prod >= 0)
                round_mul_shift_signed = (prod + offset) >>> shift_bits;
            else begin
                abs_prod = -prod;
                round_mul_shift_signed = -((abs_prod + offset) >>> shift_bits);
            end
        end
    endfunction

    function [63:0] round_mul_shift_unsigned;
        input [63:0] in_val;
        input [31:0] mult;
        input integer shift_bits;
        reg [95:0] prod;
        begin
            prod = ({32'd0, in_val} * {64'd0, mult}) + (96'd1 << (shift_bits - 1));
            round_mul_shift_unsigned = (prod >> shift_bits);
        end
    endfunction

    function [31:0] beta1_bias_recip_q16;
        input [7:0] step_idx;
        begin
            case (step_idx)
                8'd1:  beta1_bias_recip_q16 = 32'd655360;
                8'd2:  beta1_bias_recip_q16 = 32'd344926;
                8'd3:  beta1_bias_recip_q16 = 32'd241830;
                8'd4:  beta1_bias_recip_q16 = 32'd190567;
                8'd5:  beta1_bias_recip_q16 = 32'd160035;
                8'd6:  beta1_bias_recip_q16 = 32'd139867;
                8'd7:  beta1_bias_recip_q16 = 32'd125619;
                8'd8:  beta1_bias_recip_q16 = 32'd115070;
                8'd9:  beta1_bias_recip_q16 = 32'd106984;
                8'd10: beta1_bias_recip_q16 = 32'd100620;
                8'd11: beta1_bias_recip_q16 = 32'd95507;
                8'd12: beta1_bias_recip_q16 = 32'd91330;
                8'd13: beta1_bias_recip_q16 = 32'd87872;
                8'd14: beta1_bias_recip_q16 = 32'd84976;
                8'd15: beta1_bias_recip_q16 = 32'd82528;
                8'd16: beta1_bias_recip_q16 = 32'd80442;
                default: beta1_bias_recip_q16 = 32'd65536;
            endcase
        end
    endfunction

    function [31:0] beta2_bias_recip_q16;
        input [7:0] step_idx;
        begin
            case (step_idx)
                8'd1:  beta2_bias_recip_q16 = 32'd65536000;
                8'd2:  beta2_bias_recip_q16 = 32'd32784392;
                8'd3:  beta2_bias_recip_q16 = 32'd21867193;
                8'd4:  beta2_bias_recip_q16 = 32'd16408596;
                8'd5:  beta2_bias_recip_q16 = 32'd13133441;
                8'd6:  beta2_bias_recip_q16 = 32'd10950005;
                8'd7:  beta2_bias_recip_q16 = 32'd9390410;
                8'd8:  beta2_bias_recip_q16 = 32'd8220715;
                8'd9:  beta2_bias_recip_q16 = 32'd7310953;
                8'd10: beta2_bias_recip_q16 = 32'd6583145;
                8'd11: beta2_bias_recip_q16 = 32'd5987667;
                8'd12: beta2_bias_recip_q16 = 32'd5491436;
                8'd13: beta2_bias_recip_q16 = 32'd5071549;
                8'd14: beta2_bias_recip_q16 = 32'd4711646;
                8'd15: beta2_bias_recip_q16 = 32'd4399732;
                8'd16: beta2_bias_recip_q16 = 32'd4126807;
                default: beta2_bias_recip_q16 = 32'd65536;
            endcase
        end
    endfunction

    function signed [63:0] trunc_div_signed;
        input signed [63:0] in_val;
        input [31:0] denom;
        reg signed [63:0] abs_val;
        begin
            if (in_val >= 0)
                trunc_div_signed = in_val / denom;
            else begin
                abs_val = -in_val;
                trunc_div_signed = -(abs_val / denom);
            end
        end
    endfunction

    function signed [DATA_WIDTH-1:0] sat_to_data;
        input signed [63:0] in_val;
        reg signed [63:0] vmax;
        reg signed [63:0] vmin;
        begin
            vmax = (64'sd1 <<< (DATA_WIDTH - 1)) - 1;
            vmin = -(64'sd1 <<< (DATA_WIDTH - 1));
            if (in_val > vmax)
                sat_to_data = {1'b0, {(DATA_WIDTH-1){1'b1}}};
            else if (in_val < vmin)
                sat_to_data = {1'b1, {(DATA_WIDTH-1){1'b0}}};
            else
                sat_to_data = in_val[DATA_WIDTH-1:0];
        end
    endfunction

    function signed [MASTER_WIDTH-1:0] sat_to_master;
        input signed [63:0] in_val;
        reg signed [63:0] vmax;
        reg signed [63:0] vmin;
        begin
            vmax = (64'sd1 <<< (MASTER_WIDTH - 1)) - 1;
            vmin = -(64'sd1 <<< (MASTER_WIDTH - 1));
            if (in_val > vmax)
                sat_to_master = {1'b0, {(MASTER_WIDTH-1){1'b1}}};
            else if (in_val < vmin)
                sat_to_master = {1'b1, {(MASTER_WIDTH-1){1'b0}}};
            else
                sat_to_master = in_val[MASTER_WIDTH-1:0];
        end
    endfunction

    function signed [DATA_WIDTH-1:0] master_to_data;
        input signed [MASTER_WIDTH-1:0] in_val;
        begin
            master_to_data = sat_to_data(round_shift_signed($signed(in_val), MASTER_SHIFT));
        end
    endfunction

    function signed [STATE_WIDTH-1:0] sat_to_state_signed;
        input signed [63:0] in_val;
        reg signed [63:0] vmax;
        reg signed [63:0] vmin;
        begin
            vmax = (64'sd1 <<< (STATE_WIDTH - 1)) - 1;
            vmin = -(64'sd1 <<< (STATE_WIDTH - 1));
            if (in_val > vmax)
                sat_to_state_signed = {1'b0, {(STATE_WIDTH-1){1'b1}}};
            else if (in_val < vmin)
                sat_to_state_signed = {1'b1, {(STATE_WIDTH-1){1'b0}}};
            else
                sat_to_state_signed = in_val[STATE_WIDTH-1:0];
        end
    endfunction

    function [STATE_WIDTH-1:0] sat_to_state_unsigned;
        input [63:0] in_val;
        begin
            if (in_val > {STATE_WIDTH{1'b1}})
                sat_to_state_unsigned = {STATE_WIDTH{1'b1}};
            else
                sat_to_state_unsigned = in_val[STATE_WIDTH-1:0];
        end
    endfunction

    function signed [ETA_ACC_WIDTH-1:0] sat_to_eta_acc_signed;
        input signed [63:0] in_val;
        reg signed [63:0] vmax;
        reg signed [63:0] vmin;
        begin
            vmax = (64'sd1 <<< (ETA_ACC_WIDTH - 1)) - 1;
            vmin = -(64'sd1 <<< (ETA_ACC_WIDTH - 1));
            if (in_val > vmax)
                sat_to_eta_acc_signed = {1'b0, {(ETA_ACC_WIDTH-1){1'b1}}};
            else if (in_val < vmin)
                sat_to_eta_acc_signed = {1'b1, {(ETA_ACC_WIDTH-1){1'b0}}};
            else
                sat_to_eta_acc_signed = in_val[ETA_ACC_WIDTH-1:0];
        end
    endfunction

    function [31:0] isqrt32;
        input [31:0] value;
        integer bit_idx;
        reg [31:0] trial;
        reg [31:0] root;
        begin
            root = 32'd0;
            for (bit_idx = 15; bit_idx >= 0; bit_idx = bit_idx - 1) begin
                trial = root | (32'd1 << bit_idx);
                if (trial * trial <= value)
                    root = trial;
            end
            isqrt32 = root;
        end
    endfunction

    function signed [15:0] signext_data16;
        input signed [DATA_WIDTH-1:0] in_val;
        begin
            signext_data16 = {{(16-DATA_WIDTH){in_val[DATA_WIDTH-1]}}, in_val};
        end
    endfunction

    function signed [15:0] target_from_class;
        input [1:0] cls;
        begin
            target_from_class = $signed({10'd0, cls, 4'd0});
        end
    endfunction

    function [1:0] class_from_output;
        input signed [15:0] out_q;
        begin
            if (out_q < 16'sd8)
                class_from_output = 2'd0;
            else if (out_q < 16'sd24)
                class_from_output = 2'd1;
            else if (out_q < 16'sd40)
                class_from_output = 2'd2;
            else
                class_from_output = 2'd3;
        end
    endfunction

    function [1:0] pam4_bit_error_count;
        input [1:0] a;
        input [1:0] b;
        reg [1:0] x;
        begin
            x = a ^ b;
            pam4_bit_error_count = {1'b0, x[0]} + {1'b0, x[1]};
        end
    endfunction

    function [63:0] square_signed16;
        input signed [15:0] in_val;
        reg signed [31:0] wide_val;
        reg signed [63:0] square_val;
        begin
            wide_val = in_val;
            square_val = wide_val * wide_val;
            square_signed16 = square_val[63:0];
        end
    endfunction

    function signed [63:0] abs64;
        input signed [63:0] in_val;
        begin
            abs64 = (in_val < 0) ? -in_val : in_val;
        end
    endfunction

    function [31:0] checksum_signed32;
        input [31:0] checksum;
        input signed [31:0] value;
        begin
            checksum_signed32 = checksum ^ value[31:0];
        end
    endfunction

    function [31:0] checksum_data;
        input [31:0] checksum;
        input signed [DATA_WIDTH-1:0] value;
        begin
            checksum_data = checksum ^ {{(32-DATA_WIDTH){value[DATA_WIDTH-1]}}, value};
        end
    endfunction

    function signed [DATA_WIDTH-1:0] get_w1_flat;
        input integer idx;
        begin
            get_w1_flat = w1_mem[idx];
        end
    endfunction

    function signed [DATA_WIDTH-1:0] get_w2_flat;
        input integer idx;
        begin
            get_w2_flat = w2_mem[idx];
        end
    endfunction

    function signed [DATA_WIDTH-1:0] get_b1_flat;
        input integer idx;
        begin
            get_b1_flat = b1_mem[idx];
        end
    endfunction

    function signed [DATA_WIDTH-1:0] read_w1_fwd_bank;
        input integer bank_idx;
        input integer bank_addr;
        begin
            case (bank_idx)
                0:  read_w1_fwd_bank = w1_fwd_bank0[bank_addr];
                1:  read_w1_fwd_bank = w1_fwd_bank1[bank_addr];
                2:  read_w1_fwd_bank = w1_fwd_bank2[bank_addr];
                3:  read_w1_fwd_bank = w1_fwd_bank3[bank_addr];
                4:  read_w1_fwd_bank = w1_fwd_bank4[bank_addr];
                5:  read_w1_fwd_bank = w1_fwd_bank5[bank_addr];
                6:  read_w1_fwd_bank = w1_fwd_bank6[bank_addr];
                7:  read_w1_fwd_bank = w1_fwd_bank7[bank_addr];
                8:  read_w1_fwd_bank = w1_fwd_bank8[bank_addr];
                9:  read_w1_fwd_bank = w1_fwd_bank9[bank_addr];
                10: read_w1_fwd_bank = w1_fwd_bank10[bank_addr];
                11: read_w1_fwd_bank = w1_fwd_bank11[bank_addr];
                12: read_w1_fwd_bank = w1_fwd_bank12[bank_addr];
                13: read_w1_fwd_bank = w1_fwd_bank13[bank_addr];
                14: read_w1_fwd_bank = w1_fwd_bank14[bank_addr];
                default: read_w1_fwd_bank = w1_fwd_bank15[bank_addr];
            endcase
        end
    endfunction

    function signed [STATE_WIDTH-1:0] get_m_w1_flat;
        input integer idx;
        begin
            get_m_w1_flat = m_w1[idx];
        end
    endfunction

    function [STATE_WIDTH-1:0] get_v_w1_flat;
        input integer idx;
        begin
            get_v_w1_flat = v_w1[idx];
        end
    endfunction

    function signed [STATE_WIDTH-1:0] get_m_w2_flat;
        input integer idx;
        begin
            get_m_w2_flat = m_w2[idx];
        end
    endfunction

    function [STATE_WIDTH-1:0] get_v_w2_flat;
        input integer idx;
        begin
            get_v_w2_flat = v_w2[idx];
        end
    endfunction

    function signed [STATE_WIDTH-1:0] get_m_b1_flat;
        input integer idx;
        begin
            get_m_b1_flat = m_b1[idx];
        end
    endfunction

    function [STATE_WIDTH-1:0] get_v_b1_flat;
        input integer idx;
        begin
            get_v_b1_flat = v_b1[idx];
        end
    endfunction

    task adam_update_one;
        input signed [DATA_WIDTH-1:0] param_old;
        input signed [STATE_WIDTH-1:0] m_old;
        input [STATE_WIDTH-1:0] v_old;
        input signed [63:0] grad_avg;
        output signed [DATA_WIDTH-1:0] param_next;
        output signed [STATE_WIDTH-1:0] m_next;
        output [STATE_WIDTH-1:0] v_next;
        reg [63:0] v_raw;
        reg [31:0] denom;
        reg signed [63:0] delta;
        begin
            m_next = sat_to_state_signed(round_div_signed_const($signed(m_old) * 64'sd9 + grad_avg, 10));
            v_raw = round_div_unsigned_const(({32'd0, v_old} * 64'd999) + (abs64(grad_avg) * abs64(grad_avg)), 1000);
            v_next = sat_to_state_unsigned(v_raw);
            denom = isqrt32(v_next) + 32'd1;
            delta = trunc_div_signed($signed(m_next), denom);
            param_next = sat_to_data($signed(param_old) - delta);
        end
    endtask

    always @(posedge clk) begin
        if (rst) begin
            state <= S_IDLE;
            busy <= 1'b0;
            done <= 1'b0;
            validate_busy <= 1'b0;
            validate_done <= 1'b0;
            validate_ready <= 1'b0;
            validate_phase <= VAL_NONE;
            sample_done <= 1'b0;
            batch_done <= 1'b0;
            epoch_done <= 1'b0;
            sample_index_done <= {SAMPLE_IDX_WIDTH{1'b0}};
            batch_count <= 16'd0;
            epoch_count <= 8'd0;
            sample_count <= 32'd0;
            valid_checked_count <= 32'd0;
            valid_symbol_error_count <= 32'd0;
            valid_bit_error_count <= 32'd0;
            best_bit_error_count <= 32'hFFFFFFFF;
            best_symbol_error_count <= 32'hFFFFFFFF;
            best_epoch <= 8'd0;
            lr_decay_count <= 8'd0;
            eta_q16_current <= ETA_Q16;
            eta_q16_current_b1 <= ETA_Q16_B1;
            eta_q16_current_b2 <= ETA_Q16_B2;
            early_stop <= 1'b0;
            subset_validation_count <= 16'd0;
            output_before_q <= 16'sd0;
            debug_delta2_q <= 16'sd0;
            debug_hidden0_q <= {DATA_WIDTH{1'b0}};
            mse_accum <= 64'd0;
            epoch_mse_last <= 64'd0;
            epoch_checksum <= 32'd0;
            cycle_count_last <= 64'd0;
            final_checksum <= 32'd0;
            cycle_counter <= 64'd0;
            sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
            sample_in_batch <= 10'd0;
            current_batch_size <= BATCH_SIZE;
            batch_idx <= 8'd0;
            epoch_idx <= 8'd0;
            epoch_since_valid <= 8'd0;
            no_improve_count <= 8'd0;
            update_step_idx <= 8'd0;
            validate_mode <= 1'b0;
            best_valid <= 1'b0;
            validate_x_latched <= {INPUT_VEC_WIDTH{1'b0}};
            validate_y_latched <= 2'd0;
            active_valid_limit <= 32'd0;
            flat_idx <= 13'd0;
            hidden_idx <= 8'd0;
            tap_idx <= 8'd0;
            hidden_acc_scalar <= 64'sd0;
            output_acc <= 64'sd0;
            target_q <= 16'sd0;
            delta2_q <= 16'sd0;
            back_tmp <= 64'sd0;
            grad_b2 <= 64'sd0;
            checksum_accum <= 32'd0;
            epoch_mse_work <= 64'd0;
            pred_class_tmp <= 2'd0;
            valid_symbol_next_tmp <= 32'd0;
            valid_bit_next_tmp <= 32'd0;
            subset_improved_pending <= 1'b0;
            update_target <= UPD_B2;
            upd_param_old <= {DATA_WIDTH{1'b0}};
            upd_master_old <= {MASTER_WIDTH{1'b0}};
            upd_m_old <= {STATE_WIDTH{1'b0}};
            upd_v_old <= {STATE_WIDTH{1'b0}};
            upd_grad_avg <= 64'sd0;
            upd_param_next <= {DATA_WIDTH{1'b0}};
            upd_master_next <= {MASTER_WIDTH{1'b0}};
            upd_m_next <= {STATE_WIDTH{1'b0}};
            upd_v_next <= {STATE_WIDTH{1'b0}};
            upd_m_hat <= 64'sd0;
            upd_v_hat <= {STATE_WIDTH{1'b0}};
            upd_delta_signed <= 64'sd0;
            sqrt_root <= 32'd0;
            sqrt_bit <= 5'd0;
            div_abs_num <= 64'd0;
            div_denom <= 32'd1;
            div_quot <= 64'd0;
            div_rem <= 64'd0;
            div_bit <= 6'd0;
            div_sign <= 1'b0;
            eta_update_tmp <= 32'd0;
        end else begin
            done <= 1'b0;
            sample_done <= 1'b0;
            batch_done <= 1'b0;
            epoch_done <= 1'b0;
            if (busy)
                cycle_counter <= cycle_counter + 64'd1;

            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        busy <= 1'b1;
                        sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
                        sample_in_batch <= 10'd0;
                        current_batch_size <= BATCH_SIZE;
                        batch_idx <= 8'd0;
                        epoch_idx <= 8'd0;
                        epoch_since_valid <= 8'd0;
                        no_improve_count <= 8'd0;
                        batch_count <= 16'd0;
                        epoch_count <= 8'd0;
                        sample_count <= 32'd0;
                        valid_checked_count <= 32'd0;
                        valid_symbol_error_count <= 32'd0;
                        valid_bit_error_count <= 32'd0;
                        best_bit_error_count <= 32'hFFFFFFFF;
                        best_symbol_error_count <= 32'hFFFFFFFF;
                        best_epoch <= 8'd0;
                        lr_decay_count <= 8'd0;
                        eta_q16_current <= ETA_Q16;
                        eta_q16_current_b1 <= ETA_Q16_B1;
                        eta_q16_current_b2 <= ETA_Q16_B2;
                        early_stop <= 1'b0;
                        subset_validation_count <= 16'd0;
                        best_valid <= 1'b0;
                        validate_phase <= VAL_NONE;
                        validate_busy <= 1'b0;
                        validate_done <= 1'b0;
                        validate_ready <= 1'b0;
                        active_valid_limit <= 32'd0;
                        mse_accum <= 64'd0;
                        epoch_mse_last <= 64'd0;
                        epoch_checksum <= 32'd0;
                        epoch_mse_work <= 64'd0;
                        cycle_counter <= 64'd0;
                        flat_idx <= 13'd0;
                        grad_b2 <= 64'sd0;
                        state <= S_CLEAR;
                    end
                end

                S_CLEAR: begin
                    grad_w1[flat_idx] <= 64'sd0;
                    if (flat_idx < N_HIDDEN) begin
                        grad_w2[flat_idx] <= 64'sd0;
                        grad_b1[flat_idx] <= 64'sd0;
                    end
                    if (flat_idx == W1_DEPTH - 1) begin
                        flat_idx <= 13'd0;
                        hidden_idx <= 8'd0;
                        tap_idx <= 8'd0;
                        hidden_acc_scalar <= 64'sd0;
                        state <= S_HIDDEN_INIT;
                    end else begin
                        flat_idx <= flat_idx + 13'd1;
                    end
                end

                S_HIDDEN_INIT: begin
                    hidden_idx <= 8'd0;
                    tap_idx <= 8'd0;
                    hidden_acc_scalar <= 64'sd0;
                    state <= S_HIDDEN_MAC;
                end

                S_HIDDEN_MAC: begin
                    lane_sum_tmp = 64'sd0;
                    for (lane_i = 0; lane_i < LANES; lane_i = lane_i + 1) begin
                        lane_tap_idx = tap_idx + lane_i;
                        if (lane_tap_idx < TOTAL_TAP) begin
                            w1_bank_addr_tmp = hidden_idx * W1_TAP_GROUPS + (lane_tap_idx / LANES);
                            lane_sum_tmp = lane_sum_tmp
                                + ($signed(read_w1_fwd_bank(lane_i, w1_bank_addr_tmp))
                                *  $signed(validate_mode ? validate_x_latched[DATA_WIDTH*lane_tap_idx +: DATA_WIDTH]
                                                         : x_rom[sample_idx][DATA_WIDTH*lane_tap_idx +: DATA_WIDTH]));
                        end
                    end
                    hidden_acc_scalar <= hidden_acc_scalar + lane_sum_tmp;
                    if (tap_idx + LANES >= TOTAL_TAP)
                        state <= S_HIDDEN_STORE;
                    else
                        tap_idx <= tap_idx + LANES;
                end

                S_HIDDEN_STORE: begin
                    hidden_z_tmp = sat_to_data(round_shift_signed(hidden_acc_scalar, SCALE_SHIFT_H) + $signed(b1_mem[hidden_idx]));
                    if (hidden_z_tmp < 0)
                        hidden_act_tmp = sat_to_data(round_div_signed_const($signed(hidden_z_tmp), LEAKY_DEN));
                    else
                        hidden_act_tmp = hidden_z_tmp;

                    z1_mem[hidden_idx] <= hidden_z_tmp;
                    hidden_mem[hidden_idx] <= hidden_act_tmp;

                    if (hidden_idx == N_HIDDEN - 1) begin
                        hidden_idx <= 8'd0;
                        output_acc <= 64'sd0;
                        state <= S_OUTPUT_INIT;
                    end else begin
                        hidden_idx <= hidden_idx + 8'd1;
                        tap_idx <= 8'd0;
                        hidden_acc_scalar <= 64'sd0;
                        state <= S_HIDDEN_MAC;
                    end
                end

                S_OUTPUT_INIT: begin
                    hidden_idx <= 8'd0;
                    output_acc <= 64'sd0;
                    state <= S_OUTPUT_MAC;
                end

                S_OUTPUT_MAC: begin
                    lane_sum_tmp = 64'sd0;
                    for (lane_i = 0; lane_i < LANES; lane_i = lane_i + 1) begin
                        lane_hidden_idx = hidden_idx + lane_i;
                        if (lane_hidden_idx < N_HIDDEN)
                            lane_sum_tmp = lane_sum_tmp + ($signed(hidden_mem[lane_hidden_idx]) * $signed(w2_mem[lane_hidden_idx]));
                    end
                    output_acc <= output_acc + lane_sum_tmp;
                    if (hidden_idx + LANES >= N_HIDDEN) begin
                        target_q <= target_from_class(validate_mode ? validate_y_latched : y_rom[sample_idx]);
                        state <= S_DELTA;
                    end else begin
                        hidden_idx <= hidden_idx + LANES;
                    end
                end

                S_DELTA: begin
                    output_before_q <= signext_data16(sat_to_data(round_shift_signed(output_acc, SCALE_SHIFT_O) + $signed(b2_mem[0])));
                    delta2_q <= signext_data16(sat_to_data(round_shift_signed(output_acc, SCALE_SHIFT_O) + $signed(b2_mem[0]))) - target_q;
                    debug_delta2_q <= signext_data16(sat_to_data(round_shift_signed(output_acc, SCALE_SHIFT_O) + $signed(b2_mem[0]))) - target_q;
                    debug_hidden0_q <= hidden_mem[0];
                    if (validate_mode) begin
                        pred_class_tmp = class_from_output(signext_data16(sat_to_data(round_shift_signed(output_acc, SCALE_SHIFT_O) + $signed(b2_mem[0]))));
                        valid_symbol_next_tmp = valid_symbol_error_count + ((pred_class_tmp != validate_y_latched) ? 32'd1 : 32'd0);
                        valid_bit_next_tmp = valid_bit_error_count + pam4_bit_error_count(pred_class_tmp, validate_y_latched);
                        valid_checked_count <= valid_checked_count + 32'd1;
                        valid_symbol_error_count <= valid_symbol_next_tmp;
                        valid_bit_error_count <= valid_bit_next_tmp;
                        if (valid_checked_count == active_valid_limit - 1) begin
                            validate_busy <= 1'b0;
                            validate_done <= 1'b1;
                            validate_ready <= 1'b0;
                            validate_mode <= 1'b0;
                            if (validate_phase == VAL_SUBSET) begin
                                subset_validation_count <= subset_validation_count + 16'd1;
                                if (!best_valid || valid_bit_next_tmp < best_bit_error_count) begin
                                    best_valid <= 1'b1;
                                    subset_improved_pending <= 1'b1;
                                    best_bit_error_count <= valid_bit_next_tmp;
                                    best_symbol_error_count <= valid_symbol_next_tmp;
                                    best_epoch <= epoch_count;
                                    no_improve_count <= 8'd0;
                                    flat_idx <= 13'd0;
                                    state <= S_BEST_SAVE;
                                end else begin
                                    subset_improved_pending <= 1'b0;
                                    if (no_improve_count == LR_PATIENCE - 1) begin
                                        no_improve_count <= 8'd0;
                                        if (lr_decay_count < MAX_LR_DECAYS) begin
                                            lr_decay_count <= lr_decay_count + 8'd1;
                                            eta_q16_current <= eta_q16_current >> 1;
                                            eta_q16_current_b1 <= eta_q16_current_b1 >> 1;
                                            eta_q16_current_b2 <= eta_q16_current_b2 >> 1;
                                            state <= S_POST_SUBSET_VAL;
                                        end else begin
                                            early_stop <= 1'b1;
                                            flat_idx <= 13'd0;
                                            state <= S_BEST_RESTORE;
                                        end
                                    end else begin
                                        no_improve_count <= no_improve_count + 8'd1;
                                        state <= S_POST_SUBSET_VAL;
                                    end
                                end
                            end else begin
                                validate_phase <= VAL_NONE;
                                busy <= 1'b0;
                                done <= 1'b1;
                                cycle_count_last <= cycle_counter;
                                state <= S_DONE;
                            end
                        end else begin
                            validate_ready <= 1'b1;
                            state <= S_VAL_WAIT;
                        end
                    end else begin
                        mse_accum <= mse_accum + square_signed16(signext_data16(sat_to_data(round_shift_signed(output_acc, SCALE_SHIFT_O) + $signed(b2_mem[0]))) - target_q);
                        epoch_mse_work <= epoch_mse_work + square_signed16(signext_data16(sat_to_data(round_shift_signed(output_acc, SCALE_SHIFT_O) + $signed(b2_mem[0]))) - target_q);
                        grad_b2 <= grad_b2 + $signed(signext_data16(sat_to_data(round_shift_signed(output_acc, SCALE_SHIFT_O) + $signed(b2_mem[0]))) - target_q);
                        hidden_idx <= 8'd0;
                        state <= S_ACCUM_W2B1;
                    end
                end

                S_ACCUM_W2B1: begin
                    for (lane_i = 0; lane_i < LANES; lane_i = lane_i + 1) begin
                        lane_hidden_idx = hidden_idx + lane_i;
                        if (lane_hidden_idx < N_HIDDEN) begin
                            grad_w2[lane_hidden_idx] <= grad_w2[lane_hidden_idx]
                                + ($signed(delta2_q) * $signed(hidden_mem[lane_hidden_idx]));
                            lane_back_tmp = $signed(w2_mem[lane_hidden_idx]) * $signed(delta2_q);
                            if (z1_mem[lane_hidden_idx] < 0)
                                lane_back_tmp = round_div_signed_const(lane_back_tmp, LEAKY_DEN);
                            back_base_mem[lane_hidden_idx] <= lane_back_tmp;
                            grad_b1[lane_hidden_idx] <= grad_b1[lane_hidden_idx] + lane_back_tmp;
                        end
                    end

                    if (hidden_idx + LANES >= N_HIDDEN) begin
                        hidden_idx <= 8'd0;
                        tap_idx <= 8'd0;
                        state <= S_ACCUM_W1;
                    end else begin
                        hidden_idx <= hidden_idx + LANES;
                    end
                end

                S_ACCUM_W1: begin
                    grad_w1[hidden_idx * TOTAL_TAP + tap_idx] <= grad_w1[hidden_idx * TOTAL_TAP + tap_idx]
                        + ($signed(back_base_mem[hidden_idx]) * $signed(x_rom[sample_idx][DATA_WIDTH*tap_idx +: DATA_WIDTH]));
                    if (tap_idx == TOTAL_TAP - 1) begin
                        tap_idx <= 8'd0;
                        if (hidden_idx == N_HIDDEN - 1) begin
                            hidden_idx <= 8'd0;
                            state <= S_NEXT_SAMPLE;
                        end else begin
                            hidden_idx <= hidden_idx + 8'd1;
                        end
                    end else begin
                        tap_idx <= tap_idx + 8'd1;
                    end
                end

                S_NEXT_SAMPLE: begin
                    sample_done <= 1'b1;
                    sample_index_done <= sample_idx;
                    sample_count <= sample_count + 32'd1;
                    if (sample_in_batch == current_batch_size - 1) begin
                        checksum_accum <= 32'd0;
                        update_target <= UPD_B2;
                        update_step_idx <= (epoch_idx * NUM_BATCHES) + batch_idx + 8'd1;
                        state <= S_UPDATE_LOAD;
                    end else begin
                        sample_idx <= sample_idx + {{(SAMPLE_IDX_WIDTH-1){1'b0}}, 1'b1};
                        sample_in_batch <= sample_in_batch + 10'd1;
                        state <= S_HIDDEN_INIT;
                    end
                end

                S_UPDATE_LOAD: begin
                    case (update_target)
                        UPD_B2: begin
                            upd_param_old <= b2_mem[0];
                            upd_master_old <= master_b2[0];
                            upd_m_old <= m_b2[0];
                            upd_v_old <= v_b2[0];
                            upd_grad_avg <= round_div_signed_const(grad_b2, current_batch_size);
                        end
                        UPD_W2: begin
                            upd_param_old <= w2_mem[hidden_idx];
                            upd_master_old <= master_w2[hidden_idx];
                            upd_m_old <= m_w2[hidden_idx];
                            upd_v_old <= v_w2[hidden_idx];
                            upd_grad_avg <= round_div_signed_const(grad_w2[hidden_idx], current_batch_size);
                        end
                        UPD_B1: begin
                            upd_param_old <= b1_mem[hidden_idx];
                            upd_master_old <= master_b1[hidden_idx];
                            upd_m_old <= m_b1[hidden_idx];
                            upd_v_old <= v_b1[hidden_idx];
                            upd_grad_avg <= round_div_signed_const(grad_b1[hidden_idx], current_batch_size);
                        end
                        default: begin
                            upd_param_old <= w1_mem[flat_idx];
                            upd_master_old <= master_w1[flat_idx];
                            upd_m_old <= m_w1[flat_idx];
                            upd_v_old <= v_w1[flat_idx];
                            upd_grad_avg <= round_div_signed_const(grad_w1[flat_idx], current_batch_size);
                        end
                    endcase
                    state <= S_UPDATE_MV;
                end

                S_UPDATE_MV: begin
                    m_next_wide_tmp = round_div_signed_const($signed(upd_m_old) * 64'sd9 + upd_grad_avg, 10);
                    upd_m_next <= sat_to_state_signed(m_next_wide_tmp);
                    v_raw_tmp = round_div_unsigned_const(({32'd0, upd_v_old} * 64'd999) + (abs64(upd_grad_avg) * abs64(upd_grad_avg)), 1000);
                    upd_v_next <= sat_to_state_unsigned(v_raw_tmp);
                    upd_m_hat <= round_mul_shift_signed($signed(sat_to_state_signed(m_next_wide_tmp)), beta1_corr_rom[update_step_idx - 1], BIAS_CORR_SHIFT);
                    v_hat_raw_tmp = round_mul_shift_unsigned({32'd0, sat_to_state_unsigned(v_raw_tmp)}, beta2_corr_rom[update_step_idx - 1], BIAS_CORR_SHIFT);
                    upd_v_hat <= sat_to_state_unsigned(v_hat_raw_tmp);
                    state <= S_UPDATE_SQRT_INIT;
                end

                S_UPDATE_SQRT_INIT: begin
                    sqrt_root <= 32'd0;
                    sqrt_bit <= 5'd15;
                    state <= S_UPDATE_SQRT_STEP;
                end

                S_UPDATE_SQRT_STEP: begin
                    sqrt_trial_tmp = sqrt_root | (32'd1 << sqrt_bit);
                    sqrt_square_tmp = sqrt_trial_tmp * sqrt_trial_tmp;
                    if (sqrt_square_tmp <= {32'd0, upd_v_hat})
                        sqrt_next_tmp = sqrt_trial_tmp;
                    else
                        sqrt_next_tmp = sqrt_root;

                    sqrt_root <= sqrt_next_tmp;
                    if (sqrt_bit == 5'd0) begin
                        div_denom <= sqrt_next_tmp + 32'd1;
                        state <= S_UPDATE_DIV_INIT;
                    end else begin
                        sqrt_bit <= sqrt_bit - 5'd1;
                    end
                end

                S_UPDATE_DIV_INIT: begin
                    case (update_target)
                        UPD_B2: eta_update_tmp = eta_q16_current_b2;
                        UPD_B1: eta_update_tmp = eta_q16_current_b1;
                        default: eta_update_tmp = eta_q16_current;
                    endcase
                    m_next_wide_tmp = $signed(upd_m_hat) * eta_update_tmp;
                    div_sign <= (m_next_wide_tmp < 0);
                    if (m_next_wide_tmp < 0)
                        div_abs_num <= -m_next_wide_tmp;
                    else
                        div_abs_num <= m_next_wide_tmp;
                    div_quot <= 64'd0;
                    div_rem <= 64'd0;
                    div_bit <= 6'd31;
                    state <= S_UPDATE_DIV_STEP;
                end

                S_UPDATE_DIV_STEP: begin
                    div_rem_shift_tmp = {div_rem[63:0], div_abs_num[div_bit]};
                    div_quot_next_tmp = div_quot;
                    if (div_rem_shift_tmp >= {33'd0, div_denom}) begin
                        div_rem_next_tmp = div_rem_shift_tmp[63:0] - {32'd0, div_denom};
                        div_quot_next_tmp = div_quot | (64'd1 << div_bit);
                    end else begin
                        div_rem_next_tmp = div_rem_shift_tmp[63:0];
                    end

                    div_rem <= div_rem_next_tmp;
                    div_quot <= div_quot_next_tmp;
                    if (div_bit == 6'd0) begin
                        if (div_sign)
                            upd_delta_signed <= -$signed(div_quot_next_tmp);
                        else
                            upd_delta_signed <= $signed(div_quot_next_tmp);
                        state <= S_UPDATE_FINISH;
                    end else begin
                        div_bit <= div_bit - 6'd1;
                    end
                end

                S_UPDATE_FINISH: begin
                    master_tmp = sat_to_master($signed(upd_master_old) - upd_delta_signed);
                    p_tmp = master_to_data(master_tmp);
                    m_tmp = upd_m_next;
                    v_tmp = upd_v_next;
                    case (update_target)
                        UPD_B2: begin
                            b2_mem[0] <= p_tmp;
                            master_b2[0] <= master_tmp;
                            m_b2[0] <= m_tmp;
                            v_b2[0] <= v_tmp;
                            checksum_accum <= checksum_signed32(checksum_data(32'd0, p_tmp) ^ m_tmp ^ v_tmp, master_tmp);
                            grad_b2 <= 64'sd0;
                            hidden_idx <= 8'd0;
                            update_target <= UPD_W2;
                            state <= S_UPDATE_LOAD;
                        end
                        UPD_W2: begin
                            w2_mem[hidden_idx] <= p_tmp;
                            master_w2[hidden_idx] <= master_tmp;
                            m_w2[hidden_idx] <= m_tmp;
                            v_w2[hidden_idx] <= v_tmp;
                            checksum_accum <= checksum_signed32(checksum_data(checksum_signed32(checksum_accum, m_tmp), p_tmp) ^ v_tmp, master_tmp);
                            grad_w2[hidden_idx] <= 64'sd0;
                            update_target <= UPD_B1;
                            state <= S_UPDATE_LOAD;
                        end
                        UPD_B1: begin
                            b1_mem[hidden_idx] <= p_tmp;
                            master_b1[hidden_idx] <= master_tmp;
                            m_b1[hidden_idx] <= m_tmp;
                            v_b1[hidden_idx] <= v_tmp;
                            checksum_accum <= checksum_signed32(checksum_data(checksum_signed32(checksum_accum, m_tmp), p_tmp) ^ v_tmp, master_tmp);
                            grad_b1[hidden_idx] <= 64'sd0;
                            if (hidden_idx == N_HIDDEN - 1) begin
                                flat_idx <= 13'd0;
                                update_target <= UPD_W1;
                            end else begin
                                hidden_idx <= hidden_idx + 8'd1;
                                update_target <= UPD_W2;
                            end
                            state <= S_UPDATE_LOAD;
                        end
                        default: begin
                            w1_mem[flat_idx] <= p_tmp;
                            master_w1[flat_idx] <= master_tmp;
                            m_w1[flat_idx] <= m_tmp;
                            v_w1[flat_idx] <= v_tmp;
                            w1_hidden_calc_tmp = flat_idx / TOTAL_TAP;
                            w1_tap_calc_tmp = flat_idx - (w1_hidden_calc_tmp * TOTAL_TAP);
                            w1_bank_sel_tmp = w1_tap_calc_tmp % LANES;
                            w1_group_calc_tmp = w1_tap_calc_tmp / LANES;
                            w1_bank_addr_tmp = w1_hidden_calc_tmp * W1_TAP_GROUPS + w1_group_calc_tmp;
                            case (w1_bank_sel_tmp)
                                0:  w1_fwd_bank0[w1_bank_addr_tmp] <= p_tmp;
                                1:  w1_fwd_bank1[w1_bank_addr_tmp] <= p_tmp;
                                2:  w1_fwd_bank2[w1_bank_addr_tmp] <= p_tmp;
                                3:  w1_fwd_bank3[w1_bank_addr_tmp] <= p_tmp;
                                4:  w1_fwd_bank4[w1_bank_addr_tmp] <= p_tmp;
                                5:  w1_fwd_bank5[w1_bank_addr_tmp] <= p_tmp;
                                6:  w1_fwd_bank6[w1_bank_addr_tmp] <= p_tmp;
                                7:  w1_fwd_bank7[w1_bank_addr_tmp] <= p_tmp;
                                8:  w1_fwd_bank8[w1_bank_addr_tmp] <= p_tmp;
                                9:  w1_fwd_bank9[w1_bank_addr_tmp] <= p_tmp;
                                10: w1_fwd_bank10[w1_bank_addr_tmp] <= p_tmp;
                                11: w1_fwd_bank11[w1_bank_addr_tmp] <= p_tmp;
                                12: w1_fwd_bank12[w1_bank_addr_tmp] <= p_tmp;
                                13: w1_fwd_bank13[w1_bank_addr_tmp] <= p_tmp;
                                14: w1_fwd_bank14[w1_bank_addr_tmp] <= p_tmp;
                                default: w1_fwd_bank15[w1_bank_addr_tmp] <= p_tmp;
                            endcase
                            grad_w1[flat_idx] <= 64'sd0;
                            checksum_accum <= checksum_signed32(checksum_data(checksum_signed32(checksum_accum, m_tmp), p_tmp) ^ v_tmp, master_tmp);
                            if (flat_idx == W1_DEPTH - 1) begin
                                state <= S_NEXT_BATCH;
                            end else begin
                                flat_idx <= flat_idx + 13'd1;
                                state <= S_UPDATE_LOAD;
                            end
                        end
                    endcase
                end

                S_NEXT_BATCH: begin
                    batch_done <= 1'b1;
                    batch_count <= batch_count + 16'd1;
                    final_checksum <= checksum_accum;
                    if (batch_idx == NUM_BATCHES - 1) begin
                        epoch_done <= 1'b1;
                        epoch_count <= epoch_count + 8'd1;
                        epoch_mse_last <= epoch_mse_work;
                        epoch_checksum <= checksum_accum;
                        if (epoch_idx == NUM_EPOCHS - 1) begin
                            flat_idx <= 13'd0;
                            state <= S_BEST_RESTORE;
                        end else begin
                            epoch_idx <= epoch_idx + 8'd1;
                            batch_idx <= 8'd0;
                            sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
                            sample_in_batch <= 10'd0;
                            current_batch_size <= BATCH_SIZE;
                            epoch_mse_work <= 64'd0;
                            if (epoch_since_valid == VALID_INTERVAL - 1) begin
                                epoch_since_valid <= 8'd0;
                                validate_busy <= 1'b1;
                                validate_done <= 1'b0;
                                validate_ready <= 1'b1;
                                validate_mode <= 1'b1;
                                validate_phase <= VAL_SUBSET;
                                active_valid_limit <= VALID_SUBSET_SAMPLES;
                                valid_checked_count <= 32'd0;
                                valid_symbol_error_count <= 32'd0;
                                valid_bit_error_count <= 32'd0;
                                state <= S_VAL_WAIT;
                            end else begin
                                epoch_since_valid <= epoch_since_valid + 8'd1;
                                state <= S_HIDDEN_INIT;
                            end
                        end
                    end else begin
                        batch_idx <= batch_idx + 8'd1;
                        sample_idx <= sample_idx + {{(SAMPLE_IDX_WIDTH-1){1'b0}}, 1'b1};
                        sample_in_batch <= 10'd0;
                        if (batch_idx == NUM_BATCHES - 2)
                            current_batch_size <= LAST_BATCH_SIZE;
                        else
                            current_batch_size <= BATCH_SIZE;
                        state <= S_HIDDEN_INIT;
                    end
                end

                S_DONE: begin
                    done <= 1'b1;
                    busy <= 1'b0;
                end

                S_VAL_WAIT: begin
                    validate_ready <= 1'b1;
                    if (validate_valid) begin
                        validate_x_latched <= validate_x;
                        validate_y_latched <= validate_y;
                        validate_ready <= 1'b0;
                        validate_mode <= 1'b1;
                        hidden_idx <= 8'd0;
                        tap_idx <= 8'd0;
                        hidden_acc_scalar <= 64'sd0;
                        state <= S_HIDDEN_INIT;
                    end
                end

                S_BEST_SAVE: begin
                    best_w1[flat_idx] <= w1_mem[flat_idx];
                    if (flat_idx < N_HIDDEN) begin
                        best_w2[flat_idx] <= w2_mem[flat_idx];
                        best_b1[flat_idx] <= b1_mem[flat_idx];
                    end
                    if (flat_idx == 13'd0)
                        best_b2[0] <= b2_mem[0];

                    if (flat_idx == W1_DEPTH - 1) begin
                        flat_idx <= 13'd0;
                        state <= S_POST_SUBSET_VAL;
                    end else begin
                        flat_idx <= flat_idx + 13'd1;
                    end
                end

                S_BEST_RESTORE: begin
                    w1_mem[flat_idx] <= best_w1[flat_idx];
                    master_w1[flat_idx] <= {{(MASTER_WIDTH-DATA_WIDTH){best_w1[flat_idx][DATA_WIDTH-1]}}, best_w1[flat_idx]} <<< MASTER_SHIFT;
                    w1_hidden_calc_tmp = flat_idx / TOTAL_TAP;
                    w1_tap_calc_tmp = flat_idx - (w1_hidden_calc_tmp * TOTAL_TAP);
                    w1_bank_sel_tmp = w1_tap_calc_tmp % LANES;
                    w1_group_calc_tmp = w1_tap_calc_tmp / LANES;
                    w1_bank_addr_tmp = w1_hidden_calc_tmp * W1_TAP_GROUPS + w1_group_calc_tmp;
                    case (w1_bank_sel_tmp)
                        0:  w1_fwd_bank0[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        1:  w1_fwd_bank1[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        2:  w1_fwd_bank2[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        3:  w1_fwd_bank3[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        4:  w1_fwd_bank4[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        5:  w1_fwd_bank5[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        6:  w1_fwd_bank6[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        7:  w1_fwd_bank7[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        8:  w1_fwd_bank8[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        9:  w1_fwd_bank9[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        10: w1_fwd_bank10[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        11: w1_fwd_bank11[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        12: w1_fwd_bank12[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        13: w1_fwd_bank13[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        14: w1_fwd_bank14[w1_bank_addr_tmp] <= best_w1[flat_idx];
                        default: w1_fwd_bank15[w1_bank_addr_tmp] <= best_w1[flat_idx];
                    endcase
                    if (flat_idx < N_HIDDEN) begin
                        w2_mem[flat_idx] <= best_w2[flat_idx];
                        b1_mem[flat_idx] <= best_b1[flat_idx];
                        master_w2[flat_idx] <= {{(MASTER_WIDTH-DATA_WIDTH){best_w2[flat_idx][DATA_WIDTH-1]}}, best_w2[flat_idx]} <<< MASTER_SHIFT;
                        master_b1[flat_idx] <= {{(MASTER_WIDTH-DATA_WIDTH){best_b1[flat_idx][DATA_WIDTH-1]}}, best_b1[flat_idx]} <<< MASTER_SHIFT;
                    end
                    if (flat_idx == 13'd0) begin
                        b2_mem[0] <= best_b2[0];
                        master_b2[0] <= {{(MASTER_WIDTH-DATA_WIDTH){best_b2[0][DATA_WIDTH-1]}}, best_b2[0]} <<< MASTER_SHIFT;
                    end

                    if (flat_idx == W1_DEPTH - 1) begin
                        flat_idx <= 13'd0;
                        state <= S_START_FULL_VAL;
                    end else begin
                        flat_idx <= flat_idx + 13'd1;
                    end
                end

                S_POST_SUBSET_VAL: begin
                    validate_phase <= VAL_NONE;
                    validate_done <= 1'b0;
                    validate_ready <= 1'b0;
                    validate_busy <= 1'b0;
                    validate_mode <= 1'b0;
                    state <= S_HIDDEN_INIT;
                end

                S_START_FULL_VAL: begin
                    validate_busy <= 1'b1;
                    validate_done <= 1'b0;
                    validate_ready <= 1'b1;
                    validate_mode <= 1'b1;
                    validate_phase <= VAL_FULL;
                    active_valid_limit <= VALID_FULL_SAMPLES;
                    valid_checked_count <= 32'd0;
                    valid_symbol_error_count <= 32'd0;
                    valid_bit_error_count <= 32'd0;
                    state <= S_VAL_WAIT;
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
