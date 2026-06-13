`timescale 1ns/1ps

module Adam_Equalizer_Core #(
    parameter integer TOTAL_TAP = 71,
    parameter integer N_HIDDEN = 64,
    parameter integer LANES = 16,
    parameter integer DATA_WIDTH = 12,
    parameter integer STATE_WIDTH = 32,
    parameter integer BATCH_SIZE = 64,
    parameter integer SAMPLE_IDX_WIDTH = 7,
    parameter integer SCALE_SHIFT_H = 9,
    parameter integer SCALE_SHIFT_O = 11,
    parameter integer LEAKY_DEN = 100,
    parameter integer ADAM_STEP_Q = 1,
    parameter X_TRAIN_FILE = "x_train_packed.mem",
    parameter Y_TRAIN_FILE = "y_train.mem",
    parameter W1_INIT_FILE = "w1_init.mem",
    parameter W2_INIT_FILE = "w2_init.mem",
    parameter B1_INIT_FILE = "b1_init.mem",
    parameter B2_INIT_FILE = "b2_init.mem"
) (
    input  wire clk,
    input  wire rst,
    input  wire start,
    output reg  busy,
    output reg  done,
    output reg  sample_done,
    output reg  [SAMPLE_IDX_WIDTH-1:0] sample_index_done,
    output reg  signed [15:0] output_before_q,
    output reg  signed [15:0] debug_delta2_q,
    output reg  signed [DATA_WIDTH-1:0] debug_hidden0_q,
    output reg  [63:0] mse_accum,
    output reg  [15:0] update_count,
    output reg  [31:0] cycle_count_last,
    output wire [31:0] final_checksum
);
    localparam integer GROUPS = (N_HIDDEN + LANES - 1) / LANES;
    localparam integer W1_DEPTH = TOTAL_TAP * N_HIDDEN;
    localparam integer INPUT_VEC_WIDTH = TOTAL_TAP * DATA_WIDTH;

    localparam [4:0] S_IDLE         = 5'd0;
    localparam [4:0] S_CLEAR_GRAD   = 5'd1;
    localparam [4:0] S_HIDDEN_CLEAR = 5'd2;
    localparam [4:0] S_HIDDEN_MAC   = 5'd3;
    localparam [4:0] S_HIDDEN_STORE = 5'd4;
    localparam [4:0] S_OUTPUT_MAC   = 5'd5;
    localparam [4:0] S_OUTPUT_STORE = 5'd6;
    localparam [4:0] S_DELTA        = 5'd7;
    localparam [4:0] S_ACCUM_W2B1   = 5'd8;
    localparam [4:0] S_ACCUM_W1     = 5'd9;
    localparam [4:0] S_NEXT_SAMPLE  = 5'd10;
    localparam [4:0] S_UPDATE_B2    = 5'd11;
    localparam [4:0] S_UPDATE_W2B1  = 5'd12;
    localparam [4:0] S_UPDATE_W1    = 5'd13;
    localparam [4:0] S_DONE         = 5'd14;

    reg [4:0] state;
    reg [SAMPLE_IDX_WIDTH-1:0] sample_idx;
    reg [7:0] tap_idx;
    reg [7:0] group_idx;
    reg signed [63:0] output_acc;
    reg signed [63:0] group_sum;
    reg signed [63:0] back_tmp;
    reg signed [15:0] target_q;
    reg signed [15:0] delta2_q;
    reg [31:0] cycle_counter;

    reg [INPUT_VEC_WIDTH-1:0] x_rom [0:BATCH_SIZE-1];
    reg [1:0] y_rom [0:BATCH_SIZE-1];

    reg signed [DATA_WIDTH-1:0] w1_init_flat [0:W1_DEPTH-1];
    reg signed [DATA_WIDTH-1:0] w2_init_flat [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] b1_init_flat [0:N_HIDDEN-1];

    reg signed [DATA_WIDTH-1:0] w1_mem [0:GROUPS-1][0:LANES-1][0:TOTAL_TAP-1];
    reg signed [DATA_WIDTH-1:0] w2_mem [0:GROUPS-1][0:LANES-1];
    reg signed [DATA_WIDTH-1:0] b1_mem [0:GROUPS-1][0:LANES-1];
    reg signed [DATA_WIDTH-1:0] b2_mem [0:0];

    reg signed [63:0] hidden_acc [0:GROUPS-1][0:LANES-1];
    reg signed [DATA_WIDTH-1:0] hidden_mem [0:GROUPS-1][0:LANES-1];
    reg signed [DATA_WIDTH-1:0] z1_mem [0:GROUPS-1][0:LANES-1];
    reg signed [63:0] back_base_mem [0:GROUPS-1][0:LANES-1];

    reg signed [63:0] grad_w1 [0:GROUPS-1][0:LANES-1][0:TOTAL_TAP-1];
    reg signed [63:0] grad_w2 [0:GROUPS-1][0:LANES-1];
    reg signed [63:0] grad_b1 [0:GROUPS-1][0:LANES-1];
    reg signed [63:0] grad_b2;

    reg signed [STATE_WIDTH-1:0] m_w1 [0:GROUPS-1][0:LANES-1][0:TOTAL_TAP-1];
    reg signed [STATE_WIDTH-1:0] m_w2 [0:GROUPS-1][0:LANES-1];
    reg signed [STATE_WIDTH-1:0] m_b1 [0:GROUPS-1][0:LANES-1];
    reg signed [STATE_WIDTH-1:0] m_b2 [0:0];
    reg [STATE_WIDTH-1:0] v_w1 [0:GROUPS-1][0:LANES-1][0:TOTAL_TAP-1];
    reg [STATE_WIDTH-1:0] v_w2 [0:GROUPS-1][0:LANES-1];
    reg [STATE_WIDTH-1:0] v_b1 [0:GROUPS-1][0:LANES-1];
    reg [STATE_WIDTH-1:0] v_b2 [0:0];

    integer g;
    integer lane;
    integer t;
    integer h_flat;
    integer cg;
    integer clane;
    integer ct;
    reg [31:0] checksum_comb;

    assign final_checksum = checksum_comb;

    always @* begin
        checksum_comb = {{(32-DATA_WIDTH){b2_mem[0][DATA_WIDTH-1]}}, b2_mem[0]} ^ m_b2[0] ^ v_b2[0];
        for (cg = 0; cg < GROUPS; cg = cg + 1) begin
            for (clane = 0; clane < LANES; clane = clane + 1) begin
                checksum_comb = checksum_comb
                    ^ {{(32-DATA_WIDTH){w2_mem[cg][clane][DATA_WIDTH-1]}}, w2_mem[cg][clane]}
                    ^ {{(32-DATA_WIDTH){b1_mem[cg][clane][DATA_WIDTH-1]}}, b1_mem[cg][clane]}
                    ^ m_w2[cg][clane] ^ v_w2[cg][clane]
                    ^ m_b1[cg][clane] ^ v_b1[cg][clane];
                for (ct = 0; ct < TOTAL_TAP; ct = ct + 1) begin
                    checksum_comb = checksum_comb
                        ^ {{(32-DATA_WIDTH){w1_mem[cg][clane][ct][DATA_WIDTH-1]}}, w1_mem[cg][clane][ct]}
                        ^ m_w1[cg][clane][ct]
                        ^ v_w1[cg][clane][ct];
                end
            end
        end
    end

    initial begin
        $readmemb(X_TRAIN_FILE, x_rom);
        $readmemb(Y_TRAIN_FILE, y_rom);
        $readmemb(W1_INIT_FILE, w1_init_flat);
        $readmemb(W2_INIT_FILE, w2_init_flat);
        $readmemb(B1_INIT_FILE, b1_init_flat);
        $readmemb(B2_INIT_FILE, b2_mem);

        for (g = 0; g < GROUPS; g = g + 1) begin
            for (lane = 0; lane < LANES; lane = lane + 1) begin
                h_flat = g * LANES + lane;
                if (h_flat < N_HIDDEN) begin
                    w2_mem[g][lane] = w2_init_flat[h_flat];
                    b1_mem[g][lane] = b1_init_flat[h_flat];
                    for (t = 0; t < TOTAL_TAP; t = t + 1)
                        w1_mem[g][lane][t] = w1_init_flat[h_flat*TOTAL_TAP + t];
                end else begin
                    w2_mem[g][lane] = {DATA_WIDTH{1'b0}};
                    b1_mem[g][lane] = {DATA_WIDTH{1'b0}};
                    for (t = 0; t < TOTAL_TAP; t = t + 1)
                        w1_mem[g][lane][t] = {DATA_WIDTH{1'b0}};
                end
            end
        end
    end

    function signed [63:0] round_shift_signed;
        input signed [63:0] in_val;
        input integer shift_bits;
        reg signed [63:0] abs_val;
        reg signed [63:0] round_offset;
        begin
            if (shift_bits <= 0) begin
                round_shift_signed = in_val;
            end else begin
                round_offset = 64'sd1 <<< (shift_bits - 1);
                if (in_val >= 0)
                    round_shift_signed = (in_val + round_offset) >>> shift_bits;
                else begin
                    abs_val = -in_val;
                    round_shift_signed = -((abs_val + round_offset) >>> shift_bits);
                end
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

    function [STATE_WIDTH-1:0] abs_to_state;
        input signed [63:0] in_val;
        reg signed [63:0] abs_val;
        reg signed [63:0] vmax;
        begin
            abs_val = (in_val < 0) ? -in_val : in_val;
            vmax = (64'sd1 <<< STATE_WIDTH) - 1;
            if (abs_val > vmax)
                abs_to_state = {STATE_WIDTH{1'b1}};
            else
                abs_to_state = abs_val[STATE_WIDTH-1:0];
        end
    endfunction

    function signed [DATA_WIDTH-1:0] leaky_activate;
        input signed [DATA_WIDTH-1:0] z_q;
        begin
            if (z_q < 0)
                leaky_activate = sat_to_data(round_div_signed_const($signed(z_q), LEAKY_DEN));
            else
                leaky_activate = z_q;
        end
    endfunction

    function signed [DATA_WIDTH-1:0] adam_first_step;
        input signed [DATA_WIDTH-1:0] param_q;
        input signed [63:0] avg_grad;
        begin
            if (avg_grad > 0)
                adam_first_step = sat_to_data($signed(param_q) - ADAM_STEP_Q);
            else if (avg_grad < 0)
                adam_first_step = sat_to_data($signed(param_q) + ADAM_STEP_Q);
            else
                adam_first_step = param_q;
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

    function signed [DATA_WIDTH-1:0] get_w1_flat;
        input integer flat_idx;
        integer hidden_idx;
        integer group_local;
        integer lane_local;
        integer tap_local;
        begin
            hidden_idx = flat_idx / TOTAL_TAP;
            tap_local = flat_idx - hidden_idx * TOTAL_TAP;
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_w1_flat = w1_mem[group_local][lane_local][tap_local];
        end
    endfunction

    function signed [DATA_WIDTH-1:0] get_w2_flat;
        input integer hidden_idx;
        integer group_local;
        integer lane_local;
        begin
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_w2_flat = w2_mem[group_local][lane_local];
        end
    endfunction

    function signed [DATA_WIDTH-1:0] get_b1_flat;
        input integer hidden_idx;
        integer group_local;
        integer lane_local;
        begin
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_b1_flat = b1_mem[group_local][lane_local];
        end
    endfunction

    function signed [STATE_WIDTH-1:0] get_m_w1_flat;
        input integer flat_idx;
        integer hidden_idx;
        integer group_local;
        integer lane_local;
        integer tap_local;
        begin
            hidden_idx = flat_idx / TOTAL_TAP;
            tap_local = flat_idx - hidden_idx * TOTAL_TAP;
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_m_w1_flat = m_w1[group_local][lane_local][tap_local];
        end
    endfunction

    function [STATE_WIDTH-1:0] get_v_w1_flat;
        input integer flat_idx;
        integer hidden_idx;
        integer group_local;
        integer lane_local;
        integer tap_local;
        begin
            hidden_idx = flat_idx / TOTAL_TAP;
            tap_local = flat_idx - hidden_idx * TOTAL_TAP;
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_v_w1_flat = v_w1[group_local][lane_local][tap_local];
        end
    endfunction

    function signed [STATE_WIDTH-1:0] get_m_w2_flat;
        input integer hidden_idx;
        integer group_local;
        integer lane_local;
        begin
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_m_w2_flat = m_w2[group_local][lane_local];
        end
    endfunction

    function [STATE_WIDTH-1:0] get_v_w2_flat;
        input integer hidden_idx;
        integer group_local;
        integer lane_local;
        begin
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_v_w2_flat = v_w2[group_local][lane_local];
        end
    endfunction

    function signed [STATE_WIDTH-1:0] get_m_b1_flat;
        input integer hidden_idx;
        integer group_local;
        integer lane_local;
        begin
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_m_b1_flat = m_b1[group_local][lane_local];
        end
    endfunction

    function [STATE_WIDTH-1:0] get_v_b1_flat;
        input integer hidden_idx;
        integer group_local;
        integer lane_local;
        begin
            group_local = hidden_idx / LANES;
            lane_local = hidden_idx - group_local * LANES;
            get_v_b1_flat = v_b1[group_local][lane_local];
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            state <= S_IDLE;
            sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
            tap_idx <= 8'd0;
            group_idx <= 8'd0;
            output_acc <= 64'sd0;
            group_sum <= 64'sd0;
            back_tmp <= 64'sd0;
            target_q <= 16'sd0;
            delta2_q <= 16'sd0;
            output_before_q <= 16'sd0;
            debug_delta2_q <= 16'sd0;
            debug_hidden0_q <= {DATA_WIDTH{1'b0}};
            busy <= 1'b0;
            done <= 1'b0;
            sample_done <= 1'b0;
            sample_index_done <= {SAMPLE_IDX_WIDTH{1'b0}};
            mse_accum <= 64'd0;
            update_count <= 16'd0;
            cycle_counter <= 32'd0;
            cycle_count_last <= 32'd0;
        end else begin
            done <= 1'b0;
            sample_done <= 1'b0;
            if (busy)
                cycle_counter <= cycle_counter + 32'd1;

            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        busy <= 1'b1;
                        sample_idx <= {SAMPLE_IDX_WIDTH{1'b0}};
                        tap_idx <= 8'd0;
                        group_idx <= 8'd0;
                        mse_accum <= 64'd0;
                        cycle_counter <= 32'd0;
                        state <= S_CLEAR_GRAD;
                    end
                end

                S_CLEAR_GRAD: begin
                    grad_b2 <= 64'sd0;
                    m_b2[0] <= {STATE_WIDTH{1'b0}};
                    v_b2[0] <= {STATE_WIDTH{1'b0}};
                    for (g = 0; g < GROUPS; g = g + 1) begin
                        for (lane = 0; lane < LANES; lane = lane + 1) begin
                            hidden_acc[g][lane] <= 64'sd0;
                            hidden_mem[g][lane] <= {DATA_WIDTH{1'b0}};
                            z1_mem[g][lane] <= {DATA_WIDTH{1'b0}};
                            back_base_mem[g][lane] <= 64'sd0;
                            grad_w2[g][lane] <= 64'sd0;
                            grad_b1[g][lane] <= 64'sd0;
                            m_w2[g][lane] <= {STATE_WIDTH{1'b0}};
                            m_b1[g][lane] <= {STATE_WIDTH{1'b0}};
                            v_w2[g][lane] <= {STATE_WIDTH{1'b0}};
                            v_b1[g][lane] <= {STATE_WIDTH{1'b0}};
                            for (t = 0; t < TOTAL_TAP; t = t + 1) begin
                                grad_w1[g][lane][t] <= 64'sd0;
                                m_w1[g][lane][t] <= {STATE_WIDTH{1'b0}};
                                v_w1[g][lane][t] <= {STATE_WIDTH{1'b0}};
                            end
                        end
                    end
                    state <= S_HIDDEN_CLEAR;
                end

                S_HIDDEN_CLEAR: begin
                    for (g = 0; g < GROUPS; g = g + 1) begin
                        for (lane = 0; lane < LANES; lane = lane + 1)
                            hidden_acc[g][lane] <= 64'sd0;
                    end
                    tap_idx <= 8'd0;
                    group_idx <= 8'd0;
                    state <= S_HIDDEN_MAC;
                end

                S_HIDDEN_MAC: begin
                    for (lane = 0; lane < LANES; lane = lane + 1) begin
                        if (group_idx * LANES + lane < N_HIDDEN) begin
                            hidden_acc[group_idx][lane] <= hidden_acc[group_idx][lane]
                                + ($signed(x_rom[sample_idx][DATA_WIDTH*tap_idx +: DATA_WIDTH])
                                *  $signed(w1_mem[group_idx][lane][tap_idx]));
                        end
                    end

                    if (tap_idx == TOTAL_TAP - 1) begin
                        tap_idx <= 8'd0;
                        if (group_idx == GROUPS - 1) begin
                            group_idx <= 8'd0;
                            state <= S_HIDDEN_STORE;
                        end else begin
                            group_idx <= group_idx + 8'd1;
                        end
                    end else begin
                        tap_idx <= tap_idx + 8'd1;
                    end
                end

                S_HIDDEN_STORE: begin
                    for (lane = 0; lane < LANES; lane = lane + 1) begin
                        if (group_idx * LANES + lane < N_HIDDEN) begin
                            z1_mem[group_idx][lane] <= sat_to_data(
                                round_shift_signed(hidden_acc[group_idx][lane], SCALE_SHIFT_H)
                                + $signed(b1_mem[group_idx][lane]));
                            hidden_mem[group_idx][lane] <= leaky_activate(sat_to_data(
                                round_shift_signed(hidden_acc[group_idx][lane], SCALE_SHIFT_H)
                                + $signed(b1_mem[group_idx][lane])));
                        end
                    end

                    if (group_idx == GROUPS - 1) begin
                        group_idx <= 8'd0;
                        output_acc <= 64'sd0;
                        state <= S_OUTPUT_MAC;
                    end else begin
                        group_idx <= group_idx + 8'd1;
                    end
                end

                S_OUTPUT_MAC: begin
                    group_sum = 64'sd0;
                    for (lane = 0; lane < LANES; lane = lane + 1) begin
                        if (group_idx * LANES + lane < N_HIDDEN)
                            group_sum = group_sum + ($signed(hidden_mem[group_idx][lane]) * $signed(w2_mem[group_idx][lane]));
                    end
                    output_acc <= output_acc + group_sum;

                    if (group_idx == GROUPS - 1) begin
                        group_idx <= 8'd0;
                        state <= S_OUTPUT_STORE;
                    end else begin
                        group_idx <= group_idx + 8'd1;
                    end
                end

                S_OUTPUT_STORE: begin
                    output_before_q <= signext_data16(sat_to_data(
                        round_shift_signed(output_acc, SCALE_SHIFT_O) + $signed(b2_mem[0])));
                    target_q <= target_from_class(y_rom[sample_idx]);
                    state <= S_DELTA;
                end

                S_DELTA: begin
                    delta2_q <= output_before_q - target_q;
                    debug_delta2_q <= output_before_q - target_q;
                    mse_accum <= mse_accum + square_signed16(output_before_q - target_q);
                    grad_b2 <= grad_b2 + $signed(output_before_q - target_q);
                    debug_hidden0_q <= hidden_mem[0][0];
                    group_idx <= 8'd0;
                    state <= S_ACCUM_W2B1;
                end

                S_ACCUM_W2B1: begin
                    for (lane = 0; lane < LANES; lane = lane + 1) begin
                        if (group_idx * LANES + lane < N_HIDDEN) begin
                            grad_w2[group_idx][lane] <= grad_w2[group_idx][lane]
                                + ($signed(delta2_q) * $signed(hidden_mem[group_idx][lane]));

                            back_tmp = $signed(w2_mem[group_idx][lane]) * $signed(delta2_q);
                            if (z1_mem[group_idx][lane] < 0)
                                back_tmp = round_div_signed_const(back_tmp, LEAKY_DEN);
                            back_base_mem[group_idx][lane] <= back_tmp;
                            grad_b1[group_idx][lane] <= grad_b1[group_idx][lane] + back_tmp;
                        end
                    end

                    if (group_idx == GROUPS - 1) begin
                        group_idx <= 8'd0;
                        tap_idx <= 8'd0;
                        state <= S_ACCUM_W1;
                    end else begin
                        group_idx <= group_idx + 8'd1;
                    end
                end

                S_ACCUM_W1: begin
                    for (lane = 0; lane < LANES; lane = lane + 1) begin
                        if (group_idx * LANES + lane < N_HIDDEN) begin
                            grad_w1[group_idx][lane][tap_idx] <= grad_w1[group_idx][lane][tap_idx]
                                + ($signed(back_base_mem[group_idx][lane])
                                *  $signed(x_rom[sample_idx][DATA_WIDTH*tap_idx +: DATA_WIDTH]));
                        end
                    end

                    if (tap_idx == TOTAL_TAP - 1) begin
                        tap_idx <= 8'd0;
                        if (group_idx == GROUPS - 1) begin
                            group_idx <= 8'd0;
                            state <= S_NEXT_SAMPLE;
                        end else begin
                            group_idx <= group_idx + 8'd1;
                        end
                    end else begin
                        tap_idx <= tap_idx + 8'd1;
                    end
                end

                S_NEXT_SAMPLE: begin
                    sample_done <= 1'b1;
                    sample_index_done <= sample_idx;
                    if (sample_idx == BATCH_SIZE - 1) begin
                        group_idx <= 8'd0;
                        tap_idx <= 8'd0;
                        state <= S_UPDATE_B2;
                    end else begin
                        sample_idx <= sample_idx + {{(SAMPLE_IDX_WIDTH-1){1'b0}}, 1'b1};
                        state <= S_HIDDEN_CLEAR;
                    end
                end

                S_UPDATE_B2: begin
                    m_b2[0] <= sat_to_state_signed(round_shift_signed(grad_b2, 6));
                    v_b2[0] <= abs_to_state(round_shift_signed(grad_b2, 6));
                    b2_mem[0] <= adam_first_step(b2_mem[0], round_shift_signed(grad_b2, 6));
                    group_idx <= 8'd0;
                    state <= S_UPDATE_W2B1;
                end

                S_UPDATE_W2B1: begin
                    for (lane = 0; lane < LANES; lane = lane + 1) begin
                        if (group_idx * LANES + lane < N_HIDDEN) begin
                            m_w2[group_idx][lane] <= sat_to_state_signed(round_shift_signed(grad_w2[group_idx][lane], 6));
                            v_w2[group_idx][lane] <= abs_to_state(round_shift_signed(grad_w2[group_idx][lane], 6));
                            w2_mem[group_idx][lane] <= adam_first_step(
                                w2_mem[group_idx][lane],
                                round_shift_signed(grad_w2[group_idx][lane], 6));

                            m_b1[group_idx][lane] <= sat_to_state_signed(round_shift_signed(grad_b1[group_idx][lane], 6));
                            v_b1[group_idx][lane] <= abs_to_state(round_shift_signed(grad_b1[group_idx][lane], 6));
                            b1_mem[group_idx][lane] <= adam_first_step(
                                b1_mem[group_idx][lane],
                                round_shift_signed(grad_b1[group_idx][lane], 6));
                        end
                    end

                    if (group_idx == GROUPS - 1) begin
                        group_idx <= 8'd0;
                        tap_idx <= 8'd0;
                        state <= S_UPDATE_W1;
                    end else begin
                        group_idx <= group_idx + 8'd1;
                    end
                end

                S_UPDATE_W1: begin
                    for (lane = 0; lane < LANES; lane = lane + 1) begin
                        if (group_idx * LANES + lane < N_HIDDEN) begin
                            m_w1[group_idx][lane][tap_idx] <= sat_to_state_signed(round_shift_signed(grad_w1[group_idx][lane][tap_idx], 6));
                            v_w1[group_idx][lane][tap_idx] <= abs_to_state(round_shift_signed(grad_w1[group_idx][lane][tap_idx], 6));
                            w1_mem[group_idx][lane][tap_idx] <= adam_first_step(
                                w1_mem[group_idx][lane][tap_idx],
                                round_shift_signed(grad_w1[group_idx][lane][tap_idx], 6));
                        end
                    end

                    if (tap_idx == TOTAL_TAP - 1) begin
                        tap_idx <= 8'd0;
                        if (group_idx == GROUPS - 1) begin
                            group_idx <= 8'd0;
                            state <= S_DONE;
                        end else begin
                            group_idx <= group_idx + 8'd1;
                        end
                    end else begin
                        tap_idx <= tap_idx + 8'd1;
                    end
                end

                S_DONE: begin
                    done <= 1'b1;
                    busy <= 1'b0;
                    update_count <= update_count + 16'd1;
                    cycle_count_last <= cycle_counter;
                    state <= S_IDLE;
                end

                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end
endmodule
