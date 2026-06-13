`timescale 1ns/1ps

module Adam_Equalizer_v2_tb;
    localparam integer TOTAL_TAP = 71;
    localparam integer N_HIDDEN = 64;
    localparam integer LANES = 16;
    localparam integer DATA_WIDTH = 12;
    localparam integer STATE_WIDTH = 32;
    localparam integer BATCH_SIZE = 64;
    localparam integer NUM_BATCHES = 4;
    localparam integer TRAIN_SAMPLES = 256;
    localparam integer TRACE_SAMPLES = 4;
    localparam integer W1_DEPTH = TOTAL_TAP * N_HIDDEN;
    localparam [31:0] EXPECTED_FINAL_CHECKSUM = 32'h0037917B;

    reg clk;
    reg rst;
    reg start;

    wire busy;
    wire done;
    wire sample_done;
    wire batch_done;
    wire [7:0] sample_index_done;
    wire [7:0] batch_count;
    wire [15:0] sample_count;
    wire signed [15:0] output_before_q;
    wire signed [15:0] debug_delta2_q;
    wire signed [DATA_WIDTH-1:0] debug_hidden0_q;
    wire [63:0] mse_accum;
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
    reg signed [15:0] trace_output_expected [0:TRACE_SAMPLES-1];
    reg signed [15:0] trace_delta2_expected [0:TRACE_SAMPLES-1];
    reg signed [DATA_WIDTH-1:0] trace_hidden0_expected [0:TRACE_SAMPLES-1];

    Adam_Equalizer_Top_v2 #(
        .TOTAL_TAP(TOTAL_TAP),
        .N_HIDDEN(N_HIDDEN),
        .LANES(LANES),
        .DATA_WIDTH(DATA_WIDTH),
        .STATE_WIDTH(STATE_WIDTH),
        .BATCH_SIZE(BATCH_SIZE),
        .NUM_BATCHES(NUM_BATCHES),
        .TRAIN_SAMPLES(TRAIN_SAMPLES)
    ) dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .busy(busy),
        .done(done),
        .sample_done(sample_done),
        .batch_done(batch_done),
        .sample_index_done(sample_index_done),
        .batch_count(batch_count),
        .sample_count(sample_count),
        .output_before_q(output_before_q),
        .debug_delta2_q(debug_delta2_q),
        .debug_hidden0_q(debug_hidden0_q),
        .mse_accum(mse_accum),
        .cycle_count_last(cycle_count_last),
        .final_checksum(final_checksum)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    initial begin
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/w1_expected.mem", w1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/w2_expected.mem", w2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/b1_expected.mem", b1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/b2_expected.mem", b2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/m_w1_expected.mem", m_w1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/m_w2_expected.mem", m_w2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/m_b1_expected.mem", m_b1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/m_b2_expected.mem", m_b2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/v_w1_expected.mem", v_w1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/v_w2_expected.mem", v_w2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/v_b1_expected.mem", v_b1_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/v_b2_expected.mem", v_b2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/trace_output_before.mem", trace_output_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/trace_delta2.mem", trace_delta2_expected);
        $readmemb("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/trace_hidden0.mem", trace_hidden0_expected);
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
        if (batch_count !== NUM_BATCHES)
            count_mismatch = count_mismatch + 1;
        if (sample_count !== TRAIN_SAMPLES)
            count_mismatch = count_mismatch + 1;
        if (final_checksum !== EXPECTED_FINAL_CHECKSUM)
            checksum_mismatch = checksum_mismatch + 1;

        total_mismatch = w1_mismatch + w2_mismatch + b1_mismatch
            + b2_mismatch + adam_state_mismatch + trace_mismatch
            + count_mismatch + checksum_mismatch;

        result_fh = $fopen("C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/outputs/adam_equalizer_v2_sim_result.txt", "w");
        $display("ADAM_V2_SUMMARY batch_count=%0d sample_count=%0d mse_accum=%0d cycle_count_last=%0d final_checksum=0x%08x",
            batch_count, sample_count, mse_accum, cycle_count_last, final_checksum);
        $display("ADAM_V2_MISMATCH w1=%0d w2=%0d b1=%0d b2=%0d adam_state=%0d trace=%0d count=%0d checksum=%0d total=%0d",
            w1_mismatch, w2_mismatch, b1_mismatch, b2_mismatch,
            adam_state_mismatch, trace_mismatch, count_mismatch,
            checksum_mismatch, total_mismatch);

        if (result_fh != 0) begin
            $fdisplay(result_fh, "lanes=%0d", LANES);
            $fdisplay(result_fh, "batch_size=%0d", BATCH_SIZE);
            $fdisplay(result_fh, "num_batches=%0d", NUM_BATCHES);
            $fdisplay(result_fh, "train_samples=%0d", TRAIN_SAMPLES);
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
        #100000000;
        if (done !== 1'b1) begin
            $display("TEST_TIMEOUT");
            $finish;
        end
    end

    always @(posedge clk) begin
        if (sample_done && sample_index_done < TRACE_SAMPLES) begin
            if (output_before_q !== trace_output_expected[sample_index_done]) begin
                trace_mismatch = trace_mismatch + 1;
                $display("TRACE_MISMATCH output sample=%0d actual=%0d expected=%0d",
                    sample_index_done, output_before_q, trace_output_expected[sample_index_done]);
            end
            if (debug_delta2_q !== trace_delta2_expected[sample_index_done]) begin
                trace_mismatch = trace_mismatch + 1;
                $display("TRACE_MISMATCH delta2 sample=%0d actual=%0d expected=%0d",
                    sample_index_done, debug_delta2_q, trace_delta2_expected[sample_index_done]);
            end
            if (debug_hidden0_q !== trace_hidden0_expected[sample_index_done]) begin
                trace_mismatch = trace_mismatch + 1;
                $display("TRACE_MISMATCH hidden0 sample=%0d actual=%0d expected=%0d",
                    sample_index_done, debug_hidden0_q, trace_hidden0_expected[sample_index_done]);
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
        end
    endtask
endmodule
