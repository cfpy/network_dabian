# Adam Equalizer v4

This directory keeps the v1/v2/v3 Adam equalizer experiments intact and adds a v4 multi-epoch training check.

## Purpose

v4 extends the v3 multi-batch approximate Adam datapath from a single epoch to repeated epochs. The same 256 training samples are replayed for four epochs while weights, bias, first-moment state, and second-moment state are preserved across epoch boundaries.

This version is still a fixed-point hardware reference implementation, not a full replacement for the MATLAB floating-point training script. It does not implement Adam bias correction and does not run the full BER sweep.

## Configuration

- Network: `71 tap -> 64 hidden -> 1 linear output`
- Activation: Leaky ReLU
- Lanes: `16`
- Batch size: `64`
- Batches per epoch: `4`
- Epochs: `4`
- Training samples per epoch: `256`
- Total processed samples: `1024`
- Data directory: `data_v4`

## Files

- MATLAB fixed-point reference: `../../tools/export_adam_equalizer_71_64_1_reference_v4.m`
- Core RTL: `rtl/Adam_Equalizer_Core_v4.v`
- Simulation top: `rtl/Adam_Equalizer_Top_v4.v`
- Testbench: `sim/Adam_Equalizer_v4_tb.v`
- OOC synthesis script: `scripts/synth_adam_v4_ooc.tcl`
- Simulation result: `outputs/adam_equalizer_v4_sim_result.txt`
- Utilization report: `outputs/synth_adam_v4_ooc_utilization.rpt`
- Timing report: `outputs/synth_adam_v4_ooc_timing_summary.rpt`

## MATLAB Reference

The v4 reference uses the same fixed seed and initialization rule as the earlier Adam experiments:

- `rng(20260518, 'twister')`
- Initial weights: `0.1 * (rand - 0.5)`
- Biases: `0`

Per-epoch reference results:

| Epoch | MSE accumulation | Checksum |
| --- | ---: | --- |
| 1 | 184146 | `0x0037917B` |
| 2 | 74959 | `0x0012E0DB` |
| 3 | 41696 | `0xFF6BAE93` |
| 4 | 28706 | `0xFF168154` |

## XSim Result

The v4 RTL simulation passes against the MATLAB fixed-point reference.

```text
epoch_count=4
batch_count=16
sample_count=1024
mse_accum=329507
cycle_count_last=13474079
final_checksum=0xff168154
w1_mismatch=0
w2_mismatch=0
b1_mismatch=0
b2_mismatch=0
adam_state_mismatch=0
trace_mismatch=0
epoch_mismatch=0
count_mismatch=0
checksum_mismatch=0
total_mismatch=0
status=PASS
```

## OOC Synthesis Result

Vivado 2024.1 out-of-context synthesis completed successfully.

Resource summary on XCVU9P:

| Resource | Used |
| --- | ---: |
| CLB LUTs | 36115 |
| CLB Registers | 2193 |
| BRAM Tile | 9 |
| DSP | 24 |
| URAM | 0 |

Timing summary:

- Setup failing endpoints: `0`
- Hold failing endpoints: `0`
- Pulse width failing endpoints: `0`
- Setup WNS: `+38.225 ns`

## Interpretation

v4 proves that the fixed-point RTL can carry Adam-like optimizer state across multiple batches and epochs while remaining bit-for-bit aligned with the matching MATLAB fixed-point model. It is the current best hardware training baseline in this project.

The remaining gap to the original MATLAB training flow is algorithmic completeness: full Adam bias correction, larger batch and epoch counts, full validation BER calculation, and eventual board-level integration are not included in v4.
