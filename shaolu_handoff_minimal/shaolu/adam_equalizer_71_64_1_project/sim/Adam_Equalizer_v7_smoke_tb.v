`timescale 1ns/1ps

module Adam_Equalizer_v7_smoke_tb;
    localparam integer TOTAL_TAP = 71;
    localparam integer N_HIDDEN = 64;
    localparam integer LANES = 16;
    localparam integer DATA_WIDTH = 12;
    localparam integer STATE_WIDTH = 32;
    localparam integer ETA_ACC_WIDTH = 32;
`ifdef ADAM_V7_FULL_RUN
    localparam integer BATCH_SIZE = 512;
    localparam integer LAST_BATCH_SIZE = 202;
    localparam integer NUM_BATCHES = 20;
    localparam integer NUM_EPOCHS = 200;
    localparam integer TRAIN_SAMPLES = 9930;
    localparam integer VALID_SAMPLES = 200000;
    localparam integer SAMPLE_IDX_WIDTH = 14;
    localparam integer UPDATE_IDX_WIDTH = 12;

    localparam X_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/x_train_packed.mem";
    localparam Y_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/y_train.mem";
    localparam W1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/w1_init.mem";
    localparam W2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/w2_init.mem";
    localparam B1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/b1_init.mem";
    localparam B2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/b2_init.mem";
    localparam BETA1_CORR_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/beta1_corr_q16.mem";
    localparam BETA2_CORR_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/beta2_corr_q16.mem";
    localparam X_VALID_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/x_valid_packed.mem";
    localparam Y_VALID_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_full/y_valid.mem";
    localparam RESULT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/outputs/adam_equalizer_v7_full_result.txt";
`else
    localparam integer BATCH_SIZE = 512;
    localparam integer LAST_BATCH_SIZE = 512;
    localparam integer NUM_BATCHES = 2;
    localparam integer NUM_EPOCHS = 2;
    localparam integer TRAIN_SAMPLES = 1024;
    localparam integer VALID_SAMPLES = 1024;
    localparam integer SAMPLE_IDX_WIDTH = 10;
    localparam integer UPDATE_IDX_WIDTH = 3;

    localparam X_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/x_train_packed.mem";
    localparam Y_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/y_train.mem";
    localparam W1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/w1_init.mem";
    localparam W2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/w2_init.mem";
    localparam B1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/b1_init.mem";
    localparam B2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/b2_init.mem";
    localparam BETA1_CORR_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/beta1_corr_q16.mem";
    localparam BETA2_CORR_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/beta2_corr_q16.mem";
    localparam X_VALID_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/x_valid_packed.mem";
    localparam Y_VALID_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v7_smoke/y_valid.mem";
    localparam RESULT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/outputs/adam_equalizer_v7_smoke_result.txt";
`endif
    localparam integer INPUT_VEC_WIDTH = TOTAL_TAP * DATA_WIDTH;

    reg clk;
    reg rst;
    reg start;
    reg validate_start;
    reg validate_valid;
    reg [INPUT_VEC_WIDTH-1:0] validate_x;
    reg [1:0] validate_y;

    wire busy;
    wire done;
    wire validate_busy;
    wire validate_done;
    wire validate_ready;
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
    wire signed [15:0] output_before_q;
    wire signed [15:0] debug_delta2_q;
    wire signed [DATA_WIDTH-1:0] debug_hidden0_q;
    wire [63:0] mse_accum;
    wire [63:0] epoch_mse_last;
    wire [31:0] epoch_checksum;
    wire [63:0] cycle_count_last;
    wire [31:0] final_checksum;

    reg [INPUT_VEC_WIDTH-1:0] x_valid_rom [0:VALID_SAMPLES-1];
    reg [1:0] y_valid_rom [0:VALID_SAMPLES-1];

    integer idx;
    integer result_fh;
    integer count_mismatch;
    integer timeout_guard;

    Adam_Equalizer_Top_v7 #(
        .TOTAL_TAP(TOTAL_TAP),
        .N_HIDDEN(N_HIDDEN),
        .LANES(LANES),
        .DATA_WIDTH(DATA_WIDTH),
        .STATE_WIDTH(STATE_WIDTH),
        .ETA_ACC_WIDTH(ETA_ACC_WIDTH),
        .BATCH_SIZE(BATCH_SIZE),
        .LAST_BATCH_SIZE(LAST_BATCH_SIZE),
        .NUM_BATCHES(NUM_BATCHES),
        .NUM_EPOCHS(NUM_EPOCHS),
        .TRAIN_SAMPLES(TRAIN_SAMPLES),
        .VALID_SAMPLES(VALID_SAMPLES),
        .SAMPLE_IDX_WIDTH(SAMPLE_IDX_WIDTH),
        .UPDATE_IDX_WIDTH(UPDATE_IDX_WIDTH),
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
        .validate_start(validate_start),
        .validate_valid(validate_valid),
        .validate_x(validate_x),
        .validate_y(validate_y),
        .busy(busy),
        .done(done),
        .validate_busy(validate_busy),
        .validate_done(validate_done),
        .validate_ready(validate_ready),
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
        $readmemb(X_VALID_FILE, x_valid_rom);
        $readmemb(Y_VALID_FILE, y_valid_rom);
    end

    initial begin
        rst = 1'b1;
        start = 1'b0;
        validate_start = 1'b0;
        validate_valid = 1'b0;
        validate_x = {INPUT_VEC_WIDTH{1'b0}};
        validate_y = 2'd0;
        count_mismatch = 0;
        timeout_guard = 0;

        repeat (10) @(posedge clk);
        rst = 1'b0;
        repeat (5) @(posedge clk);
        start = 1'b1;
        @(posedge clk);
        start = 1'b0;

        wait (done === 1'b1);
        repeat (5) @(posedge clk);

        validate_start = 1'b1;
        @(posedge clk);
        validate_start = 1'b0;

        for (idx = 0; idx < VALID_SAMPLES; idx = idx + 1) begin
            timeout_guard = 0;
            while (validate_ready !== 1'b1) begin
                @(posedge clk);
                timeout_guard = timeout_guard + 1;
                if (timeout_guard > 20000) begin
                    $display("VALIDATE_READY_TIMEOUT idx=%0d", idx);
                    $finish;
                end
            end
            validate_x = x_valid_rom[idx];
            validate_y = y_valid_rom[idx];
            validate_valid = 1'b1;
            @(posedge clk);
            validate_valid = 1'b0;
        end

        wait (validate_done === 1'b1);
        repeat (10) @(posedge clk);

        if (batch_count !== NUM_BATCHES * NUM_EPOCHS)
            count_mismatch = count_mismatch + 1;
        if (epoch_count !== NUM_EPOCHS)
            count_mismatch = count_mismatch + 1;
        if (sample_count !== TRAIN_SAMPLES * NUM_EPOCHS)
            count_mismatch = count_mismatch + 1;
        if (valid_checked_count !== VALID_SAMPLES)
            count_mismatch = count_mismatch + 1;

        result_fh = $fopen(RESULT_FILE, "w");
        $display("ADAM_v7_SMOKE train_epoch_count=%0d train_batch_count=%0d train_sample_count=%0d final_checksum=0x%08x cycle_count_last=%0d",
            epoch_count, batch_count, sample_count, final_checksum, cycle_count_last);
        $display("ADAM_v7_VALIDATE valid_checked_count=%0d valid_symbol_error_count=%0d valid_bit_error_count=%0d",
            valid_checked_count, valid_symbol_error_count, valid_bit_error_count);
        $display("ADAM_v7_SMOKE_STATUS count_mismatch=%0d", count_mismatch);

        if (result_fh != 0) begin
`ifdef ADAM_V7_FULL_RUN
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
            $fdisplay(result_fh, "valid_samples=%0d", VALID_SAMPLES);
            $fdisplay(result_fh, "epoch_count=%0d", epoch_count);
            $fdisplay(result_fh, "batch_count=%0d", batch_count);
            $fdisplay(result_fh, "sample_count=%0d", sample_count);
            $fdisplay(result_fh, "valid_checked_count=%0d", valid_checked_count);
            $fdisplay(result_fh, "valid_symbol_error_count=%0d", valid_symbol_error_count);
            $fdisplay(result_fh, "valid_bit_error_count=%0d", valid_bit_error_count);
            $fdisplay(result_fh, "mse_accum=%0d", mse_accum);
            $fdisplay(result_fh, "cycle_count_last=%0d", cycle_count_last);
            $fdisplay(result_fh, "final_checksum=0x%08x", final_checksum);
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

    initial begin
`ifdef ADAM_V7_FULL_RUN
        #(64'd300000000000);
`else
        #400000000;
`endif
        $display("TEST_TIMEOUT");
        $finish;
    end
endmodule
