# Adam v2 多 Batch 近似训练核心

## 工程定位

v2 在 v1 基础上增加跨 batch 的 Adam 状态递推。v1 文件和结果保持不变，v2 使用独立数据目录、RTL、testbench 和综合脚本。

当前 v2 实现：

- 网络结构：`71 tap -> 64 hidden -> 1 linear output`
- 激活函数：Leaky ReLU，负半轴除以 `100`
- 训练规模：`4 batches x 64 samples = 256 samples`
- 状态递推：`m/v` 跨 batch 保存
- 更新口径：多 batch 近似 Adam，不做 bias correction

## 定点 Adam v2 公式

每个 batch 先累积梯度并求平均：

```text
grad_avg = round(grad_sum / 64)
```

batch 结束后逐参数更新：

```text
m_new = round((9*m_old + grad_avg) / 10)
v_new = round((999*v_old + grad_avg^2) / 1000)
denom = isqrt(v_new) + 1
delta = trunc(m_new / denom)
param_new = saturate(param_old - delta)
```

这比 v1 的“第一步 Adam 特例”更接近 Adam，因为 `m/v` 已经跨 batch 递推；但仍不是完整标准 Adam，因为未实现 bias correction，也没有使用浮点式 `eta/eps`。

## 关键文件

- MATLAB 参考导出：`C:\Users\19145\Desktop\dc\shaolu\tools\export_adam_equalizer_71_64_1_reference_v2.m`
- v2 数据目录：`C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\data_v2`
- v2 RTL 核心：`rtl\Adam_Equalizer_Core_v2.v`
- v2 RTL 顶层：`rtl\Adam_Equalizer_Top_v2.v`
- v2 testbench：`sim\Adam_Equalizer_v2_tb.v`
- v2 OOC 脚本：`scripts\synth_adam_v2_ooc.tcl`

## 复现实验命令

```bat
cmd /c "D:\MATLAB\R2025b\bin\matlab.exe" -batch "cd('C:\Users\19145\Desktop\dc\shaolu\tools'); export_adam_equalizer_71_64_1_reference_v2"
```

在 `xsim_cli_v2` 目录下执行：

```bat
cmd /c ""D:\Xilinx\Vivado\2024.1\bin\xvlog.bat" -sv ..\rtl\Adam_Equalizer_Core_v2.v ..\rtl\Adam_Equalizer_Top_v2.v ..\sim\Adam_Equalizer_v2_tb.v && "D:\Xilinx\Vivado\2024.1\bin\xelab.bat" Adam_Equalizer_v2_tb -debug typical -s Adam_Equalizer_v2_tb_behav && "D:\Xilinx\Vivado\2024.1\bin\xsim.bat" Adam_Equalizer_v2_tb_behav -runall"
```

```bat
cmd /c "D:\Xilinx\Vivado\2024.1\bin\vivado.bat" -mode batch -source "C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project\scripts\synth_adam_v2_ooc.tcl"
```

## XSim 结果

```text
lanes=16
batch_size=64
num_batches=4
train_samples=256
batch_count=4
sample_count=256
mse_accum=184146
cycle_count_last=2399687
final_checksum=0x0037917b
w1_mismatch=0
w2_mismatch=0
b1_mismatch=0
b2_mismatch=0
adam_state_mismatch=0
trace_mismatch=0
count_mismatch=0
checksum_mismatch=0
total_mismatch=0
status=PASS
```

## OOC 综合结果

v2 OOC 综合完成，`0 errors`、`0 critical warnings`。

```text
CLB LUTs       64450 / 1182240 = 5.45%
LUT as Logic   47181 / 1182240 = 3.99%
CLB Registers   1505 / 2364480 = 0.06%
DSPs             110 /    6840 = 1.61%
BRAM Tile          9 /    2160 = 0.42%
URAM               0 /     960 = 0.00%
```

与 v1 对比：

| 项目 | v1 一步 Adam | v2 四批近似 Adam |
|---|---:|---:|
| 训练样本 | 64 | 256 |
| batch 数 | 1 | 4 |
| 周期数 | 37666 | 2399687 |
| CLB LUTs | 337030 | 64450 |
| CLB Registers | 663680 | 1505 |
| DSPs | 145 | 110 |
| BRAM Tile | 0 | 9 |

## 时序状态

当前 v2 在 `50 ns` OOC 约束下没有收敛：

```text
Setup : 1772 Failing Endpoints
Worst Slack -46.811 ns
Hold  : 0 Failing Endpoints
PW    : 0 Failing Endpoints
```

原因是 `isqrt(v_new)` 和 `m_new / denom` 目前是组合路径。v2 已完成算法状态递推和资源迁移验证；若要继续面向上板或提高频率，下一步应把 Adam 更新阶段的 `isqrt/div` 改成多周期流水线。
