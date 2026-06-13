# Adam Equalizer v7

v7 closes the three scale gaps left by v6 while keeping the earlier v1-v6 files unchanged.

## What v7 Adds

- Full training-control parameters for the original script scale:
  - `NUM_EPOCHS=200`
  - `TRAIN_SAMPLES=9930`, derived from 10000 training points and a 71-tap input window
  - `BATCH_SIZE=512`
  - `NUM_BATCHES=20`
  - `LAST_BATCH_SIZE=202`
  - `max_updates=4000`
- Complete validation/test stream support:
  - `VALID_SAMPLES=200000`
  - RTL input stream: `validate_start`, `validate_valid`, `validate_x`, `validate_y`
  - RTL counters: `valid_checked_count`, `valid_symbol_error_count`, `valid_bit_error_count`
- Full-scale fixed data export:
  - `data_v7_full/x_train_packed.mem`: 9930 rows
  - `data_v7_full/x_valid_packed.mem`: 200000 rows
  - `data_v7_full/y_valid.mem`: 200000 rows
  - `data_v7_full/beta1_corr_q16.mem`: 4000 rows
  - `data_v7_full/beta2_corr_q16.mem`: 4000 rows

The complete validation set is intentionally streamed into RTL. Storing 200000 validation vectors of 852 bits each as an on-chip ROM would consume about 170.4 Mbit before implementation overhead, which is not a sensible use of XCVU9P BRAM. Streaming is the correct hardware structure for BER evaluation.

## Files

- MATLAB exporter: `../tools/export_adam_equalizer_71_64_1_reference_v7.m`
- Core RTL: `rtl/Adam_Equalizer_Core_v7.v`
- Top RTL: `rtl/Adam_Equalizer_Top_v7.v`
- Smoke testbench: `sim/Adam_Equalizer_v7_smoke_tb.v`
- OOC synthesis script: `scripts/synth_adam_v7_ooc.tcl`
- Smoke result: `outputs/adam_equalizer_v7_smoke_result.txt`
- Full-parameter utilization: `outputs/synth_adam_v7_ooc_utilization.rpt`
- Full-parameter timing: `outputs/synth_adam_v7_ooc_timing_summary.rpt`

## MATLAB Data Export

Both smoke and full data were generated.

Full mode:

```text
mode=full
train_points=10000
train_windows=9930
train_samples_used=9930
test_points=200000
valid_samples=200000
batch_size=512
num_batches=20
last_batch_size=202
num_epochs=200
max_updates=4000
x_train_packed_rows=9930
x_valid_packed_rows=200000
```

Smoke mode:

```text
mode=smoke
train_samples_used=1024
valid_samples=1024
batch_size=512
num_batches=2
last_batch_size=512
num_epochs=2
max_updates=4
```

## XSim Smoke Result

The smoke simulation verifies the complete control flow with a short run: training, then RTL validation BER counting.

```text
mode=smoke
batch_size=512
last_batch_size=512
num_batches=2
num_epochs=2
train_samples=1024
valid_samples=1024
epoch_count=2
batch_count=4
sample_count=2048
valid_checked_count=1024
valid_symbol_error_count=721
valid_bit_error_count=1010
cycle_count_last=20008855
final_checksum=0x0008f142
count_mismatch=0
status=PASS
```

This confirms the added RTL validation path is functional. The smoke BER is not a final algorithm result; it only uses 2 epochs and 1024 validation samples.

The same testbench can be elaborated for the full 200-epoch configuration:

```bat
D:\Xilinx\Vivado\2024.1\bin\xvlog.bat -d ADAM_V7_FULL_RUN -sv ..\rtl\Adam_Equalizer_Core_v7.v ..\rtl\Adam_Equalizer_Top_v7.v ..\sim\Adam_Equalizer_v7_smoke_tb.v
D:\Xilinx\Vivado\2024.1\bin\xelab.bat Adam_Equalizer_v7_smoke_tb -s Adam_Equalizer_v7_full_tb_behav
D:\Xilinx\Vivado\2024.1\bin\xsim.bat Adam_Equalizer_v7_full_tb_behav -runall
```

The full configuration was compiled and elaborated successfully. Its `xsim -runall` step is intentionally not launched here because it runs 200 epochs over 9930 training windows and then streams 200000 validation samples.

## Full-Parameter OOC Synthesis

Vivado 2024.1 out-of-context synthesis completed with full v7 parameters:

```text
synth_design completed successfully
0 errors
0 critical warnings
```

Resource summary on XCVU9P:

| Resource | Used | Utilization |
| --- | ---: | ---: |
| CLB LUTs | 51913 | 4.39% |
| CLB Registers | 3440 | 0.15% |
| BRAM Tile | 320.5 | 14.84% |
| DSP | 32 | 0.47% |
| URAM | 0 | 0.00% |

Timing summary at a 50 ns OOC clock:

| Check | Failing Endpoints | Worst Slack |
| --- | ---: | ---: |
| Setup | 0 | +15.948 ns |
| Hold | 0 | +0.073 ns |
| Pulse Width | 0 | +24.458 ns |

## Interpretation

v7 is the first version in this directory that structurally covers the complete script-scale workload:

- It has the RTL counters needed to compute validation BER inside the hardware design.
- It uses the full training-window count produced by the 10000-point training section.
- It has full 200-epoch/4000-update control and correction-ROM support.
- It synthesizes on XCVU9P with low DSP use because arithmetic is time-multiplexed.

The full 200-epoch RTL simulation is not included in the completed smoke run because it requires roughly three orders of magnitude more simulated cycles than the smoke test. The design, data, and elaborated full-run snapshot are present; the practical verification strategy is to use the smoke simulation for control-flow correctness and OOC synthesis for full-parameter hardware feasibility.
