`timescale 1ns/1ps

module Adam_Equalizer_v10_smoke_tb;
    localparam integer TOTAL_TAP = 71;
    localparam integer N_HIDDEN = 64;
    localparam integer LANES = 16;
    localparam integer DATA_WIDTH = 12;
    localparam integer STATE_WIDTH = 32;
    localparam integer ETA_ACC_WIDTH = 32;
    localparam integer MASTER_WIDTH = 32;
    localparam integer MASTER_SHIFT = 16;
`ifdef ADAM_V10_FULL_RUN
    localparam integer BATCH_SIZE = 512;
    localparam integer LAST_BATCH_SIZE = 202;
    localparam integer NUM_BATCHES = 20;
    localparam integer NUM_EPOCHS = 200;
    localparam integer TRAIN_SAMPLES = 9930;
    localparam integer VALID_SUBSET_SAMPLES = 8192;
    localparam integer VALID_FULL_SAMPLES = 200000;
    localparam integer SAMPLE_IDX_WIDTH = 14;
    localparam integer UPDATE_IDX_WIDTH = 12;
    localparam integer VALID_INTERVAL = 10;
    localparam integer LR_PATIENCE = 3;
    localparam integer MAX_LR_DECAYS = 4;

    localparam X_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/x_train_packed.mem";
    localparam Y_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/y_train.mem";
    localparam W1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/w1_init.mem";
    localparam W2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/w2_init.mem";
    localparam B1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/b1_init.mem";
    localparam B2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/b2_init.mem";
    localparam BETA1_CORR_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/beta1_corr_q16.mem";
    localparam BETA2_CORR_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/beta2_corr_q16.mem";
    localparam X_VALID_SUBSET_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/x_valid_subset_packed.mem";
    localparam Y_VALID_SUBSET_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/y_valid_subset.mem";
    localparam X_VALID_FULL_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/x_valid_full_packed.mem";
    localparam Y_VALID_FULL_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_full/y_valid_full.mem";
    localparam RESULT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/outputs/adam_equalizer_v10_full_result.txt";
`else
    localparam integer BATCH_SIZE = 512;
    localparam integer LAST_BATCH_SIZE = 512;
    localparam integer NUM_BATCHES = 2;
    localparam integer NUM_EPOCHS = 4;
    localparam integer TRAIN_SAMPLES = 1024;
    localparam integer VALID_SUBSET_SAMPLES = 1024;
    localparam integer VALID_FULL_SAMPLES = 2048;
    localparam integer SAMPLE_IDX_WIDTH = 10;
    localparam integer UPDATE_IDX_WIDTH = 3;
    localparam integer VALID_INTERVAL = 1;
    localparam integer LR_PATIENCE = 1;
    localparam integer MAX_LR_DECAYS = 1;

    localparam X_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/x_train_packed.mem";
    localparam Y_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/y_train.mem";
    localparam W1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/w1_init.mem";
    localparam W2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/w2_init.mem";
    localparam B1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/b1_init.mem";
    localparam B2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/b2_init.mem";
    localparam BETA1_CORR_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/beta1_corr_q16.mem";
    localparam BETA2_CORR_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/beta2_corr_q16.mem";
    localparam X_VALID_SUBSET_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/x_valid_subset_packed.mem";
    localparam Y_VALID_SUBSET_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/y_valid_subset.mem";
    localparam X_VALID_FULL_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/x_valid_full_packed.mem";
    localparam Y_VALID_FULL_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/y_valid_full.mem";
    localparam RESULT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/outputs/adam_equalizer_v10_smoke_result.txt";
    localparam W1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/w1_expected.mem";
    localparam W2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/w2_expected.mem";
    localparam B1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/b1_expected.mem";
    localparam B2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/b2_expected.mem";
    localparam MASTER_W1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/master_w1_expected.mem";
    localparam MASTER_W2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/master_w2_expected.mem";
    localparam MASTER_B1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/master_b1_expected.mem";
    localparam MASTER_B2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/master_b2_expected.mem";
    localparam M_W1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/m_w1_expected.mem";
    localparam M_W2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/m_w2_expected.mem";
    localparam M_B1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/m_b1_expected.mem";
    localparam M_B2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/m_b2_expected.mem";
    localparam V_W1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/v_w1_expected.mem";
    localparam V_W2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/v_w2_expected.mem";
    localparam V_B1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/v_b1_expected.mem";
    localparam V_B2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/v_b2_expected.mem";
    localparam BEST_W1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/best_w1_expected.mem";
    localparam BEST_W2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/best_w2_expected.mem";
    localparam BEST_B1_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/best_b1_expected.mem";
    localparam BEST_B2_EXPECTED_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v8_smoke/expected/best_b2_expected.mem";
`endif
    localparam integer INPUT_VEC_WIDTH = TOTAL_TAP * DATA_WIDTH;
    localparam integer W1_DEPTH = TOTAL_TAP * N_HIDDEN;
    localparam [1:0] VAL_SUBSET = 2'd1;
    localparam [1:0] VAL_FULL = 2'd2;

    reg clk;
    reg rst;
    reg start;
    reg validate_valid;
    reg [INPUT_VEC_WIDTH-1:0] validate_x;
    reg [1:0] validate_y;

    wire busy;
    wire done;
    wire validate_busy;
    wire validate_done;
    wire validate_ready;
    wire [1:0] validate_phase;
    wire sample_done;
    wire batch_done;
    wire epoch_done;
    wire [SAMPLE_IDX_WIDTH-1:0] sample_index_done;
    wire [15:0] batch_count;
    wire [7:0] epoch_count;
    wire [31:0] sample_count;
    wire [31:0] valid_checked_count;
    wire [31:0] valid_symbol_error_count;
    wire [31:0] valid_bit_error_count;
    wire [31:0] best_bit_error_count;
    wire [31:0] best_symbol_error_count;
    wire [7:0] best_epoch;
    wire [7:0] lr_decay_count;
    wire [31:0] eta_q16_current;
    wire early_stop;
    wire [15:0] subset_validation_count;
    wire signed [15:0] output_before_q;
    wire signed [15:0] debug_delta2_q;
    wire signed [DATA_WIDTH-1:0] debug_hidden0_q;
    wire [63:0] mse_accum;
    wire [63:0] epoch_mse_last;
    wire [31:0] epoch_checksum;
    wire [63:0] cycle_count_last;
    wire [31:0] final_checksum;

    reg [INPUT_VEC_WIDTH-1:0] x_valid_subset_rom [0:VALID_SUBSET_SAMPLES-1];
    reg [1:0] y_valid_subset_rom [0:VALID_SUBSET_SAMPLES-1];
    reg [INPUT_VEC_WIDTH-1:0] x_valid_full_rom [0:VALID_FULL_SAMPLES-1];
    reg [1:0] y_valid_full_rom [0:VALID_FULL_SAMPLES-1];

`ifndef ADAM_V10_FULL_RUN
    reg signed [DATA_WIDTH-1:0] exp_w1 [0:W1_DEPTH-1];
    reg signed [DATA_WIDTH-1:0] exp_w2 [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] exp_b1 [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] exp_b2 [0:0];
    reg signed [MASTER_WIDTH-1:0] exp_master_w1 [0:W1_DEPTH-1];
    reg signed [MASTER_WIDTH-1:0] exp_master_w2 [0:N_HIDDEN-1];
    reg signed [MASTER_WIDTH-1:0] exp_master_b1 [0:N_HIDDEN-1];
    reg signed [MASTER_WIDTH-1:0] exp_master_b2 [0:0];
    reg signed [STATE_WIDTH-1:0] exp_m_w1 [0:W1_DEPTH-1];
    reg signed [STATE_WIDTH-1:0] exp_m_w2 [0:N_HIDDEN-1];
    reg signed [STATE_WIDTH-1:0] exp_m_b1 [0:N_HIDDEN-1];
    reg signed [STATE_WIDTH-1:0] exp_m_b2 [0:0];
    reg [STATE_WIDTH-1:0] exp_v_w1 [0:W1_DEPTH-1];
    reg [STATE_WIDTH-1:0] exp_v_w2 [0:N_HIDDEN-1];
    reg [STATE_WIDTH-1:0] exp_v_b1 [0:N_HIDDEN-1];
    reg [STATE_WIDTH-1:0] exp_v_b2 [0:0];
    reg signed [DATA_WIDTH-1:0] exp_best_w1 [0:W1_DEPTH-1];
    reg signed [DATA_WIDTH-1:0] exp_best_w2 [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] exp_best_b1 [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] exp_best_b2 [0:0];
`endif

    integer result_fh;
    integer count_mismatch;
    reg [63:0] timeout_guard;
    integer idx;
    integer weight_mismatch;
    integer master_mismatch;
    integer adam_state_mismatch;
    integer best_mismatch;
    reg epoch_done_d;
    reg validate_done_d;

    Adam_Equalizer_Top_v10 #(
        .TOTAL_TAP(TOTAL_TAP),
        .N_HIDDEN(N_HIDDEN),
        .LANES(LANES),
        .DATA_WIDTH(DATA_WIDTH),
        .STATE_WIDTH(STATE_WIDTH),
        .ETA_ACC_WIDTH(ETA_ACC_WIDTH),
        .MASTER_WIDTH(MASTER_WIDTH),
        .MASTER_SHIFT(MASTER_SHIFT),
        .BATCH_SIZE(BATCH_SIZE),
        .LAST_BATCH_SIZE(LAST_BATCH_SIZE),
        .NUM_BATCHES(NUM_BATCHES),
        .NUM_EPOCHS(NUM_EPOCHS),
        .TRAIN_SAMPLES(TRAIN_SAMPLES),
        .VALID_SUBSET_SAMPLES(VALID_SUBSET_SAMPLES),
        .VALID_FULL_SAMPLES(VALID_FULL_SAMPLES),
        .SAMPLE_IDX_WIDTH(SAMPLE_IDX_WIDTH),
        .UPDATE_IDX_WIDTH(UPDATE_IDX_WIDTH),
        .VALID_INTERVAL(VALID_INTERVAL),
        .LR_PATIENCE(LR_PATIENCE),
        .MAX_LR_DECAYS(MAX_LR_DECAYS),
        .X_TRAIN_FILE(X_TRAIN_FILE),
        .Y_TRAIN_FILE(Y_TRAIN_FILE),
        .W1_INIT_FILE(W1_INIT_FILE),
        .W2_INIT_FILE(W2_INIT_FILE),
        .B1_INIT_FILE(B1_INIT_FILE),
        .B2_INIT_FILE(B2_INIT_FILE),
        .BETA1_CORR_FILE(BETA1_CORR_FILE),
        .BETA2_CORR_FILE(BETA2_CORR_FILE)
    ) dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .validate_valid(validate_valid),
        .validate_x(validate_x),
        .validate_y(validate_y),
        .busy(busy),
        .done(done),
        .validate_busy(validate_busy),
        .validate_done(validate_done),
        .validate_ready(validate_ready),
        .validate_phase(validate_phase),
        .sample_done(sample_done),
        .batch_done(batch_done),
        .epoch_done(epoch_done),
        .sample_index_done(sample_index_done),
        .batch_count(batch_count),
        .epoch_count(epoch_count),
        .sample_count(sample_count),
        .valid_checked_count(valid_checked_count),
        .valid_symbol_error_count(valid_symbol_error_count),
        .valid_bit_error_count(valid_bit_error_count),
        .best_bit_error_count(best_bit_error_count),
        .best_symbol_error_count(best_symbol_error_count),
        .best_epoch(best_epoch),
        .lr_decay_count(lr_decay_count),
        .eta_q16_current(eta_q16_current),
        .early_stop(early_stop),
        .subset_validation_count(subset_validation_count),
        .output_before_q(output_before_q),
        .debug_delta2_q(debug_delta2_q),
        .debug_hidden0_q(debug_hidden0_q),
        .mse_accum(mse_accum),
        .epoch_mse_last(epoch_mse_last),
        .epoch_checksum(epoch_checksum),
        .cycle_count_last(cycle_count_last),
        .final_checksum(final_checksum)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    initial begin
        $readmemb(X_VALID_SUBSET_FILE, x_valid_subset_rom);
        $readmemb(Y_VALID_SUBSET_FILE, y_valid_subset_rom);
        $readmemb(X_VALID_FULL_FILE, x_valid_full_rom);
        $readmemb(Y_VALID_FULL_FILE, y_valid_full_rom);
`ifndef ADAM_V10_FULL_RUN
        $readmemb(W1_EXPECTED_FILE, exp_w1);
        $readmemb(W2_EXPECTED_FILE, exp_w2);
        $readmemb(B1_EXPECTED_FILE, exp_b1);
        $readmemb(B2_EXPECTED_FILE, exp_b2);
        $readmemb(MASTER_W1_EXPECTED_FILE, exp_master_w1);
        $readmemb(MASTER_W2_EXPECTED_FILE, exp_master_w2);
        $readmemb(MASTER_B1_EXPECTED_FILE, exp_master_b1);
        $readmemb(MASTER_B2_EXPECTED_FILE, exp_master_b2);
        $readmemb(M_W1_EXPECTED_FILE, exp_m_w1);
        $readmemb(M_W2_EXPECTED_FILE, exp_m_w2);
        $readmemb(M_B1_EXPECTED_FILE, exp_m_b1);
        $readmemb(M_B2_EXPECTED_FILE, exp_m_b2);
        $readmemb(V_W1_EXPECTED_FILE, exp_v_w1);
        $readmemb(V_W2_EXPECTED_FILE, exp_v_w2);
        $readmemb(V_B1_EXPECTED_FILE, exp_v_b1);
        $readmemb(V_B2_EXPECTED_FILE, exp_v_b2);
        $readmemb(BEST_W1_EXPECTED_FILE, exp_best_w1);
        $readmemb(BEST_W2_EXPECTED_FILE, exp_best_w2);
        $readmemb(BEST_B1_EXPECTED_FILE, exp_best_b1);
        $readmemb(BEST_B2_EXPECTED_FILE, exp_best_b2);
`endif
    end

    always @(posedge clk) begin
        validate_valid <= 1'b0;
        if (!rst && validate_ready) begin
            if (validate_phase == VAL_SUBSET) begin
                validate_x <= x_valid_subset_rom[valid_checked_count];
                validate_y <= y_valid_subset_rom[valid_checked_count];
                validate_valid <= 1'b1;
            end else if (validate_phase == VAL_FULL) begin
                validate_x <= x_valid_full_rom[valid_checked_count];
                validate_y <= y_valid_full_rom[valid_checked_count];
                validate_valid <= 1'b1;
            end
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            epoch_done_d <= 1'b0;
            validate_done_d <= 1'b0;
        end else begin
            if (epoch_done && !epoch_done_d)
            $display("ADAM_v10_PROGRESS epoch=%0d batch_count=%0d sample_count=%0d subset_validations=%0d lr_decay_count=%0d early_stop=%0d sim_time=%0t",
                epoch_count, batch_count, sample_count, subset_validation_count, lr_decay_count, early_stop, $time);
            if (validate_done && !validate_done_d)
                $display("ADAM_v10_VALIDATE_DONE phase=%0d checked=%0d symbol_errors=%0d bit_errors=%0d best_bit_errors=%0d sim_time=%0t",
                    validate_phase, valid_checked_count, valid_symbol_error_count, valid_bit_error_count, best_bit_error_count, $time);
            epoch_done_d <= epoch_done;
            validate_done_d <= validate_done;
        end
    end

    initial begin
        rst = 1'b1;
        start = 1'b0;
        validate_valid = 1'b0;
        validate_x = {INPUT_VEC_WIDTH{1'b0}};
        validate_y = 2'd0;
        count_mismatch = 0;
        weight_mismatch = 0;
        master_mismatch = 0;
        adam_state_mismatch = 0;
        best_mismatch = 0;
        epoch_done_d = 1'b0;
        validate_done_d = 1'b0;
        timeout_guard = 64'd0;

        repeat (10) @(posedge clk);
        rst = 1'b0;
        repeat (5) @(posedge clk);
        start = 1'b1;
        @(posedge clk);
        start = 1'b0;

        while (done !== 1'b1) begin
            @(posedge clk);
            timeout_guard = timeout_guard + 1;
`ifdef ADAM_V10_FULL_RUN
            if (timeout_guard > 64'd30000000000) begin
`else
            if (timeout_guard > 64'd60000000) begin
`endif
                $display("TEST_TIMEOUT_LOOP");
                $finish;
            end
        end
        repeat (10) @(posedge clk);

        if (valid_checked_count !== VALID_FULL_SAMPLES)
            count_mismatch = count_mismatch + 1;
        if (subset_validation_count < 1)
            count_mismatch = count_mismatch + 1;
`ifndef ADAM_V10_FULL_RUN
        if (lr_decay_count < 1)
            count_mismatch = count_mismatch + 1;
`endif
        if (early_stop !== 1'b1 && epoch_count !== NUM_EPOCHS)
            count_mismatch = count_mismatch + 1;

`ifndef ADAM_V10_FULL_RUN
        for (idx = 0; idx < W1_DEPTH; idx = idx + 1) begin
            if (dut.u_core.w1_mem[idx] !== exp_w1[idx])
                weight_mismatch = weight_mismatch + 1;
            if (dut.u_core.master_w1[idx] !== exp_master_w1[idx])
                master_mismatch = master_mismatch + 1;
            if (dut.u_core.m_w1[idx] !== exp_m_w1[idx])
                adam_state_mismatch = adam_state_mismatch + 1;
            if (dut.u_core.v_w1[idx] !== exp_v_w1[idx])
                adam_state_mismatch = adam_state_mismatch + 1;
            if (dut.u_core.best_w1[idx] !== exp_best_w1[idx])
                best_mismatch = best_mismatch + 1;
        end

        for (idx = 0; idx < N_HIDDEN; idx = idx + 1) begin
            if (dut.u_core.w2_mem[idx] !== exp_w2[idx])
                weight_mismatch = weight_mismatch + 1;
            if (dut.u_core.b1_mem[idx] !== exp_b1[idx])
                weight_mismatch = weight_mismatch + 1;
            if (dut.u_core.master_w2[idx] !== exp_master_w2[idx])
                master_mismatch = master_mismatch + 1;
            if (dut.u_core.master_b1[idx] !== exp_master_b1[idx])
                master_mismatch = master_mismatch + 1;
            if (dut.u_core.m_w2[idx] !== exp_m_w2[idx])
                adam_state_mismatch = adam_state_mismatch + 1;
            if (dut.u_core.m_b1[idx] !== exp_m_b1[idx])
                adam_state_mismatch = adam_state_mismatch + 1;
            if (dut.u_core.v_w2[idx] !== exp_v_w2[idx])
                adam_state_mismatch = adam_state_mismatch + 1;
            if (dut.u_core.v_b1[idx] !== exp_v_b1[idx])
                adam_state_mismatch = adam_state_mismatch + 1;
            if (dut.u_core.best_w2[idx] !== exp_best_w2[idx])
                best_mismatch = best_mismatch + 1;
            if (dut.u_core.best_b1[idx] !== exp_best_b1[idx])
                best_mismatch = best_mismatch + 1;
        end

        if (dut.u_core.b2_mem[0] !== exp_b2[0])
            weight_mismatch = weight_mismatch + 1;
        if (dut.u_core.master_b2[0] !== exp_master_b2[0])
            master_mismatch = master_mismatch + 1;
        if (dut.u_core.m_b2[0] !== exp_m_b2[0])
            adam_state_mismatch = adam_state_mismatch + 1;
        if (dut.u_core.v_b2[0] !== exp_v_b2[0])
            adam_state_mismatch = adam_state_mismatch + 1;
        if (dut.u_core.best_b2[0] !== exp_best_b2[0])
            best_mismatch = best_mismatch + 1;

        count_mismatch = count_mismatch + weight_mismatch + master_mismatch + adam_state_mismatch + best_mismatch;
`endif

        result_fh = $fopen(RESULT_FILE, "w");
        $display("ADAM_v10_SUMMARY epoch_count=%0d batch_count=%0d sample_count=%0d subset_validations=%0d early_stop=%0d lr_decay_count=%0d eta_q16_current=%0d best_epoch=%0d best_bit_error_count=%0d final_valid_bit_error_count=%0d",
            epoch_count, batch_count, sample_count, subset_validation_count, early_stop,
            lr_decay_count, eta_q16_current, best_epoch, best_bit_error_count, valid_bit_error_count);
        $display("ADAM_v10_FINAL valid_checked_count=%0d valid_symbol_error_count=%0d valid_bit_error_count=%0d final_checksum=0x%08x cycle_count_last=%0d weight_mismatch=%0d master_mismatch=%0d adam_state_mismatch=%0d best_mismatch=%0d count_mismatch=%0d",
            valid_checked_count, valid_symbol_error_count, valid_bit_error_count,
            final_checksum, cycle_count_last, weight_mismatch, master_mismatch, adam_state_mismatch, best_mismatch, count_mismatch);

        if (result_fh != 0) begin
`ifdef ADAM_V10_FULL_RUN
            $fdisplay(result_fh, "mode=full");
`else
            $fdisplay(result_fh, "mode=smoke");
`endif
            $fdisplay(result_fh, "lanes=%0d", LANES);
            $fdisplay(result_fh, "batch_size=%0d", BATCH_SIZE);
            $fdisplay(result_fh, "last_batch_size=%0d", LAST_BATCH_SIZE);
            $fdisplay(result_fh, "num_batches=%0d", NUM_BATCHES);
            $fdisplay(result_fh, "num_epochs=%0d", NUM_EPOCHS);
            $fdisplay(result_fh, "train_samples=%0d", TRAIN_SAMPLES);
            $fdisplay(result_fh, "valid_subset_samples=%0d", VALID_SUBSET_SAMPLES);
            $fdisplay(result_fh, "valid_full_samples=%0d", VALID_FULL_SAMPLES);
            $fdisplay(result_fh, "epoch_count=%0d", epoch_count);
            $fdisplay(result_fh, "batch_count=%0d", batch_count);
            $fdisplay(result_fh, "sample_count=%0d", sample_count);
            $fdisplay(result_fh, "subset_validation_count=%0d", subset_validation_count);
            $fdisplay(result_fh, "valid_checked_count=%0d", valid_checked_count);
            $fdisplay(result_fh, "valid_symbol_error_count=%0d", valid_symbol_error_count);
            $fdisplay(result_fh, "valid_bit_error_count=%0d", valid_bit_error_count);
            $fdisplay(result_fh, "best_bit_error_count=%0d", best_bit_error_count);
            $fdisplay(result_fh, "best_symbol_error_count=%0d", best_symbol_error_count);
            $fdisplay(result_fh, "best_epoch=%0d", best_epoch);
            $fdisplay(result_fh, "lr_decay_count=%0d", lr_decay_count);
            $fdisplay(result_fh, "eta_q16_current=%0d", eta_q16_current);
            $fdisplay(result_fh, "early_stop=%0d", early_stop);
            $fdisplay(result_fh, "mse_accum=%0d", mse_accum);
            $fdisplay(result_fh, "cycle_count_last=%0d", cycle_count_last);
            $fdisplay(result_fh, "final_checksum=0x%08x", final_checksum);
            $fdisplay(result_fh, "weight_mismatch=%0d", weight_mismatch);
            $fdisplay(result_fh, "master_mismatch=%0d", master_mismatch);
            $fdisplay(result_fh, "adam_state_mismatch=%0d", adam_state_mismatch);
            $fdisplay(result_fh, "best_mismatch=%0d", best_mismatch);
            $fdisplay(result_fh, "count_mismatch=%0d", count_mismatch);
            if (count_mismatch == 0)
                $fdisplay(result_fh, "status=PASS");
            else
                $fdisplay(result_fh, "status=FAIL");
            $fclose(result_fh);
        end

        if (count_mismatch == 0)
            $display("TEST_PASSED");
        else
            $display("TEST_FAILED");
        $finish;
    end
endmodule
