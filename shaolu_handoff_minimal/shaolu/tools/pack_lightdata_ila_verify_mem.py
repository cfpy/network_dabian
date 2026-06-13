from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MEM_DIR = ROOT / "lightdata_fpga_mem" / "real_0p5km_0dbm_60000"

TOTAL_TAP = 71
MAIN_TAP = 1
NUM_SAMPLES = 60000


def pack_file(src: Path, dst: Path, group_size: int) -> int:
    if not src.exists():
        raise SystemExit(f"missing source file: {src}")

    lines = [line.strip() for line in src.read_text(encoding="ascii").splitlines() if line.strip()]
    if len(lines) % group_size != 0:
        raise SystemExit(f"{src} has {len(lines)} lines, not divisible by {group_size}")

    count = len(lines) // group_size
    with dst.open("w", encoding="ascii", newline="\n") as fh:
        for sample in range(count):
            group = lines[sample * group_size : (sample + 1) * group_size]
            fh.write("".join(reversed(group)))
            fh.write("\n")
    return count


def main() -> None:
    x_count = pack_file(MEM_DIR / "x_valid.mem", MEM_DIR / "x_valid_packed.mem", TOTAL_TAP)
    y_count = pack_file(MEM_DIR / "y_valid.mem", MEM_DIR / "y_valid_packed.mem", MAIN_TAP)
    pred_count = pack_file(MEM_DIR / "y_pred.mem", MEM_DIR / "y_pred_packed.mem", MAIN_TAP)

    if x_count != NUM_SAMPLES:
        raise SystemExit(f"unexpected x sample count: actual={x_count} expected={NUM_SAMPLES}")
    if y_count != NUM_SAMPLES:
        raise SystemExit(f"unexpected y sample count: actual={y_count} expected={NUM_SAMPLES}")
    if pred_count != NUM_SAMPLES:
        raise SystemExit(f"unexpected y_pred sample count: actual={pred_count} expected={NUM_SAMPLES}")

    print(f"packed_samples={x_count}")
    print(f"x_valid_packed={MEM_DIR / 'x_valid_packed.mem'}")
    print(f"y_valid_packed={MEM_DIR / 'y_valid_packed.mem'}")
    print(f"y_pred_packed={MEM_DIR / 'y_pred_packed.mem'}")


if __name__ == "__main__":
    main()
