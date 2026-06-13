from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MEM_DIR = ROOT / "fixed" / "shinFPGA" / "mem"

TOTAL_TAP = 96
MAIN_TAP = 32


def pack_file(src: Path, dst: Path, group_size: int) -> int:
    lines = [line.strip() for line in src.read_text(encoding="ascii").splitlines() if line.strip()]
    if len(lines) % group_size != 0:
        raise SystemExit(f"{src} has {len(lines)} lines, not divisible by {group_size}")

    count = len(lines) // group_size
    with dst.open("w", encoding="ascii", newline="\n") as fh:
        for sample in range(count):
            group = lines[sample * group_size : (sample + 1) * group_size]
            # Verilog part-selects use [idx*width +: width], so tap/class 0 is
            # stored in the least-significant slice. Put the highest index first
            # in the text line so $readmemb loads the vector with that layout.
            fh.write("".join(reversed(group)))
            fh.write("\n")
    return count


def main() -> None:
    x_count = pack_file(MEM_DIR / "x_valid.mem", MEM_DIR / "x_valid_packed.mem", TOTAL_TAP)
    y_count = pack_file(MEM_DIR / "y_valid.mem", MEM_DIR / "y_valid_packed.mem", MAIN_TAP)
    pred_path = MEM_DIR / "y_pred.mem"
    pred_count = None
    if pred_path.exists():
        pred_count = pack_file(pred_path, MEM_DIR / "y_pred_packed.mem", MAIN_TAP)
    if x_count != y_count:
        raise SystemExit(f"x/y sample count mismatch: x={x_count}, y={y_count}")
    if pred_count is not None and pred_count != x_count:
        raise SystemExit(f"x/y_pred sample count mismatch: x={x_count}, y_pred={pred_count}")
    print(f"packed_samples={x_count}")
    print(f"x_valid_packed={MEM_DIR / 'x_valid_packed.mem'}")
    print(f"y_valid_packed={MEM_DIR / 'y_valid_packed.mem'}")
    if pred_count is not None:
        print(f"y_pred_packed={MEM_DIR / 'y_pred_packed.mem'}")


if __name__ == "__main__":
    main()
