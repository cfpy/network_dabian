# Adam Equalizer v3

## Purpose

v3 keeps the same fixed-point training rule and reference data as v2, but moves the Adam parameter update from a single long combinational path into a multi-cycle update sequence:

1. Load parameter, `m`, `v`, and averaged gradient.
2. Compute `m_new` and `v_new`.
3. Compute `isqrt(v_new)` iteratively.
4. Compute `trunc(m_new / (isqrt(v_new)+1))` iteratively.
5. Write back parameter, `m`, `v`, clear gradient, and update checksum.

This preserves v2 bit-level behavior while removing the worst timing path through `round_div_unsigned_const -> isqrt32 -> trunc_div_signed`.

## Files

- `rtl/Adam_Equalizer_Core_v3.v`
- `rtl/Adam_Equalizer_Top_v3.v`
- `sim/Adam_Equalizer_v3_tb.v`
- `scripts/synth_adam_v3_ooc.tcl`
- `outputs/adam_equalizer_v3_sim_result.txt`
- `outputs/synth_adam_v3_ooc_utilization.rpt`
- `outputs/synth_adam_v3_ooc_timing_summary.rpt`

## Verification Result

XSim result:

- `batch_count = 4`
- `sample_count = 256`
- `mse_accum = 184146`
- `cycle_count_last = 3371927`
- `final_checksum = 0x0037917b`
- `w1/w2/b1/b2/adam_state/trace/count/checksum mismatch = 0`
- `status = PASS`

OOC synthesis result at 50 ns:

- Setup: `0 Failing Endpoints`, WNS `38.225 ns`
- Hold: `0 Failing Endpoints`
- Pulse width: `0 Failing Endpoints`
- Critical warnings: `0`

Resource summary:

- CLB LUTs: `35984`
- CLB Registers: `2026`
- BRAM Tile: `9`
- DSP: `24`
- URAM: `0`

## v2 to v3 Comparison

v2 was bit-correct but failed 50 ns OOC timing:

- v2 setup: `1772 Failing Endpoints`, WNS `-46.811 ns`
- v2 DSP: `110`
- v2 CLB LUTs: `64450`

v3 trades more cycles for much lower DSP use and timing closure:

- v3 setup: `0 Failing Endpoints`, WNS `38.225 ns`
- v3 DSP: `24`
- v3 CLB LUTs: `35984`
- v3 cycle count: `3371927`

