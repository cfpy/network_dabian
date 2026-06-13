# Adam Equalizer v5

v5 extends v4 by adding fixed-point Adam bias correction to the multi-epoch training core. v1/v2/v3/v4 are left unchanged.

## Purpose

The v4 update used Adam-style moving averages but updated parameters directly from `m_new` and `v_new`. v5 adds the standard Adam correction factors:

- `m_hat = m_new / (1 - beta1^t)`
- `v_hat = v_new / (1 - beta2^t)`
- `delta = m_hat / (sqrt(v_hat) + 1)`

The correction factors are implemented as Q16 reciprocal constants for update steps `t=1..16`, matching the current `4 epoch x 4 batch` verification run.

## Configuration

- Network: `71 tap -> 64 hidden -> 1 linear output`
- Activation: Leaky ReLU
- Lanes: `16`
- Batch size: `64`
- Batches per epoch: `4`
- Epochs: `4`
- Training samples per epoch: `256`
- Total processed samples: `1024`
- Bias correction reciprocal format: Q16
- Data directory: `data_v5`

## Files

- MATLAB fixed-point reference: `../../tools/export_adam_equalizer_71_64_1_reference_v5.m`
- Core RTL: `rtl/Adam_Equalizer_Core_v5.v`
- Simulation top: `rtl/Adam_Equalizer_Top_v5.v`
- Testbench: `sim/Adam_Equalizer_v5_tb.v`
- OOC synthesis script: `scripts/synth_adam_v5_ooc.tcl`
- Simulation result: `outputs/adam_equalizer_v5_sim_result.txt`
- Utilization report: `outputs/synth_adam_v5_ooc_utilization.rpt`
- Timing report: `outputs/synth_adam_v5_ooc_timing_summary.rpt`

## MATLAB Reference

The fixed-point reference still uses deterministic initialization:

- `rng(20260518, 'twister')`
- Initial weights: `0.1 * (rand - 0.5)`
- Biases: `0`

Per-epoch reference results:

| Epoch | MSE accumulation | Checksum |
| --- | ---: | --- |
| 1 | 228592 | `0xFFFCD0D3` |
| 2 | 211628 | `0xFFF675CC` |
| 3 | 162527 | `0x00E5E298` |
| 4 | 119674 | `0x00C07A4D` |

## XSim Result

The v5 RTL simulation passes against the MATLAB fixed-point reference.

```text
epoch_count=4
batch_count=16
sample_count=1024
mse_accum=722421
cycle_count_last=13474079
final_checksum=0x00c07a4d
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
| CLB LUTs | 36379 |
| CLB Registers | 2299 |
| BRAM Tile | 9 |
| DSP | 28 |
| URAM | 0 |

Timing summary:

- Setup failing endpoints: `0`
- Hold failing endpoints: `0`
- Pulse width failing endpoints: `0`
- Setup WNS: `+34.603 ns`

## Interpretation

v5 is closer to the Adam update in `lightdata/realdata/code/adam.m` than v4 because it includes bias correction. It remains a compact fixed-point verification core rather than the full MATLAB training program.

The remaining gaps are learning-rate scaling aligned to the floating-point script, larger batch and epoch counts, validation BER evaluation after training, and board-level integration.
