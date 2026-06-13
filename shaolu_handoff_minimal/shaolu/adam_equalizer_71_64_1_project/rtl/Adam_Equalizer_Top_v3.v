`timescale 1ns/1ps

module Adam_Equalizer_Top_v3 #(
    parameter integer TOTAL_TAP = 71,
    parameter integer N_HIDDEN = 64,
    parameter integer LANES = 16,
    parameter integer DATA_WIDTH = 12,
    parameter integer STATE_WIDTH = 32,
    parameter integer BATCH_SIZE = 64,
    parameter integer NUM_BATCHES = 4,
    parameter integer TRAIN_SAMPLES = 256,
    parameter X_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/x_train_packed.mem",
    parameter Y_TRAIN_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/y_train.mem",
    parameter W1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/w1_init.mem",
    parameter W2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/w2_init.mem",
    parameter B1_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/b1_init.mem",
    parameter B2_INIT_FILE = "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project/data_v2/b2_init.mem"
) (
    input  wire clk,
    input  wire rst,
    input  wire start,
    output wire busy,
    output wire done,
    output wire sample_done,
    output wire batch_done,
    output wire [7:0] sample_index_done,
    output wire [7:0] batch_count,
    output wire [15:0] sample_count,
    output wire signed [15:0] output_before_q,
    output wire signed [15:0] debug_delta2_q,
    output wire signed [DATA_WIDTH-1:0] debug_hidden0_q,
    output wire [63:0] mse_accum,
    output wire [31:0] cycle_count_last,
    output wire [31:0] final_checksum
);
    Adam_Equalizer_Core_v3 #(
        .TOTAL_TAP(TOTAL_TAP),
        .N_HIDDEN(N_HIDDEN),
        .LANES(LANES),
        .DATA_WIDTH(DATA_WIDTH),
        .STATE_WIDTH(STATE_WIDTH),
        .BATCH_SIZE(BATCH_SIZE),
        .NUM_BATCHES(NUM_BATCHES),
        .TRAIN_SAMPLES(TRAIN_SAMPLES),
        .X_TRAIN_FILE(X_TRAIN_FILE),
        .Y_TRAIN_FILE(Y_TRAIN_FILE),
        .W1_INIT_FILE(W1_INIT_FILE),
        .W2_INIT_FILE(W2_INIT_FILE),
        .B1_INIT_FILE(B1_INIT_FILE),
        .B2_INIT_FILE(B2_INIT_FILE)
    ) u_core (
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
endmodule
