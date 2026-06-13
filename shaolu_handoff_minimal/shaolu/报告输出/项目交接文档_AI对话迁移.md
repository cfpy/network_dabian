# FPGA 神经网络均衡器项目交接文档

## 1. 最终目标

用户的总体目标是完成“面向超高速光互连的神经网络均衡技术”中的 FPGA 硬件实现与测试部分，并形成可写入正式报告的证据链。

当前目标已经分成两条线：

1. **前向推理上板验证**：把训练好的 PAM4 神经网络均衡器映射到 XCVU9P / VCU118P FPGA 上，用 ILA 验证 FPGA 推理结果与 MATLAB 定点结果一致，并统计 BER。
2. **反向传播/Adam 训练硬件实现**：实现一个 71-64-1 PAM4 神经网络均衡器训练核心，包含前向传播、反向传播、Adam 更新、best model 保存、学习率衰减、完整验证 BER 统计，并完成 XSim 仿真和 Vivado OOC 综合评估。

最新有效工作目录是：

`C:\Users\19145\Desktop\dc\shaolu`

注意：旧目录 `C:\Users\19145\Desktop\dc_codex\shaolu` 可能仍存在，也可能被 Codex 工作区锁定或残留。后续接手时优先使用 `C:\Users\19145\Desktop\dc\shaolu`。

## 2. 项目背景和技术栈

硬件平台：

- FPGA：Xilinx XCVU9P，用户也称 XCVU118P / VCU118P。
- Vivado：`D:\Xilinx\Vivado\2024.1`
- MATLAB：`D:\MATLAB\R2025b`
- 主要验证方式：Vivado synthesis/implementation/bitstream、Hardware Manager、ILA、XSim、OOC synthesis。
- 主要语言：Verilog、Tcl、MATLAB、Python。
- 数据来源：`C:\Users\19145\Desktop\dc\shaolu\lightdata\realdata\data\matlab_pam4_data_0.5km_128G_0dbm.mat`

网络结构和算法：

- 当前前向/训练核心统一为 `71 tap -> 64 hidden -> 1 linear output`。
- 激活函数：Leaky ReLU。
- PAM4 标签：`0/1/2/3`，由原始 `-3/-1/1/3` 映射得到。
- 判决阈值：`0.5/1.5/2.5`，对应定点阈值 `8/24/40`。
- 权重/输入主要为 12-bit 定点；Adam v10 中 master weight 使用 32-bit Q16 residual 形式。
- Adam 训练参数：`BATCH_SIZE=512`，`NUM_EPOCHS=200`，训练窗口 `9930`，完整验证窗口 `200000`。

## 3. 已完成的工作

前向上板验证线：

- 修复了早期 bitstream 烧录时的 `ERROR: [Labtools 27-3165] End of startup status: LOW` 排查方向，最终不是板子坏，而是工程/约束/调试方式需要调整。
- 修复 LED 显示异常问题。之前 LED7 不亮，后来通过重新检查 LED 引脚映射/极性/约束解决，烧录后 LED 正常。
- 建立 lightdata 专用前向 ILA 工程：`C:\Users\19145\Desktop\dc\shaolu\lightdata_real_0p5km_0dbm_ila_project`
- 生成 lightdata 专用 `.bit/.ltx`：
  - `C:\Users\19145\Desktop\dc\shaolu\lightdata_real_0p5km_0dbm_ila_project\outputs\Top_Wrapper_lightdata_real_0p5km_0dbm_ila.bit`
  - `C:\Users\19145\Desktop\dc\shaolu\lightdata_real_0p5km_0dbm_ila_project\outputs\Top_Wrapper_lightdata_real_0p5km_0dbm_ila.ltx`
- 前向 ILA 工程目标样本数为 `60000`，最终应看到 `checked_count=0xEA60`、`dataset_done=1`。
- lightdata 前向选择了策略 B，即 `0/1/2/3` 标签和 `0.5/1.5/2.5` 分类阈值。
- 前向 60000 条验证结果来自 `C:\Users\19145\Desktop\dc\shaolu\lightdata_fpga_mem\real_0p5km_0dbm_60000\selection_summary.txt`：`valid_symbol_errors_60000=22`，`valid_bit_errors_60000=23`，BER 为 `1.91666666667e-4`。
- ILA 中 `pred_mismatch_count=0` 代表 FPGA 推理与 MATLAB `y_pred` 定点预测一致；`valid_symbol_error_count/valid_bit_error_count` 代表模型相对真实标签 `y_valid` 的误码性能。

反向传播/Adam 训练线：

- 建立 Adam 训练型均衡器工程：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project`
- v1 到 v8 做过逐步完善，v9 因综合不友好被删除，最终保留并推荐使用 v10。
- v10 实现了 LANES=16 的复用流水结构，保留可综合性：
  - forward hidden MAC 使用 16-lane 分组。
  - output MAC 使用 16-lane 分组。
  - `w2/b1` 回传累加使用 16-lane 分组。
  - `w1` 梯度累加保持顺序方式，以保证 Vivado OOC 综合可完成。
- v10 支持完整 200 epoch 训练、子集验证、best model 保存、学习率衰减、训练结束后恢复 best model 并做 200000 条完整验证。
- v10 full XSim 已通过，结果文件是 `C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\adam_equalizer_v10_full_result.txt`。
- v10 full 关键结果：`status=PASS`，`valid_checked_count=200000`，`valid_symbol_error_count=170`，`valid_bit_error_count=170`，最终 BER 为 `4.25e-4`。
- v10 full 周期数：`cycle_count_last=10941326035`。
- v8 full 周期数此前为 `21092106067`，所以 v10 full 约 `1.93x` 周期加速。
- v10 smoke 相对 v8 smoke 约 `2.89x` 加速。
- v10 OOC 综合已完成，报告在：
  - `C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\synth_adam_v10_ooc_utilization.rpt`
  - `C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\synth_adam_v10_ooc_timing_summary.rpt`
- v10 OOC 资源：CLB LUTs `255977`，CLB Registers `16622`，BRAM Tile `320.5`，DSP `114`，URAM `0`。
- OOC timing 当前没有约束时钟，因此只作为综合和资源检查，不等价于最终时序收敛。

报告线：

- 已写过第四章“FPGA 硬件实现与测试”，并插入前向 ILA 工程图、资源图、时序图、ILA 截图等。
- 已生成 Adam 训练型硬件仿真总结报告：`C:\Users\19145\Desktop\dc\shaolu\报告输出\Adam训练型PAM4神经网络均衡器硬件仿真总结报告_含均衡前后误码对比.docx`
- 最新报告额外补充了“无均衡直接判决 vs 训练后神经网络均衡”的误码对比：
  - 无均衡直接判决：`symbol_error=147652`，`bit_error=198094`，BER `0.495235`
  - 训练后 NN 均衡：`symbol_error=170`，`bit_error=170`，BER `0.000425`
  - BER 降低约 `1165.3x`
- 对比图和可复现脚本在：
  - `C:\Users\19145\Desktop\dc\shaolu\报告输出\equalization_ber_comparison\equalization_ber_comparison.png`
  - `C:\Users\19145\Desktop\dc\shaolu\报告输出\equalization_ber_comparison\equalization_ber_comparison.csv`
  - `C:\Users\19145\Desktop\dc\shaolu\报告输出\equalization_ber_comparison\generate_equalization_ber_comparison.py`

## 4. 修改过的文件及关键代码

前向 lightdata ILA 相关：

- `C:\Users\19145\Desktop\dc\shaolu\tools\Top_Wrapper_lightdata_ila_verify.v`
- `C:\Users\19145\Desktop\dc\shaolu\tools\FP_lightdata.v`
- `C:\Users\19145\Desktop\dc\shaolu\tools\export_lightdata_real_0p5km_0dbm_compare.m`
- `C:\Users\19145\Desktop\dc\shaolu\tools\pack_lightdata_ila_verify_mem.py`
- `C:\Users\19145\Desktop\dc\shaolu\tools\create_lightdata_real_0p5km_0dbm_ila_project.tcl`
- `C:\Users\19145\Desktop\dc\shaolu\tools\build_lightdata_real_0p5km_0dbm_ila_bit.tcl`

`Top_Wrapper_lightdata_ila_verify.v` 的关键参数和计数器：

```verilog
parameter MAIN_TAP          = 1,
parameter TOTAL_TAP         = 71,
parameter INPUT_DATA_WIDTH  = 12,
parameter N_HIDDEN          = 64,
parameter NUM_SAMPLES       = 60000,
parameter SETTLE_CYCLES     = 32,
parameter SAMPLE_IDX_WIDTH  = 16,
parameter CLASS_THRESH_05_Q = 8,
parameter CLASS_THRESH_15_Q = 24,
parameter CLASS_THRESH_25_Q = 40
```

```verilog
reg [15:0] pred_mismatch_count;
reg [31:0] valid_symbol_error_count;
reg [31:0] valid_bit_error_count;
reg [15:0] checked_count;
reg dataset_done;
```

Adam v10 训练核心：

- `C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\rtl\Adam_Equalizer_Core_v10.v`
- `C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\rtl\Adam_Equalizer_Top_v10.v`
- `C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\sim\Adam_Equalizer_v10_smoke_tb.v`
- `C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\scripts\synth_adam_v10_ooc.tcl`
- `C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\README_adam_v10.md`

v10 顶层关键参数：

```verilog
parameter integer TOTAL_TAP = 71,
parameter integer N_HIDDEN = 64,
parameter integer LANES = 16,
parameter integer DATA_WIDTH = 12,
parameter integer STATE_WIDTH = 32,
parameter integer MASTER_WIDTH = 32,
parameter integer MASTER_SHIFT = 16,
parameter integer BATCH_SIZE = 512,
parameter integer LAST_BATCH_SIZE = 202,
parameter integer NUM_BATCHES = 20,
parameter integer NUM_EPOCHS = 200,
parameter integer TRAIN_SAMPLES = 9930,
parameter integer VALID_SUBSET_SAMPLES = 8192,
parameter integer VALID_FULL_SAMPLES = 200000,
parameter integer VALID_INTERVAL = 10,
parameter integer LR_PATIENCE = 3,
parameter integer MAX_LR_DECAYS = 4
```

v10 核心状态机覆盖：

```verilog
S_HIDDEN_MAC, S_OUTPUT_MAC, S_DELTA,
S_ACCUM_W2B1, S_ACCUM_W1,
S_UPDATE_MV, S_UPDATE_SQRT_STEP, S_UPDATE_DIV_STEP,
S_BEST_SAVE, S_BEST_RESTORE,
S_POST_SUBSET_VAL, S_START_FULL_VAL
```

v10 输出指标包括：

```verilog
valid_checked_count
valid_symbol_error_count
valid_bit_error_count
best_bit_error_count
best_symbol_error_count
best_epoch
lr_decay_count
eta_q16_current
```

重要路径注意：

- `Adam_Equalizer_Top_v10.v` 里有绝对路径参数，当前指向 `C:/Users/19145/Desktop/dc/shaolu/...`。
- 如果迁移目录，例如把 `dc` 改名或移动到 E 盘，必须同步修改这些 Verilog 参数里的绝对路径，否则 `$readmemb` 会读不到数据。

## 5. 已做出的重要决定及原因

- `N_HIDDEN=64` 保留。原因：XCVU9P 资源足够，前向工程和 lightdata 训练口径都能支持 71-64-1。
- lightdata 前向工程选择标签策略 B，即 `0/1/2/3`。原因：60000 条验证中策略 B 的 BER 是 `0.0001916667`，明显优于原始 `-3/-1/1/3` 策略。
- FPGA vs MATLAB 定点一致性用 `y_pred` 判断，不能用 `y_valid`。原因：`y_pred` 是 MATLAB 定点模型输出，适合验证 FPGA 复现；`y_valid` 是真实标签，适合统计模型误码性能。
- ILA 判断标准不是 LED 闪烁。原因：LED 只能证明时钟/状态大致运行，不能证明神经网络算对；正确性必须看 `pred_mismatch_count`、`valid_symbol_error_count`、`valid_bit_error_count`、`checked_count`、`dataset_done`。
- “均衡前 BER”定义为原始接收数据无均衡直接判决。原因：前向推理本身就是均衡器作用过程，不应把“训练前随机网络输出”叫做均衡前。
- Adam v10 采用 LANES=16 而不是全并行。原因：全并行会导致 DSP/寄存器/组合逻辑爆炸，v10 的目标是在速度和可综合性之间折中。
- v10 保留 `w1` 梯度顺序累加。原因：`w1` 规模最大，为 `71*64=4544`，完全并行会让 OOC 综合很难收敛。
- v10 使用高精度 master weight。原因：只用 12-bit 权重直接训练会导致小学习率更新被 LSB 吃掉，训练效果差。
- v10 保存 best inference weights，不保存 best Adam `m/v` 状态。原因：best 只用于最终恢复和验证，不用于回滚后继续训练。
- v10 只做 XSim 和 OOC 综合，不上板。原因：训练核心不是完整板级工程，没有 ADC/SerDes/AXI/JTAG 控制/bitstream/约束闭环。

## 6. 当前错误、测试结果和未解决问题

当前已通过的测试结果：

- 前向 lightdata ILA 60000 条：`pred_mismatch_count=0`，`valid_symbol_error_count=22`，`valid_bit_error_count=23`，`checked_count=0xEA60`，`dataset_done=1`。
- Adam v10 full XSim：`status=PASS`，`weight_mismatch=0`，`master_mismatch=0`，`adam_state_mismatch=0`，`best_mismatch=0`，`count_mismatch=0`。
- Adam v10 full 验证：`valid_checked_count=200000`，`valid_symbol_error_count=170`，`valid_bit_error_count=170`，BER `4.25e-4`。
- Adam v10 OOC 综合：`synth_design completed successfully`，`0 errors`，`0 critical warnings`。
- 最新报告已渲染检查过，新增均衡前后图表显示正常。

当前未解决或需要注意的问题：

- v10 OOC timing 没有正式时钟约束，因此不能说“v10 已时序收敛”。只能说 OOC 综合和资源评估通过。
- v10 没有生成 bitstream，没有上板验证，不能表述为“完整训练器已经在 FPGA 板上实时运行”。
- v10 不包含 ADC、SerDes、CDR、实时采样同步、AXI/UART/PCIe/JTAG 控制接口。
- 前向 ILA 工程中物理 reset 按键不一定接入设计内 `sys_rst`，所以“按 reset 没反应”不一定是 bug；ILA 抓取时主要看 `dataset_done/checked_count/counter`。
- 如果 Hardware Manager 出现 `Xicom 50-38 Unable to connect to debug core(s)`，通常先断开/重连 `hw_server` 和 `open_hw_target`，不是先改 RTL。
- 目录已经从 `dc_codex` 迁移到 `dc`，但一些旧摘要文件里仍记录旧路径。这些旧路径是历史记录，不一定代表当前有效文件位置。

## 7. 不要重复尝试的方法

- 不要继续把早期 `End of startup status: LOW` 归因于板子损坏。此前已经按代码/约束方向处理，LED 和烧录问题已经解决。
- 不要用 LED 闪烁作为神经网络正确性的最终证据。LED 只能做运行状态提示。
- 不要把 `expected_result` 错接成 `y_valid` 后再用 `pred_mismatch_count` 判断 FPGA 是否复现 MATLAB。`pred_mismatch_count` 应该对比 `y_pred`。
- 不要把 `match=0` 或 `mismatch_count=0x400` 直接判定为 RTL 错。之前一个重要原因是 ILA 没有先 arm 再让设计从头跑，或者数据/settle 对齐不正确。
- 不要回到 `N_HIDDEN=32` 作为默认方案。当前 lightdata 和 v10 均以 `N_HIDDEN=64` 为主。
- 不要再优先尝试全并行 Adam。DSP 和综合压力过大，v10 的复用流水是更稳妥的路线。
- 不要继续使用 v9。v9 是速度优先但综合不友好的中间版本，已经在 v10 成功后删除。
- 不要把“均衡前 BER”理解成“随机初始网络前向 BER”。正式报告采用“原始接收数据直接 PAM4 判决”作为无均衡基线。
- 不要轻易重新跑 Vivado 完整综合实现和 bitstream，除非确实要改板级工程。大多数报告、仿真、文档工作不需要重新实现。

## 8. 下一步建议

1. 如果目标是继续完善报告：检查 `Adam训练型PAM4神经网络均衡器硬件仿真总结报告_含均衡前后误码对比.docx` 的语言，把“未实现内容”表述保持准确，不要夸大为完整高速光接收链路。
2. 如果目标是进一步硬件化 v10：为 v10 建立真正的 Vivado 工程，补时钟约束、复位、AXI/JTAG 控制接口、BRAM 数据装载方式，然后再考虑 bitstream。
3. 如果目标是上板训练核心：先不要直接上完整 200 epoch，建议做小规模 v10 smoke bitstream 或 ILA 验证版本，只暴露状态机、epoch、batch、error counters。
4. 如果目标是压缩工程便于传输：可以删除 `.Xil`、`xsim.dir`、Vivado run 中间目录、PDF 渲染临时目录，但保留 RTL、scripts、data_v8_full、outputs、README、报告输出。
5. 如果目录迁移到 E 盘或改名：先全局搜索 `C:/Users/19145/Desktop/dc/shaolu` 和 `C:\Users\19145\Desktop\dc\shaolu`，重点修改 Verilog `$readmemb` 参数、Tcl 路径和报告生成脚本。
6. 如果要重跑 v10 full XSim：预计耗时较长，先跑 smoke，再跑 full；不要边改路径边跑 full，先确认 `$readmemb` 全部正常。

## 9. 继续工作所需的完整提示词

```markdown
你接手的是一个 FPGA 神经网络 PAM4 光互连均衡器项目。请先阅读以下背景，不要重新从零开始。

当前有效工作目录是：
C:\Users\19145\Desktop\dc\shaolu

注意：旧目录 C:\Users\19145\Desktop\dc_codex\shaolu 可能仍存在，但当前有效成果主要在 dc\shaolu。后续所有文件读取、报告修改、脚本运行优先使用 C:\Users\19145\Desktop\dc\shaolu。

硬件和软件环境：
- FPGA: Xilinx XCVU9P / VCU118P
- Vivado: D:\Xilinx\Vivado\2024.1
- MATLAB: D:\MATLAB\R2025b
- 数据文件: C:\Users\19145\Desktop\dc\shaolu\lightdata\realdata\data\matlab_pam4_data_0.5km_128G_0dbm.mat
- 当前网络结构: 71 tap 输入, 64 hidden, 1 linear output
- 标签口径: PAM4 0/1/2/3
- 判决阈值: 0.5/1.5/2.5，对应定点 8/24/40

已经完成的前向上板工程：
- 工程目录: C:\Users\19145\Desktop\dc\shaolu\lightdata_real_0p5km_0dbm_ila_project
- bit 文件: C:\Users\19145\Desktop\dc\shaolu\lightdata_real_0p5km_0dbm_ila_project\outputs\Top_Wrapper_lightdata_real_0p5km_0dbm_ila.bit
- ltx 文件: C:\Users\19145\Desktop\dc\shaolu\lightdata_real_0p5km_0dbm_ila_project\outputs\Top_Wrapper_lightdata_real_0p5km_0dbm_ila.ltx
- ILA 判断指标: dataset_done=1, checked_count=0xEA60, pred_mismatch_count=0, valid_symbol_error_count=22, valid_bit_error_count=23
- 关键代码: C:\Users\19145\Desktop\dc\shaolu\tools\Top_Wrapper_lightdata_ila_verify.v
- 生成数据: C:\Users\19145\Desktop\dc\shaolu\lightdata_fpga_mem\real_0p5km_0dbm_60000
- selection_summary: C:\Users\19145\Desktop\dc\shaolu\lightdata_fpga_mem\real_0p5km_0dbm_60000\selection_summary.txt

已经完成的 Adam 训练型硬件工程：
- 工程目录: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project
- 最终推荐版本: v10
- 核心 RTL: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\rtl\Adam_Equalizer_Core_v10.v
- 顶层 RTL: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\rtl\Adam_Equalizer_Top_v10.v
- smoke TB: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\sim\Adam_Equalizer_v10_smoke_tb.v
- OOC Tcl: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\scripts\synth_adam_v10_ooc.tcl
- README: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\README_adam_v10.md

v10 实现内容：
- 71-64-1 神经网络均衡器训练核心
- forward hidden MAC, output MAC
- Leaky ReLU
- error/delta 计算
- w1/w2/b1/b2 梯度累加
- Adam m/v 状态更新
- beta1/beta2 bias correction 查表
- integer sqrt/div 更新步长
- 32-bit Q16 master weight
- 12-bit inference weight
- best model 保存和恢复
- 每 10 epoch 子集验证
- 学习率衰减
- 训练结束后 200000 条完整验证

v10 full XSim 结果：
- 文件: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\adam_equalizer_v10_full_result.txt
- status=PASS
- epoch_count=200
- batch_count=4000
- sample_count=1986000
- valid_checked_count=200000
- valid_symbol_error_count=170
- valid_bit_error_count=170
- BER=170/(200000*2)=4.25e-4
- best_epoch=90
- lr_decay_count=3
- cycle_count_last=10941326035
- weight_mismatch=0
- master_mismatch=0
- adam_state_mismatch=0
- best_mismatch=0
- count_mismatch=0

v10 OOC 综合结果：
- utilization: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\synth_adam_v10_ooc_utilization.rpt
- timing: C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\synth_adam_v10_ooc_timing_summary.rpt
- OOC synthesis 通过，0 errors，0 critical warnings
- 资源: CLB LUTs=255977, CLB Registers=16622, BRAM Tile=320.5, DSP=114, URAM=0
- 注意: OOC timing 没有正式时钟约束，不能说已完成最终时序收敛

报告成果：
- 最新报告: C:\Users\19145\Desktop\dc\shaolu\报告输出\Adam训练型PAM4神经网络均衡器硬件仿真总结报告_含均衡前后误码对比.docx
- 均衡前后图表目录: C:\Users\19145\Desktop\dc\shaolu\报告输出\equalization_ber_comparison
- 均衡前 BER 定义为原始接收数据无均衡直接判决，不是随机初始网络输出
- 均衡前结果: symbol_error=147652, bit_error=198094, BER=0.495235
- 均衡后结果: symbol_error=170, bit_error=170, BER=0.000425
- BER 降低约 1165.3 倍

重要原则：
- 不要用 LED 判断神经网络是否正确，LED 只能表示运行状态
- FPGA 复现 MATLAB 定点结果用 y_pred，不用 y_valid
- y_valid 是真实标签，用于 BER / symbol error 统计
- pred_mismatch_count=0 表示 FPGA 与 MATLAB y_pred 一致
- valid_symbol_error_count / valid_bit_error_count 表示模型相对真实标签的误码
- 不要回到 v9，v9 综合不友好，v10 是当前推荐版本
- 不要夸大 v10 为完整高速光接收链路，它还没有 ADC/SerDes/CDR/AXI/JTAG/bitstream/上板训练验证
- 如果目录迁移，必须修改 Adam_Equalizer_Top_v10.v 中的绝对 $readmemb 路径

请根据以上状态继续工作。开始前先核对当前路径是否仍然是 C:\Users\19145\Desktop\dc\shaolu，并读取 README_adam_v10.md、adam_equalizer_v10_full_result.txt、selection_summary.txt。不要重复重新综合或重新全量仿真，除非当前任务明确要求。
```
