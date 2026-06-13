# Adam 训练型 PAM4 神经网络均衡器硬件验证工程

## 工程定位

本工程是独立的 Adam 训练核心验证工程，不修改现有前向 ILA 工程、SGD 反向传播工程和 lightdata 已验证工程。

当前版本实现：

- 网络结构：`71 tap -> 64 hidden -> 1 linear output`
- 隐藏层激活：Leaky ReLU，负半轴定点除以 `100`
- 输出层：线性输出
- 标签：`prbs=-3/-1/1/3` 映射为 `0/1/2/3`
- 数据：`lightdata/realdata/data/matlab_pam4_data_0.5km_128G_0dbm.mat`
- 训练规模：`64` 条样本，一个 mini-batch，一次 Adam 更新
- 复用结构：`LANES=16`

## Adam 定点口径

MATLAB 浮点脚本来源参考：

- `lightdata/realdata/code/ber_pam4_nneq_adam_hard.m`
- `lightdata/realdata/code/adam.m`

硬件验证不直接复用浮点训练结果，而是用 `tools/export_adam_equalizer_71_64_1_reference.m` 生成定点参考：

- 固定 `rng(20260518, 'twister')`
- 初始权重：`0.1*(rand-0.5)`
- 初始 bias：`0`
- MATLAB 定点参考和 RTL 使用完全相同的初始权重、训练样本、标签、舍入和饱和规则

由于当前只验证第一次 mini-batch Adam 更新，`m0=0`、`v0=0` 且带 bias correction 时：

- `m_hat = avg_grad`
- `sqrt(v_hat) = abs(avg_grad)`
- 非零梯度的更新方向等价于 `sign(avg_grad)`

因此本版把 Adam 更新实现为一 LSB 的符号步进，并把 `m_hat` 与 `abs(avg_grad)` 分别作为 `m/v` 状态输出进行逐项比较。后续如果要实现多 batch 或多 epoch，需要继续加入 `beta1/beta2` 历史状态、平方矩估计和除法/倒数近似流水线。

## 关键文件

- MATLAB 参考导出：`C:\Users\19145\Desktop\dc\shaolu\tools\export_adam_equalizer_71_64_1_reference.m`
- RTL 核心：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\rtl\Adam_Equalizer_Core.v`
- RTL 顶层：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\rtl\Adam_Equalizer_Top.v`
- testbench：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\sim\Adam_Equalizer_tb.v`
- OOC 综合脚本：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\scripts\synth_adam_ooc.tcl`
- 仿真结果：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\adam_equalizer_sim_result.txt`
- 资源报告：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\synth_adam_ooc_utilization.rpt`
- 时序报告：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\outputs\synth_adam_ooc_timing_summary.rpt`

## 复现实验命令

```bat
cmd /c "D:\MATLAB\R2025b\bin\matlab.exe" -batch "cd('C:\Users\19145\Desktop\dc\shaolu\tools'); export_adam_equalizer_71_64_1_reference"
```

```bat
cmd /c ""D:\Xilinx\Vivado\2024.1\bin\xvlog.bat" -sv ..\rtl\Adam_Equalizer_Core.v ..\rtl\Adam_Equalizer_Top.v ..\sim\Adam_Equalizer_tb.v && "D:\Xilinx\Vivado\2024.1\bin\xelab.bat" Adam_Equalizer_tb -debug typical -s Adam_Equalizer_tb_behav && "D:\Xilinx\Vivado\2024.1\bin\xsim.bat" Adam_Equalizer_tb_behav -runall"
```

上述仿真命令需要在：

```text
C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\xsim_cli
```

目录下执行。

```bat
cmd /c "D:\Xilinx\Vivado\2024.1\bin\vivado.bat" -mode batch -source "C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\scripts\synth_adam_ooc.tcl"
```

## 已完成验证结果

XSim 逐位对比结果：

```text
lanes=16
batch_size=64
update_count=1
mse_accum=52397
cycle_count_last=37666
final_checksum=0x000005c1
w1_mismatch=0
w2_mismatch=0
b1_mismatch=0
b2_mismatch=0
adam_state_mismatch=0
trace_mismatch=0
total_mismatch=0
status=PASS
```

OOC 综合结果：

```text
CLB LUTs      337030 / 1182240 = 28.51%
CLB Registers 663680 / 2364480 = 28.07%
DSPs             145 /    6840 =  2.12%
BRAM Tile          0 /    2160 =  0.00%
URAM               0 /     960 =  0.00%
```

OOC timing summary:

```text
All user specified timing constraints are met.
Setup : 0 Failing Endpoints, Worst Slack 31.593 ns
Hold  : 0 Failing Endpoints, Worst Slack  0.065 ns
PW    : 0 Failing Endpoints, Worst Slack 24.725 ns
```

## 与 SGD reuse16 版本对比

| 项目 | SGD reuse16 | Adam batch64 reuse16 |
|---|---:|---:|
| 样本/更新 | online，64 次更新 | batch，1 次更新 |
| 周期 | 约 `64*583=37312` | `37666` |
| CLB LUTs | `49664` | `337030` |
| CLB Registers | `63793` | `663680` |
| DSPs | `749` | `145` |

Adam 当前版 DSP 少，是因为它把一次 batch 内的梯度计算高度复用，并且第一步 Adam 更新被化简为符号步进；代价是需要保存 batch 梯度和 Adam 状态，寄存器明显增加。若后续实现多次 Adam 更新，建议把 `grad/m/v` 从寄存器阵列迁到 BRAM/URAM，并增加平方、开方/倒数近似的流水线。
