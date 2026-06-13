$repoRoot = Split-Path -Parent $PSScriptRoot
$topPath = Get-ChildItem -LiteralPath (Join-Path $repoRoot "fixed\shinFPGA\shinFPGA.srcs\sources_1\imports") -Recurse -Filter Top_Wrapper.v |
    Select-Object -First 1 -ExpandProperty FullName
if (-not $topPath) {
    throw "Top_Wrapper.v not found"
}

$content = @'
`timescale 1ns / 1ps

module Top_Wrapper #(
    parameter MAIN_TAP         = 32,
    parameter TOTAL_TAP        = 96,
    parameter INPUT_DATA_WIDTH = 12,
    parameter N_HIDDEN         = 64
)(
    input  wire clk_p,
    input  wire clk_n,
    input  wire reset,
    output wire [7:0] tx_result_led
);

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

    reg [7:0] fake_data_cnt;
    reg [3:0] valid_gen_cnt;
    wire fake_rx_valid = (valid_gen_cnt == 4'd15);

    always @(posedge sys_clk) begin
        if (sys_rst) begin
            fake_data_cnt <= 8'h00;
            valid_gen_cnt <= 4'd0;
        end else begin
            valid_gen_cnt <= valid_gen_cnt + 1'b1;
            if (fake_rx_valid)
                fake_data_cnt <= fake_data_cnt + 1'b1;
        end
    end

    reg [INPUT_DATA_WIDTH*TOTAL_TAP-1:0] input_buffer;
    always @(posedge sys_clk) begin
        if (sys_rst) begin
            input_buffer <= 0;
        end else if (fake_rx_valid) begin
            input_buffer <= {input_buffer[(INPUT_DATA_WIDTH*TOTAL_TAP-9):0], fake_data_cnt};
        end
    end

    wire [2*MAIN_TAP-1:0] core_result;
    FP #(
        .MAIN_TAP(MAIN_TAP),
        .TOTAL_TAP(TOTAL_TAP),
        .INPUT_DATA_WIDTH(INPUT_DATA_WIDTH),
        .N_HIDDEN(N_HIDDEN)
    ) u_core (
        .clk(sys_clk),
        .reset(sys_rst),
        .input_data_all(input_buffer),
        .output_result(core_result)
    );

    // LED debug mapping for board-level visual verification.
    // LED7: system heartbeat from clk_wiz output clock.
    // LED6: clk_wiz locked.
    // LED5: system running, high after reset is released.
    // LED4: input event heartbeat, toggles as fake_rx_valid keeps firing.
    // LED3: result-change heartbeat, toggles when core_result changes.
    // LED2:1: scanned 2-bit class of one output neuron.
    // LED0: scan indicator for cycling through 32 output neurons.
    reg [31:0] heartbeat_cnt;
    reg [22:0] input_event_cnt;
    reg [22:0] result_change_cnt;
    reg [2*MAIN_TAP-1:0] core_result_d;

    always @(posedge sys_clk) begin
        if (sys_rst) begin
            heartbeat_cnt     <= 32'd0;
            input_event_cnt   <= 23'd0;
            result_change_cnt <= 23'd0;
            core_result_d     <= {2*MAIN_TAP{1'b0}};
        end else begin
            heartbeat_cnt <= heartbeat_cnt + 1'b1;
            if (fake_rx_valid)
                input_event_cnt <= input_event_cnt + 1'b1;
            if (core_result != core_result_d)
                result_change_cnt <= result_change_cnt + 1'b1;
            core_result_d <= core_result;
        end
    end

    wire [4:0] scan_idx = heartbeat_cnt[31:27];
    wire [1:0] scanned_class = core_result[scan_idx*2 +: 2];

    assign tx_result_led = {
        heartbeat_cnt[26],
        locked,
        ~sys_rst,
        input_event_cnt[22],
        result_change_cnt[22],
        scanned_class,
        scan_idx[0]
    };

endmodule
'@

Set-Content -LiteralPath $topPath -Value $content -Encoding ASCII
