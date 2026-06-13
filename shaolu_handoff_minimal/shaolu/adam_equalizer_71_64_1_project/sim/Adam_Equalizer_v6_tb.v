`timescale 1ns/1ps

module Adam_Equalizer_v6_tb;
    localparam integer TOTAL_TAP = 71;
    localparam integer N_HIDDEN = 64;
    localparam integer LANES = 16;
    localparam integer DATA_WIDTH = 12;
    localparam integer STATE_WIDTH = 32;
    localparam integer ETA_ACC_WIDTH = 32;
    localparam integer BATCH_SIZE = 512;
    localparam integer NUM_BATCHES = 4;
    localparam integer NUM_EPOCHS = 4;
    localparam integer TRAIN_SAMPLES = 2048;
    localparam integer SAMPLE_IDX_WIDTH = 11;
    localparam integer BATCH_SHIFT = 9;
    localparam integer TRACE_SAMPLES = 4;
    localparam integer W1_DEPTH = TOTAL_TAP * N_HIDDEN;
    localparam [31:0] EXPECTED_FINAL_CHECKSUM = 32'h00397B12;

    reg clk;
    reg rst;
    reg start;

    wire busy;
    wire done;
    wire sample_done;
    wire batch_done;
    wire epoch_done;
    wire [SAMPLE_IDX_WIDTH-1:0] sample_index_done;
    wire [7:0] batch_count;
    wire [7:0] epoch_count;
    wire [15:0] sample_count;
    wire signed [15:0] output_before_q;
    wire signed [15:0] debug_delta2_q;
    wire signed [DATA_WIDTH-1:0] debug_hidden0_q;
    wire [63:0] mse_accum;
    wire [63:0] epoch_mse_last;
    wire [31:0] epoch_checksum;
    wire [31:0] cycle_count_last;
    wire [31:0] final_checksum;

    integer idx;
    integer w1_mismatch;
    integer w2_mismatch;
    integer b1_mismatch;
    integer b2_mismatch;
    integer adam_state_mismatch;
    integer trace_mismatch;
    integer count_mismatch;
    integer checksum_mismatch;
    integer epoch_mismatch;
    integer total_mismatch;
    integer result_fh;

    reg signed [DATA_WIDTH-1:0] w1_expected [0:W1_DEPTH-1];
    reg signed [DATA_WIDTH-1:0] w2_expected [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] b1_expected [0:N_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] b2_expected [0:0];
    reg signed [STATE_WIDTH-1:0] m_w1_expected [0:W1_DEPTH-1];
    reg signed [STATE_WIDTH-1:0] m_w2_expected [0:N_HIDDEN-1];
    reg signed [STATE_WIDTH-1:0] m_b1_expected [0:N_HIDDEN-1];
    reg signed [STATE_WIDTH-1:0] m_b2_expected [0:0];
    reg [STATE_WIDTH-1:0] v_w1_expected [0:W1_DEPTH-1];
    reg [STATE_WIDTH-1:0] v_w2_expected [0:N_HIDDEN-1];
    reg [STATE_WIDTH-1:0] v_b1_expected [0:N_HIDDEN-1];
    reg [STATE_WIDTH-1:0] v_b2_expected [0:0];
    reg signed [ETA_ACC_WIDTH-1:0] r_w1_expected [0:W1_DEPTH-1];
    reg signed [ETA_ACC_WIDTH-1:0] r_w2_expected [0:N_HIDDEN-1];
    reg signed [ETA_ACC_WIDTH-1:0] r_b1_expected [0:N_HIDDEN-1];
    reg signed [ETA_ACC_WIDTH-1:0] r_b2_expected [0:0];
    reg [63:0] epoch_mse_expected [0:NUM_EPOCHS-1];
    reg [31:0] epoch_checksum_expected [0:NUM_EPOCHS-1];
    reg signed [15:0] trace_output_expected [0:TRACE_SAMPLES-1];
    reg signed [15:0] trace_delta2_expected [0:TRACE_SAMPLES-1];
    reg signed [DATA_WIDTH-1:0] trace_hidden0_expected [0:TRACE_SAMPLES-1];

    Adam_Equalizer_Top_v6 #(
        .TOTAL_TAP(TOTAL_TAP),
        .N_HIDDEN(N_HIDDEN),
        .LANES(LANES),
        .DATA_WIDTH(DATA_WIDTH),
        .STATE_WIDTH(STATE_WIDTH),
        .ETA_ACC_WIDTH(ETA_ACC_WIDTH),
        .BATCH_SIZE(BATCH_SIZE),
        .NUM_BATCHES(NUM_BATCHES),
        .NUM_EPOCHS(NUM_EPOCHS),
        .TRAIN_SAMPLES(TRAIN_SAMPLES),
        .SAMPLE_IDX_WIDTH(SAMPLE_IDX_WIDTH),
        .BATCH_SHIFT(BATCH_SHIFT)
    ) dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .busy(busy),
        .done(done),
        .sample_done(sample_done),
        .batch_done(batch_done),
        .epoch_done(epoch_done),
        .sample_index_done(sample_index_done),
        .batch_count(batch_count),
        .epoch_count(epoch_count),
        .sample_count(sample_count),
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
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/w1_expected.mem", w1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/w2_expected.mem", w2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/b1_expected.mem", b1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/b2_expected.mem", b2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/m_w1_expected.mem", m_w1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/m_w2_expected.mem", m_w2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/m_b1_expected.mem", m_b1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/m_b2_expected.mem", m_b2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/v_w1_expected.mem", v_w1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/v_w2_expected.mem", v_w2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/v_b1_expected.mem", v_b1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/v_b2_expected.mem", v_b2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/r_w1_expected.mem", r_w1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/r_w2_expected.mem", r_w2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/r_b1_expected.mem", r_b1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/r_b2_expected.mem", r_b2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/epoch_mse_expected.mem", epoch_mse_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/epoch_checksum_expected.mem", epoch_checksum_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/trace_output_before.mem", trace_output_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/trace_delta2.mem", trace_delta2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v6/trace_hidden0.mem", trace_hidden0_expected);
    end

    initial begin
        rst = 1'b1;
        start = 1'b0;
        w1_mismatch = 0;
        w2_mismatch = 0;
        b1_mismatch = 0;
        b2_mismatch = 0;
        adam_state_mismatch = 0;
        trace_mismatch = 0;
        count_mismatch = 0;
        checksum_mismatch = 0;
        epoch_mismatch = 0;
        total_mismatch = 0;

        repeat (10) @(posedge clk);
        rst = 1'b0;
        repeat (5) @(posedge clk);
        start = 1'b1;
        @(posedge clk);
        start = 1'b0;

        wait (done === 1'b1);
        repeat (10) @(posedge clk);

        compare_final_memories;
        if (batch_count !== NUM_BATCHES * NUM_EPOCHS)
            count_mismatch = count_mismatch + 1;
        if (epoch_count !== NUM_EPOCHS)
            count_mismatch = count_mismatch + 1;
        if (sample_count !== TRAIN_SAMPLES * NUM_EPOCHS)
            count_mismatch = count_mismatch + 1;
        if (final_checksum !== EXPECTED_FINAL_CHECKSUM)
            checksum_mismatch = checksum_mismatch + 1;

        total_mismatch = w1_mismatch + w2_mismatch + b1_mismatch
            + b2_mismatch + adam_state_mismatch + trace_mismatch
            + epoch_mismatch + count_mismatch + checksum_mismatch;

        result_fh = $fopen("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/outputs/adam_equalizer_v6_sim_result.txt", "w");
        $display("ADAM_V6_SUMMARY epoch_count=%0d batch_count=%0d sample_count=%0d mse_accum=%0d cycle_count_last=%0d final_checksum=0x%08x",
            epoch_count, batch_count, sample_count, mse_accum, cycle_count_last, final_checksum);
        $display("ADAM_V6_MISMATCH w1=%0d w2=%0d b1=%0d b2=%0d adam_state=%0d trace=%0d epoch=%0d count=%0d checksum=%0d total=%0d",
            w1_mismatch, w2_mismatch, b1_mismatch, b2_mismatch,
            adam_state_mismatch, trace_mismatch, epoch_mismatch, count_mismatch,
            checksum_mismatch, total_mismatch);

        if (result_fh != 0) begin
            $fdisplay(result_fh, "lanes=%0d", LANES);
            $fdisplay(result_fh, "batch_size=%0d", BATCH_SIZE);
            $fdisplay(result_fh, "num_batches=%0d", NUM_BATCHES);
            $fdisplay(result_fh, "num_epochs=%0d", NUM_EPOCHS);
            $fdisplay(result_fh, "train_samples=%0d", TRAIN_SAMPLES);
            $fdisplay(result_fh, "epoch_count=%0d", epoch_count);
            $fdisplay(result_fh, "batch_count=%0d", batch_count);
            $fdisplay(result_fh, "sample_count=%0d", sample_count);
            $fdisplay(result_fh, "mse_accum=%0d", mse_accum);
            $fdisplay(result_fh, "cycle_count_last=%0d", cycle_count_last);
            $fdisplay(result_fh, "final_checksum=0x%08x", final_checksum);
            $fdisplay(result_fh, "w1_mismatch=%0d", w1_mismatch);
            $fdisplay(result_fh, "w2_mismatch=%0d", w2_mismatch);
            $fdisplay(result_fh, "b1_mismatch=%0d", b1_mismatch);
            $fdisplay(result_fh, "b2_mismatch=%0d", b2_mismatch);
            $fdisplay(result_fh, "adam_state_mismatch=%0d", adam_state_mismatch);
            $fdisplay(result_fh, "trace_mismatch=%0d", trace_mismatch);
            $fdisplay(result_fh, "epoch_mismatch=%0d", epoch_mismatch);
            $fdisplay(result_fh, "count_mismatch=%0d", count_mismatch);
            $fdisplay(result_fh, "checksum_mismatch=%0d", checksum_mismatch);
            $fdisplay(result_fh, "total_mismatch=%0d", total_mismatch);
            if (total_mismatch == 0)
                $fdisplay(result_fh, "status=PASS");
            else
                $fdisplay(result_fh, "status=FAIL");
            $fclose(result_fh);
        end

        if (total_mismatch == 0)
            $display("TEST_PASSED");
        else
            $display("TEST_FAILED");
        $finish;
    end

    initial begin
        #2000000000;
        if (done !== 1'b1) begin
            $display("TEST_TIMEOUT");
            $finish;
        end
    end

    always @(posedge clk) begin
        if (epoch_done) begin
            if (epoch_count == 0 || epoch_count > NUM_EPOCHS) begin
                epoch_mismatch = epoch_mismatch + 1;
                $display("EPOCH_COUNT_MISMATCH epoch_count=%0d", epoch_count);
            end else begin
                if (epoch_mse_last !== epoch_mse_expected[epoch_count - 1]) begin
                    epoch_mismatch = epoch_mismatch + 1;
                    $display("EPOCH_MSE_MISMATCH epoch=%0d actual=%0d expected=%0d",
                        epoch_count, epoch_mse_last, epoch_mse_expected[epoch_count - 1]);
                end
                if (epoch_checksum !== epoch_checksum_expected[epoch_count - 1]) begin
                    epoch_mismatch = epoch_mismatch + 1;
                    $display("EPOCH_CHECKSUM_MISMATCH epoch=%0d actual=0x%08x expected=0x%08x",
                        epoch_count, epoch_checksum, epoch_checksum_expected[epoch_count - 1]);
                end
            end
        end
    end

    always @(posedge clk) begin
        if (sample_done && sample_count > 0 && sample_count <= TRACE_SAMPLES) begin
            if (output_before_q !== trace_output_expected[sample_count - 1]) begin
                trace_mismatch = trace_mismatch + 1;
                $display("TRACE_MISMATCH output sample=%0d actual=%0d expected=%0d",
                    sample_count - 1, output_before_q, trace_output_expected[sample_count - 1]);
            end
            if (debug_delta2_q !== trace_delta2_expected[sample_count - 1]) begin
                trace_mismatch = trace_mismatch + 1;
                $display("TRACE_MISMATCH delta2 sample=%0d actual=%0d expected=%0d",
                    sample_count - 1, debug_delta2_q, trace_delta2_expected[sample_count - 1]);
            end
            if (debug_hidden0_q !== trace_hidden0_expected[sample_count - 1]) begin
                trace_mismatch = trace_mismatch + 1;
                $display("TRACE_MISMATCH hidden0 sample=%0d actual=%0d expected=%0d",
                    sample_count - 1, debug_hidden0_q, trace_hidden0_expected[sample_count - 1]);
            end
        end
    end

    task compare_final_memories;
        begin
            for (idx = 0; idx < W1_DEPTH; idx = idx + 1) begin
                if (dut.u_core.get_w1_flat(idx) !== w1_expected[idx]) begin
                    w1_mismatch = w1_mismatch + 1;
                    if (w1_mismatch <= 10)
                        $display("W1_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_w1_flat(idx), w1_expected[idx]);
                end
                if (dut.u_core.get_m_w1_flat(idx) !== m_w1_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("M_W1_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_m_w1_flat(idx), m_w1_expected[idx]);
                end
                if (dut.u_core.get_v_w1_flat(idx) !== v_w1_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("V_W1_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_v_w1_flat(idx), v_w1_expected[idx]);
                end
                if (dut.u_core.get_r_w1_flat(idx) !== r_w1_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("R_W1_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_r_w1_flat(idx), r_w1_expected[idx]);
                end
            end

            for (idx = 0; idx < N_HIDDEN; idx = idx + 1) begin
                if (dut.u_core.get_w2_flat(idx) !== w2_expected[idx]) begin
                    w2_mismatch = w2_mismatch + 1;
                    if (w2_mismatch <= 10)
                        $display("W2_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_w2_flat(idx), w2_expected[idx]);
                end
                if (dut.u_core.get_b1_flat(idx) !== b1_expected[idx]) begin
                    b1_mismatch = b1_mismatch + 1;
                    if (b1_mismatch <= 10)
                        $display("B1_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_b1_flat(idx), b1_expected[idx]);
                end
                if (dut.u_core.get_m_w2_flat(idx) !== m_w2_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("M_W2_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_m_w2_flat(idx), m_w2_expected[idx]);
                end
                if (dut.u_core.get_v_w2_flat(idx) !== v_w2_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("V_W2_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_v_w2_flat(idx), v_w2_expected[idx]);
                end
                if (dut.u_core.get_r_w2_flat(idx) !== r_w2_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("R_W2_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_r_w2_flat(idx), r_w2_expected[idx]);
                end
                if (dut.u_core.get_m_b1_flat(idx) !== m_b1_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("M_B1_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_m_b1_flat(idx), m_b1_expected[idx]);
                end
                if (dut.u_core.get_v_b1_flat(idx) !== v_b1_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("V_B1_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_v_b1_flat(idx), v_b1_expected[idx]);
                end
                if (dut.u_core.get_r_b1_flat(idx) !== r_b1_expected[idx]) begin
                    adam_state_mismatch = adam_state_mismatch + 1;
                    if (adam_state_mismatch <= 10)
                        $display("R_B1_MISMATCH idx=%0d actual=%0d expected=%0d",
                            idx, dut.u_core.get_r_b1_flat(idx), r_b1_expected[idx]);
                end
            end

            if (dut.u_core.b2_mem[0] !== b2_expected[0]) begin
                b2_mismatch = b2_mismatch + 1;
                $display("B2_MISMATCH actual=%0d expected=%0d", dut.u_core.b2_mem[0], b2_expected[0]);
            end
            if (dut.u_core.m_b2[0] !== m_b2_expected[0]) begin
                adam_state_mismatch = adam_state_mismatch + 1;
                $display("M_B2_MISMATCH actual=%0d expected=%0d", dut.u_core.m_b2[0], m_b2_expected[0]);
            end
            if (dut.u_core.v_b2[0] !== v_b2_expected[0]) begin
                adam_state_mismatch = adam_state_mismatch + 1;
                $display("V_B2_MISMATCH actual=%0d expected=%0d", dut.u_core.v_b2[0], v_b2_expected[0]);
            end
            if (dut.u_core.r_b2[0] !== r_b2_expected[0]) begin
                adam_state_mismatch = adam_state_mismatch + 1;
                $display("R_B2_MISMATCH actual=%0d expected=%0d", dut.u_core.r_b2[0], r_b2_expected[0]);
            end
        end
    endtask
endmodule
