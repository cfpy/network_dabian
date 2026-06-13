# Adam v10 LANES=16 Synthesizable Reuse Version

## Purpose

v10 replaces the v9 speed-first datapath with a more synthesis-friendly LANES=16 structure.

The forward hidden-layer MAC, output-layer MAC, and `w2/b1` backprop accumulation are processed in 16-lane groups. The large `w1` gradient accumulation remains sequential so Vivado can keep the main gradient memory in a form that completes OOC synthesis.

## Main RTL Files

- `rtl/Adam_Equalizer_Core_v10.v`
- `rtl/Adam_Equalizer_Top_v10.v`
- `sim/Adam_Equalizer_v10_smoke_tb.v`
- `scripts/synth_adam_v10_ooc.tcl`

## Smoke XSim Result

The smoke test uses the same v8 reference data and golden expected files.

- `status=PASS`
- `weight_mismatch=0`
- `master_mismatch=0`
- `adam_state_mismatch=0`
- `best_mismatch=0`
- `count_mismatch=0`
- `cycle_count_last=18687494`

Compared with v8 smoke:

- v8 cycles: `53966342`
- v10 cycles: `18687494`
- speedup: about `2.89x`

## OOC Synthesis Result

Vivado 2024.1 OOC synthesis completed successfully for `Adam_Equalizer_Top_v10`.

- errors: `0`
- critical warnings: `0`
- `synth_design completed successfully`

Resource summary:

- CLB LUTs: `255977`
- LUT as Memory: `20724`
- CLB Registers: `16622`
- Block RAM Tile: `320.5`
- DSP: `114`
- URAM: `0`

Generated reports:

- `outputs/synth_adam_v10_ooc_utilization.rpt`
- `outputs/synth_adam_v10_ooc_timing_summary.rpt`

The timing report is currently unconstrained because the OOC script does not provide a clock constraint. It is valid as a synthesis/resource check, not as a final timing-closure result.

## Notes

v9 files were removed after v10 passed smoke XSim and OOC synthesis. v10 is slower than v9 because it keeps `w1` gradient accumulation sequential, but it is the first LANES=16 version in this line that produces a clean OOC synthesis report.
