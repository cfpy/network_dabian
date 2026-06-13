# Adam Equalizer v6

v6 is the most complete non-board Adam training version in this project. It keeps the earlier v1-v5 files unchanged and adds a larger-batch fixed-point trainer aligned more closely with `lightdata/realdata/code/ber_pam4_nneq_adam_hard.m`.

## Purpose

v6 closes the main gaps left in v5:

- Uses `miniBatchSize=512`, matching the MATLAB training script.
- Keeps Adam bias correction from v5.
- Adds the MATLAB script learning rate `eta=0.001`.
- Adds a Q16 residual accumulator per parameter, so sub-LSB learning-rate updates are not discarded.
- Generates validation-set predictions and BER statistics in MATLAB fixed-point reference data.

The design is still a simulation/OOC synthesis training core. It is not connected to board I/O or ILA in this version.

## Configuration

- Network: `71 tap -> 64 hidden -> 1 linear output`
- Activation: Leaky ReLU
- Lanes parameter: `16`
- Batch size: `512`
- Batches per epoch: `4`
- Epochs: `4`
- Training samples per epoch: `2048`
- Total processed samples in RTL simulation: `8192`
- Validation samples in MATLAB fixed-point reference: `2048`
- Adam: beta1 `0.9`, beta2 `0.999`, bias correction enabled
- Learning rate: `eta=0.001`, represented as Q16 `66`
- Per-parameter eta residual accumulator: enabled

## Files

- MATLAB fixed-point reference: `../../tools/export_adam_equalizer_71_64_1_reference_v6.m`
- Core RTL: `rtl/Adam_Equalizer_Core_v6.v`
- Simulation top: `rtl/Adam_Equalizer_Top_v6.v`
- Testbench: `sim/Adam_Equalizer_v6_tb.v`
- OOC synthesis script: `scripts/synth_adam_v6_ooc.tcl`
- Simulation result: `outputs/adam_equalizer_v6_sim_result.txt`
- Utilization report: `outputs/synth_adam_v6_ooc_utilization.rpt`
- Timing report: `outputs/synth_adam_v6_ooc_timing_summary.rpt`

## XSim Result

The v6 RTL simulation passes against the MATLAB fixed-point reference.

```text
batch_size=512
num_batches=4
num_epochs=4
train_samples=2048
epoch_count=4
batch_count=16
sample_count=8192
mse_accum=7353696
cycle_count_last=80021791
final_checksum=0x00397b12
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

The `adam_state_mismatch=0` check includes `m`, `v`, and the new eta residual accumulators.

## OOC Synthesis Result

Vivado 2024.1 out-of-context synthesis completed successfully.

Resource summary on XCVU9P:

| Resource | Used |
| --- | ---: |
| CLB LUTs | 38959 |
| CLB Registers | 2296 |
| BRAM Tile | 36 |
| DSP | 28 |
| URAM | 0 |

Timing summary:

- Setup failing endpoints: `0`
- Hold failing endpoints: `0`
- Pulse width failing endpoints: `0`
- Setup WNS: `+34.602 ns`

## Validation Statistics

The MATLAB fixed-point reference also evaluates the trained parameters on a 2048-sample validation subset:

| Metric | Before training | After 4 epochs |
| --- | ---: | ---: |
| Symbol errors | 1526 | 1526 |
| Bit errors | 2060 | 2060 |
| Symbol accuracy | 0.2548828125 | 0.2548828125 |
| BER | 0.5029296875 | 0.5029296875 |

The unchanged validation result is expected for this short verification run: with `eta=0.001`, only 16 total Adam updates are not enough to move the 12-bit quantized inference weights. The residual accumulators now preserve those sub-LSB updates so longer training can accumulate them instead of losing them.

## Interpretation

v6 is the strongest non-board RTL baseline:

- It matches the MATLAB fixed-point reference bit-for-bit.
- It uses the original script's 512-sample mini-batch size and learning-rate scale.
- It remains resource-light relative to XCVU9P, using 28 DSPs.
- It exposes the practical fixed-point issue that short `eta=0.001` training cannot visibly change 12-bit weights in only 16 updates.

The remaining work beyond v6 is not another correctness fix; it is a scale decision. To reproduce the full MATLAB training behavior, the same core needs to run many more updates, or the design needs a higher-precision master-weight store for inference weights.
