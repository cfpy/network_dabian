module FP #(
    parameter MAIN_TAP          = 1,
    parameter PRE_TAP           = 35,
    parameter POST_TAP          = 35,
    parameter TOTAL_TAP         = 71,
    parameter INPUT_DATA_WIDTH  = 12,
    parameter N_HIDDEN          = 64,
    parameter LOGIT_THRESH_Q    = 18,
    parameter CLASSIFIER_MODE   = 0,
    parameter CLASS_THRESH_05_Q = 8,
    parameter CLASS_THRESH_15_Q = 24,
    parameter CLASS_THRESH_25_Q = 40
) (
    input  wire clk,
    input  wire reset,
    output reg  [2*MAIN_TAP-1:0] output_result,
    input  wire [INPUT_DATA_WIDTH*TOTAL_TAP-1:0] input_data_all
);
    localparam W1_DEPTH = TOTAL_TAP * N_HIDDEN;
    localparam W2_DEPTH = N_HIDDEN * MAIN_TAP;
    localparam B1_DEPTH = N_HIDDEN;
    localparam B2_DEPTH = MAIN_TAP;

    reg signed [INPUT_DATA_WIDTH-1:0] w1_rom [0:W1_DEPTH-1];
    reg signed [INPUT_DATA_WIDTH-1:0] w2_rom [0:W2_DEPTH-1];
    reg signed [INPUT_DATA_WIDTH-1:0] b1_rom [0:B1_DEPTH-1];
    reg signed [INPUT_DATA_WIDTH-1:0] b2_rom [0:B2_DEPTH-1];

    wire signed [INPUT_DATA_WIDTH*W1_DEPTH-1:0] weight_input_to_hidden_internal;
    wire signed [INPUT_DATA_WIDTH*W2_DEPTH-1:0] weight_hidden_to_output_internal;
    wire signed [INPUT_DATA_WIDTH*B1_DEPTH-1:0] bias_hidden_internal;
    wire signed [INPUT_DATA_WIDTH*B2_DEPTH-1:0] bias_output_internal;

    wire signed [INPUT_DATA_WIDTH*MAIN_TAP-1:0] decision_layer_output;
    wire [2*MAIN_TAP-1:0] decision_layer_flag;

    (* max_fanout = "16" *) reg [INPUT_DATA_WIDTH*TOTAL_TAP-1:0] input_data_all_reg;

    genvar gi;

    function [1:0] classify_from_logit;
        input signed [INPUT_DATA_WIDTH-1:0] z_q;
        reg signed [INPUT_DATA_WIDTH-1:0] thr;
        reg signed [INPUT_DATA_WIDTH-1:0] t05;
        reg signed [INPUT_DATA_WIDTH-1:0] t15;
        reg signed [INPUT_DATA_WIDTH-1:0] t25;
        begin
            thr = LOGIT_THRESH_Q;
            t05 = CLASS_THRESH_05_Q;
            t15 = CLASS_THRESH_15_Q;
            t25 = CLASS_THRESH_25_Q;

            if (CLASSIFIER_MODE == 1) begin
                if (z_q < t05)
                    classify_from_logit = 2'd0;
                else if (z_q < t15)
                    classify_from_logit = 2'd1;
                else if (z_q < t25)
                    classify_from_logit = 2'd2;
                else
                    classify_from_logit = 2'd3;
            end else begin
                if (z_q < -thr)
                    classify_from_logit = 2'd0;
                else if (z_q < 0)
                    classify_from_logit = 2'd1;
                else if (z_q < thr)
                    classify_from_logit = 2'd2;
                else
                    classify_from_logit = 2'd3;
            end
        end
    endfunction

    initial begin
        $readmemb("w1.mem", w1_rom);
        $readmemb("w2.mem", w2_rom);
        $readmemb("b1.mem", b1_rom);
        $readmemb("b2.mem", b2_rom);
    end

    generate
        for (gi = 0; gi < W1_DEPTH; gi = gi + 1) begin : g_w1
            assign weight_input_to_hidden_internal[gi*INPUT_DATA_WIDTH +: INPUT_DATA_WIDTH] = w1_rom[gi];
        end
        for (gi = 0; gi < W2_DEPTH; gi = gi + 1) begin : g_w2
            assign weight_hidden_to_output_internal[gi*INPUT_DATA_WIDTH +: INPUT_DATA_WIDTH] = w2_rom[gi];
        end
        for (gi = 0; gi < B1_DEPTH; gi = gi + 1) begin : g_b1
            assign bias_hidden_internal[gi*INPUT_DATA_WIDTH +: INPUT_DATA_WIDTH] = b1_rom[gi];
        end
        for (gi = 0; gi < B2_DEPTH; gi = gi + 1) begin : g_b2
            assign bias_output_internal[gi*INPUT_DATA_WIDTH +: INPUT_DATA_WIDTH] = b2_rom[gi];
        end

        for (gi = 0; gi < MAIN_TAP; gi = gi + 1) begin : g_cls
            wire signed [INPUT_DATA_WIDTH-1:0] logit_i;
            assign logit_i = decision_layer_output[gi*INPUT_DATA_WIDTH +: INPUT_DATA_WIDTH];
            assign decision_layer_flag[2*gi +: 2] = classify_from_logit(logit_i);
        end
    endgenerate

    always @(posedge clk) begin
        if (reset)
            input_data_all_reg <= {INPUT_DATA_WIDTH*TOTAL_TAP{1'b0}};
        else
            input_data_all_reg <= input_data_all;
    end

    Network #(
        .DataWidth(INPUT_DATA_WIDTH),
        .N_HiddenLayer(1),
        .N_InputNeurons(TOTAL_TAP),
        .N_HiddenNeurons(N_HIDDEN),
        .N_OutputNeurons(MAIN_TAP),
        .ACC_WIDTH(40),
        .SCALE_SHIFT_H(9),
        .SCALE_SHIFT_O(11),
        .TREE_PIPE_EVERY(1),
        .TREE_PIPE_EVERY_OUT(1),
        .PIPE_AFTER_TREE(1)
    ) u_network (
        .clk(clk),
        .reset(reset),
        .Input_Layer_Data(input_data_all_reg),
        .Weights_Layer_1(weight_input_to_hidden_internal),
        .Bias_Layer_1(bias_hidden_internal),
        .Weights_Output_Layer(weight_hidden_to_output_internal),
        .Bias_Output_Layer(bias_output_internal),
        .Output_Data(decision_layer_output)
    );

    always @(posedge clk) begin
        if (reset)
            output_result <= {2*MAIN_TAP{1'b0}};
        else
            output_result <= decision_layer_flag;
    end

endmodule
