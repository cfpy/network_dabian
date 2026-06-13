from pathlib import Path
import csv
import math
from PIL import Image, ImageDraw, ImageFont
from docx import Document
from docx.shared import Inches, Pt, RGBColor
from docx.oxml.ns import qn
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_CELL_VERTICAL_ALIGNMENT

ROOT = Path(r"C:\Users\19145\Desktop\dc\shaolu")
PROJECT = ROOT / "adam_equalizer_71_64_1_project"
DATA = PROJECT / "data_v8_full"
RESULT = PROJECT / "outputs" / "adam_equalizer_v10_full_result.txt"
REPORT_DIR = ROOT / "报告输出"
OUT_DIR = REPORT_DIR / "equalization_ber_comparison"
OUT_DIR.mkdir(parents=True, exist_ok=True)

X_TRAIN = DATA / "x_train_packed.mem"
Y_TRAIN = DATA / "y_train.mem"
X_VALID = DATA / "x_valid_full_packed.mem"
Y_VALID = DATA / "y_valid_full.mem"
TOTAL_TAP = 71
DATA_WIDTH = 12
CENTER_TAP = 35


def twos_comp(bits: str) -> int:
    value = int(bits, 2)
    sign = 1 << (len(bits) - 1)
    if value & sign:
        value -= 1 << len(bits)
    return value


def center_value(line: str) -> int:
    start = CENTER_TAP * DATA_WIDTH
    return twos_comp(line[start:start + DATA_WIDTH])


def read_center_values(path: Path):
    values = []
    with path.open("r", encoding="ascii") as f:
        for line in f:
            line = line.strip()
            if line:
                values.append(center_value(line))
    return values


def read_labels(path: Path):
    values = []
    with path.open("r", encoding="ascii") as f:
        for line in f:
            line = line.strip()
            if line:
                values.append(int(line, 2))
    return values


def bits_for_symbol(symbol: int):
    # Same PAM4-to-NRZ rule as PAM4_Decode_OSC.m: 0->00, 1->01, 2->10, 3->11.
    return ((symbol >> 1) & 1, symbol & 1)


def bit_errors(pred: int, truth: int) -> int:
    pb = bits_for_symbol(pred)
    tb = bits_for_symbol(truth)
    return int(pb[0] != tb[0]) + int(pb[1] != tb[1])


def parse_result(path: Path):
    data = {}
    with path.open("r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or "=" not in line:
                continue
            k, v = line.split("=", 1)
            data[k.strip()] = v.strip()
    return data


def fmt_int(v):
    return f"{int(v):,}"


def fmt_ber(v):
    return f"{v:.6e}"


# 1. No-equalization baseline: train-derived PAM4 centers, center tap direct decision.
x_train = read_center_values(X_TRAIN)
y_train = read_labels(Y_TRAIN)
x_valid = read_center_values(X_VALID)
y_valid = read_labels(Y_VALID)
if len(x_train) != len(y_train):
    raise RuntimeError(f"train length mismatch: {len(x_train)} vs {len(y_train)}")
if len(x_valid) != len(y_valid):
    raise RuntimeError(f"valid length mismatch: {len(x_valid)} vs {len(y_valid)}")

level_centers = []
level_counts = []
for c in range(4):
    vals = [x for x, y in zip(x_train, y_train) if y == c]
    if not vals:
        raise RuntimeError(f"no training samples for PAM4 class {c}")
    level_centers.append(sum(vals) / len(vals))
    level_counts.append(len(vals))

ascending = all(level_centers[i] < level_centers[i + 1] for i in range(3))
descending = all(level_centers[i] > level_centers[i + 1] for i in range(3))
if not (ascending or descending):
    raise RuntimeError(f"PAM4 centers are not monotonic by class: {level_centers}")
thresholds = [(level_centers[i] + level_centers[i + 1]) / 2 for i in range(3)]


def direct_decision(x: int) -> int:
    if ascending:
        if x < thresholds[0]:
            return 0
        if x < thresholds[1]:
            return 1
        if x < thresholds[2]:
            return 2
        return 3
    # Descending class centers: class 0 has the largest value.
    if x >= thresholds[0]:
        return 0
    if x >= thresholds[1]:
        return 1
    if x >= thresholds[2]:
        return 2
    return 3

noeq_symbol_errors = 0
noeq_bit_errors = 0
confusion = [[0 for _ in range(4)] for _ in range(4)]
for x, y in zip(x_valid, y_valid):
    pred = direct_decision(x)
    confusion[y][pred] += 1
    if pred != y:
        noeq_symbol_errors += 1
    noeq_bit_errors += bit_errors(pred, y)

valid_symbols = len(y_valid)
noeq_ber = noeq_bit_errors / (valid_symbols * 2)
noeq_symbol_acc = 1 - noeq_symbol_errors / valid_symbols

# 2. Trained equalizer result from v10 RTL full simulation.
res = parse_result(RESULT)
post_symbols = int(res["valid_checked_count"])
post_symbol_errors = int(res["valid_symbol_error_count"])
post_bit_errors = int(res["valid_bit_error_count"])
post_ber = post_bit_errors / (post_symbols * 2)
post_symbol_acc = 1 - post_symbol_errors / post_symbols
improvement = noeq_ber / post_ber if post_ber > 0 else math.inf

# 3. Persist numeric evidence.
csv_path = OUT_DIR / "equalization_ber_comparison.csv"
with csv_path.open("w", encoding="utf-8-sig", newline="") as f:
    writer = csv.writer(f)
    writer.writerow(["case", "method", "valid_symbols", "symbol_error", "symbol_accuracy", "bit_error", "ber"])
    writer.writerow(["无均衡直接判决", "71-tap输入窗口中心抽头直接PAM4判决", valid_symbols, noeq_symbol_errors, f"{noeq_symbol_acc:.8f}", noeq_bit_errors, f"{noeq_ber:.12g}"])
    writer.writerow(["训练后神经网络均衡", "v10 RTL全量XSim输出", post_symbols, post_symbol_errors, f"{post_symbol_acc:.8f}", post_bit_errors, f"{post_ber:.12g}"])

summary_path = OUT_DIR / "equalization_ber_comparison_summary.txt"
with summary_path.open("w", encoding="utf-8") as f:
    f.write("Equalization BER comparison\n")
    f.write(f"train_windows={len(x_train)}\n")
    f.write(f"valid_symbols={valid_symbols}\n")
    f.write(f"center_tap_index={CENTER_TAP}\n")
    f.write(f"pam4_level_centers={level_centers}\n")
    f.write(f"pam4_level_counts={level_counts}\n")
    f.write(f"pam4_thresholds={thresholds}\n")
    f.write(f"noeq_symbol_error={noeq_symbol_errors}\n")
    f.write(f"noeq_bit_error={noeq_bit_errors}\n")
    f.write(f"noeq_ber={noeq_ber:.12g}\n")
    f.write(f"post_symbol_error={post_symbol_errors}\n")
    f.write(f"post_bit_error={post_bit_errors}\n")
    f.write(f"post_ber={post_ber:.12g}\n")
    f.write(f"ber_reduction_factor={improvement:.6f}\n")
    f.write("confusion_rows_truth_cols_pred=\n")
    for row in confusion:
        f.write(" ".join(str(v) for v in row) + "\n")

# 4. Draw log-scale BER comparison chart.
def font(size, bold=False):
    candidates = [
        r"C:\Windows\Fonts\msyhbd.ttc" if bold else r"C:\Windows\Fonts\msyh.ttc",
        r"C:\Windows\Fonts\simhei.ttf",
        r"C:\Windows\Fonts\simsun.ttc",
    ]
    for c in candidates:
        p = Path(c)
        if p.exists():
            return ImageFont.truetype(str(p), size)
    return ImageFont.load_default()

img_w, img_h = 1500, 900
img = Image.new("RGB", (img_w, img_h), "white")
d = ImageDraw.Draw(img)
font_title = font(44, True)
font_axis = font(24)
font_tick = font(22)
font_label = font(25, True)
font_note = font(22)

left, right, top, bottom = 190, 120, 120, 170
plot_w = img_w - left - right
plot_h = img_h - top - bottom
y_min, y_max = 1e-4, 1.0

def y_to_px(v):
    lv = math.log10(v)
    lmin = math.log10(y_min)
    lmax = math.log10(y_max)
    return top + (lmax - lv) / (lmax - lmin) * plot_h

# Title
text = "均衡前后 BER 对比"
bbox = d.textbbox((0, 0), text, font=font_title)
d.text(((img_w - (bbox[2] - bbox[0])) / 2, 34), text, fill=(20, 38, 56), font=font_title)

# Axes and grid
d.line((left, top, left, top + plot_h), fill=(40, 40, 40), width=3)
d.line((left, top + plot_h, left + plot_w, top + plot_h), fill=(40, 40, 40), width=3)
for tick in [1e0, 1e-1, 1e-2, 1e-3, 1e-4]:
    y = y_to_px(tick)
    d.line((left, y, left + plot_w, y), fill=(220, 226, 232), width=2)
    label = f"1E{int(math.log10(tick))}"
    tb = d.textbbox((0, 0), label, font=font_tick)
    d.text((left - 18 - (tb[2] - tb[0]), y - 13), label, fill=(60, 67, 76), font=font_tick)

# Bars
bars = [
    ("无均衡\n直接判决", noeq_ber, (211, 88, 82)),
    ("训练后NN\n均衡", post_ber, (65, 135, 195)),
]
bar_w = 250
x_centers = [left + plot_w * 0.32, left + plot_w * 0.70]
for (label, value, color), xc in zip(bars, x_centers):
    y = y_to_px(value)
    x0, x1 = xc - bar_w / 2, xc + bar_w / 2
    d.rounded_rectangle((x0, y, x1, top + plot_h), radius=18, fill=color)
    val_text = f"{value:.3e}"
    tb = d.textbbox((0, 0), val_text, font=font_label)
    d.text((xc - (tb[2] - tb[0]) / 2, y - 44), val_text, fill=(20, 38, 56), font=font_label)
    lines = label.split("\n")
    for j, line in enumerate(lines):
        tb = d.textbbox((0, 0), line, font=font_axis)
        d.text((xc - (tb[2] - tb[0]) / 2, top + plot_h + 24 + j * 34), line, fill=(20, 38, 56), font=font_axis)

# Axis label and note
ylabel = "BER（对数坐标）"
d.text((left, top - 42), ylabel, fill=(60, 67, 76), font=font_axis)
note = f"同一 200000 符号验证集；BER 降低约 {improvement:.1f} 倍"
tb = d.textbbox((0, 0), note, font=font_note)
d.text(((img_w - (tb[2] - tb[0])) / 2, img_h - 78), note, fill=(60, 67, 76), font=font_note)

chart_path = OUT_DIR / "equalization_ber_comparison.png"
img.save(chart_path)

# 5. Update Word report.
def set_run_font(run, size=10.5, bold=False):
    run.font.name = "宋体"
    run._element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
    run.font.size = Pt(size)
    run.font.bold = bold
    run.font.color.rgb = RGBColor(0, 0, 0)


def set_paragraph_text(paragraph, text, size=10.5, bold=False, align=None):
    paragraph.clear()
    run = paragraph.add_run(text)
    set_run_font(run, size=size, bold=bold)
    if align is not None:
        paragraph.alignment = align
    return paragraph


def add_para_before(doc, target, text, size=10.5, bold=False, align=None):
    p = doc.add_paragraph()
    set_paragraph_text(p, text, size=size, bold=bold, align=align)
    target._p.addprevious(p._p)
    return p


def set_cell_text(cell, text, bold=False):
    cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
    p = cell.paragraphs[0]
    set_paragraph_text(p, text, size=8.5, bold=bold, align=WD_ALIGN_PARAGRAPH.CENTER)

source_docs = sorted([p for p in REPORT_DIR.glob("Adam*.docx") if "详细说明版" in p.name and "含均衡" not in p.name], key=lambda p: p.stat().st_mtime, reverse=True)
if not source_docs:
    raise RuntimeError("Cannot locate source report docx")
source_doc = source_docs[0]
out_doc = REPORT_DIR / "Adam训练型PAM4神经网络均衡器硬件仿真总结报告_含均衡前后误码对比.docx"

doc = Document(str(source_doc))
conclusion = None
for p in doc.paragraphs:
    if p.text.strip() == "七、结论":
        set_paragraph_text(p, "八、结论", size=14, bold=True)
        conclusion = p
        break
if conclusion is None:
    raise RuntimeError("Cannot find conclusion heading 七、结论")

target = conclusion
add_para_before(doc, target, "七、均衡前后误码率对比", size=14, bold=True)
add_para_before(doc, target, "（一）统计口径", size=12, bold=True)
add_para_before(doc, target, "无均衡直接判决采用完整验证集输入窗口的中心抽头作为判决样本，PAM4 电平中心由训练窗口按真实标签统计得到；训练后神经网络均衡采用 v10 RTL 全量 XSim 的最终输出结果。两组统计均覆盖 200000 个 PAM4 符号，PAM4-to-NRZ 解码规则与 MATLAB 函数 PAM4_Decode_OSC 保持一致。", size=10.5)
add_para_before(doc, target, "1. 对比结果", size=11, bold=True)
add_para_before(doc, target, "表 1  均衡前后误码率对比表", size=10.5, bold=True, align=WD_ALIGN_PARAGRAPH.CENTER)

table = doc.add_table(rows=3, cols=6)
table.alignment = WD_TABLE_ALIGNMENT.CENTER
table.style = "Table Grid"
headers = ["对比项", "处理方式", "验证符号数", "Symbol error", "Bit error", "BER"]
rows = [
    ["无均衡直接判决", "中心抽头直接判决", fmt_int(valid_symbols), fmt_int(noeq_symbol_errors), fmt_int(noeq_bit_errors), fmt_ber(noeq_ber)],
    ["训练后神经网络均衡", "v10 RTL 全量 XSim", fmt_int(post_symbols), fmt_int(post_symbol_errors), fmt_int(post_bit_errors), fmt_ber(post_ber)],
]
for j, h in enumerate(headers):
    set_cell_text(table.cell(0, j), h, bold=True)
for i, row in enumerate(rows, start=1):
    for j, value in enumerate(row):
        set_cell_text(table.cell(i, j), value)
target._p.addprevious(table._tbl)

add_para_before(doc, target, f"由表 1 可见，原始接收数据在无均衡直接判决时的 BER 为 {noeq_ber:.6e}，训练后神经网络均衡器的 BER 为 {post_ber:.6e}。在同一验证集和同一解码规则下，bit error 从 {noeq_bit_errors} 降至 {post_bit_errors}，BER 降低约 {improvement:.1f} 倍。", size=10.5)
add_para_before(doc, target, "① BER 对比图", size=10.5, bold=True)
pic_p = doc.add_paragraph()
pic_p.alignment = WD_ALIGN_PARAGRAPH.CENTER
run = pic_p.add_run()
run.add_picture(str(chart_path), width=Inches(5.8))
target._p.addprevious(pic_p._p)
add_para_before(doc, target, "图 4  均衡前后 BER 对比图", size=10.5, bold=True, align=WD_ALIGN_PARAGRAPH.CENTER)

# Ensure all inserted and existing conclusion replacement text uses black Song where touched.
doc.save(str(out_doc))
print("source_doc=", source_doc)
print("out_doc=", out_doc)
print("csv=", csv_path)
print("summary=", summary_path)
print("chart=", chart_path)
print("noeq_symbol_error=", noeq_symbol_errors)
print("noeq_bit_error=", noeq_bit_errors)
print("noeq_ber=", f"{noeq_ber:.12g}")
print("post_symbol_error=", post_symbol_errors)
print("post_bit_error=", post_bit_errors)
print("post_ber=", f"{post_ber:.12g}")
print("improvement=", f"{improvement:.6f}")
