from __future__ import annotations

from pathlib import Path
import re
from typing import Dict, Iterable, List, Tuple

from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_CELL_VERTICAL_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor
from PIL import Image, ImageDraw, ImageFont


ROOT = Path(r"C:\Users\19145\Desktop\dc\shaolu")
PROJ = ROOT / "adam_equalizer_71_64_1_project"
OUT_DIR = PROJ / "outputs"
REPORT_DIR = ROOT / "报告输出"
IMG_DIR = REPORT_DIR / "adam_v10_report_images"
REAL_IMG_DIR = REPORT_DIR / "real_log_screenshots"
REPORT_PATH = REPORT_DIR / "Adam训练型PAM4神经网络均衡器硬件仿真总结报告_真实日志截图版.docx"

V8_RESULT = OUT_DIR / "adam_equalizer_v8_full_result.txt"
V10_RESULT = OUT_DIR / "adam_equalizer_v10_full_result.txt"
V8_LOG = OUT_DIR / "adam_equalizer_v8_full_etafix_run_console.log"
V10_LOG = PROJ / "xsim_cli_v10_full" / "xsim_full_stdout.log"
UTIL_RPT = OUT_DIR / "synth_adam_v10_ooc_utilization.rpt"


def parse_kv(path: Path) -> Dict[str, str]:
    data: Dict[str, str] = {}
    for line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            data[k.strip()] = v.strip()
    return data


def get_matching_lines(path: Path, patterns: Iterable[str]) -> List[str]:
    lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
    out: List[str] = []
    for line in lines:
        if any(p in line for p in patterns):
            out.append(line)
    return out


def parse_elapsed_seconds(s: str) -> int:
    h, m, sec = s.split(":")
    return int(h) * 3600 + int(m) * 60 + int(sec)


def try_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        r"C:\Windows\Fonts\consolab.ttf" if bold else r"C:\Windows\Fonts\consola.ttf",
        r"C:\Windows\Fonts\msyhbd.ttc" if bold else r"C:\Windows\Fonts\msyh.ttc",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
    ]
    for c in candidates:
        try:
            return ImageFont.truetype(c, size)
        except OSError:
            pass
    return ImageFont.load_default()


def wrap_line(draw: ImageDraw.ImageDraw, line: str, font, max_width: int) -> List[str]:
    if not line:
        return [""]
    pieces: List[str] = []
    current = ""
    for ch in line:
        trial = current + ch
        if draw.textbbox((0, 0), trial, font=font)[2] <= max_width:
            current = trial
        else:
            if current:
                pieces.append(current)
            current = ch
    if current:
        pieces.append(current)
    return pieces


def make_text_image(title: str, lines: List[str], path: Path, width: int = 1800) -> None:
    font_title = try_font(34, bold=True)
    font = try_font(24)
    line_h = 34
    margin_x = 36
    margin_y = 30
    title_h = 54

    tmp = Image.new("RGB", (width, 200), "#0f172a")
    draw = ImageDraw.Draw(tmp)
    wrapped: List[str] = []
    for line in lines:
        wrapped.extend(wrap_line(draw, line, font, width - 2 * margin_x))

    height = margin_y * 2 + title_h + max(1, len(wrapped)) * line_h + 18
    img = Image.new("RGB", (width, height), "#0f172a")
    draw = ImageDraw.Draw(img)
    draw.rectangle([0, 0, width, height], fill="#0f172a")
    draw.text((margin_x, margin_y), title, font=font_title, fill="#e2e8f0")
    draw.line((margin_x, margin_y + title_h - 8, width - margin_x, margin_y + title_h - 8), fill="#334155", width=2)
    y = margin_y + title_h + 4
    for line in wrapped:
        color = "#86efac" if ("PASS" in line or "TEST_PASSED" in line) else "#cbd5e1"
        if "ERROR" in line or "FAIL" in line:
            color = "#fca5a5"
        draw.text((margin_x, y), line, font=font, fill=color)
        y += line_h
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)


def set_cell_shading(cell, fill: str) -> None:
    tc_pr = cell._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:fill"), fill)
    tc_pr.append(shd)


def set_cell_text(cell, text: str, bold: bool = False) -> None:
    cell.text = ""
    p = cell.paragraphs[0]
    run = p.add_run(text)
    run.bold = bold
    run.font.name = "Microsoft YaHei"
    run._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
    run.font.size = Pt(10)
    cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER


def add_table(doc: Document, headers: List[str], rows: List[List[str]]) -> None:
    table = doc.add_table(rows=1, cols=len(headers))
    table.style = "Table Grid"
    hdr = table.rows[0].cells
    for i, h in enumerate(headers):
        set_cell_text(hdr[i], h, bold=True)
        set_cell_shading(hdr[i], "D9EAF7")
    for row in rows:
        cells = table.add_row().cells
        for i, v in enumerate(row):
            set_cell_text(cells[i], v)
    doc.add_paragraph()


def add_caption(doc: Document, text: str) -> None:
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run(text)
    r.font.name = "SimSun"
    r._element.rPr.rFonts.set(qn("w:eastAsia"), "SimSun")
    r.font.size = Pt(10)
    r.italic = True


def add_body_paragraph(doc: Document, text: str) -> None:
    p = doc.add_paragraph()
    p.paragraph_format.first_line_indent = Cm(0.74)
    p.paragraph_format.line_spacing = 1.25
    r = p.add_run(text)
    r.font.name = "Microsoft YaHei"
    r._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
    r.font.size = Pt(10.5)


def add_heading(doc: Document, text: str, level: int) -> None:
    p = doc.add_heading(level=level)
    p.alignment = WD_ALIGN_PARAGRAPH.LEFT
    if p.runs:
        run = p.runs[0]
        run.text = text
    else:
        run = p.add_run(text)
    run.font.name = "Microsoft YaHei"
    run._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
    run.font.color.rgb = RGBColor(0, 0, 0)


def extract_utilization_lines(path: Path) -> List[str]:
    lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
    keys = ["CLB LUTs*", "CLB Registers", "Block RAM Tile", "| DSPs", "| URAM"]
    selected = [line.strip() for line in lines if any(k in line for k in keys)]
    return selected


def main() -> None:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    IMG_DIR.mkdir(parents=True, exist_ok=True)

    v8 = parse_kv(V8_RESULT)
    v10 = parse_kv(V10_RESULT)
    v8_cycles = int(v8["cycle_count_last"])
    v10_cycles = int(v10["cycle_count_last"])
    speedup_cycles = v8_cycles / v10_cycles
    v8_elapsed = "10:27:23"
    v10_elapsed = "03:13:16"
    speedup_elapsed = parse_elapsed_seconds(v8_elapsed) / parse_elapsed_seconds(v10_elapsed)
    ber = int(v10["valid_bit_error_count"]) / (int(v10["valid_full_samples"]) * 2)
    symbol_acc = 1 - int(v10["valid_symbol_error_count"]) / int(v10["valid_full_samples"])

    img_v10 = REAL_IMG_DIR / "real_v10_xsim_full_log.png"
    img_v8 = REAL_IMG_DIR / "real_v8_xsim_full_log.png"
    img_util = REAL_IMG_DIR / "real_v10_ooc_utilization_rpt.png"
    for required_image in (img_v10, img_v8, img_util):
        if not required_image.exists():
            raise FileNotFoundError(f"Missing real screenshot: {required_image}")

    doc = Document()
    section = doc.sections[0]
    section.page_width = Cm(21.0)
    section.page_height = Cm(29.7)
    section.top_margin = Cm(2.2)
    section.bottom_margin = Cm(2.0)
    section.left_margin = Cm(2.4)
    section.right_margin = Cm(2.4)

    styles = doc.styles
    styles["Normal"].font.name = "Microsoft YaHei"
    styles["Normal"]._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
    styles["Normal"].font.size = Pt(10.5)

    title = doc.add_paragraph()
    title.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = title.add_run("Adam 训练型 PAM4 神经网络均衡器硬件仿真总结报告")
    r.bold = True
    r.font.name = "Microsoft YaHei"
    r._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
    r.font.size = Pt(18)

    sub = doc.add_paragraph()
    sub.alignment = WD_ALIGN_PARAGRAPH.CENTER
    sr = sub.add_run("基于 71-64-1 网络结构的 v10 复用流水实现")
    sr.font.name = "Microsoft YaHei"
    sr._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
    sr.font.size = Pt(11)
    sr.font.color.rgb = RGBColor(80, 80, 80)

    add_heading(doc, "1. 工程目标与验证范围", 1)
    add_body_paragraph(
        doc,
        "本次工作面向 PAM4 光互连场景下的神经网络均衡器训练硬件实现，重点验证 Adam 训练逻辑在 Verilog RTL 中的可实现性和仿真正确性。"
        "工程采用 71 tap 输入、64 个隐藏层神经元和 1 个线性输出的网络结构，训练样本来自 0.5 km、0 dBm 实测数据。"
    )
    add_body_paragraph(
        doc,
        "报告中的结果来自 v10 全量 XSim 仿真和 Vivado out-of-context 综合。仿真覆盖 200 个 epoch、9930 条训练窗口以及 200000 条完整验证样本；"
        "综合结果用于评估 RTL 资源规模。"
    )

    add_heading(doc, "2. v10 硬件结构概要", 1)
    add_body_paragraph(
        doc,
        "v10 版本保留 v8 的完整训练控制能力，包括高精度 master weight、best model 保存、周期性验证、学习率衰减和最终完整验证。"
        "在计算结构上，v10 采用 LANES=16 的复用流水实现，降低冗余状态推进和验证阶段的周期开销。"
    )
    add_table(
        doc,
        ["项目", "配置"],
        [
            ["网络结构", "71 tap 输入 / 64 hidden / 1 linear output"],
            ["激活函数", "Leaky ReLU"],
            ["训练算法", "Adam，含 m/v 状态递推"],
            ["批大小", "512，最后一批 202"],
            ["训练轮数", "200 epoch"],
            ["训练窗口", "9930 条"],
            ["验证窗口", "200000 条"],
            ["并行度", "LANES=16"],
        ],
    )

    add_heading(doc, "3. 全量仿真结果", 1)
    add_body_paragraph(
        doc,
        "全量 XSim 仿真完成后，testbench 输出 TEST_PASSED，说明计数检查、状态检查和最终结果文件写出均通过。"
        "最终完整验证共检查 200000 个 PAM4 符号，符号错误数为 170，bit 错误数为 170。图 1 为直接使用 Notepad 打开的原始 XSim 日志截图。"
    )
    add_table(
        doc,
        ["指标", "结果"],
        [
            ["仿真状态", v10["status"]],
            ["epoch_count", v10["epoch_count"]],
            ["batch_count", v10["batch_count"]],
            ["sample_count", v10["sample_count"]],
            ["valid_checked_count", v10["valid_checked_count"]],
            ["valid_symbol_error_count", v10["valid_symbol_error_count"]],
            ["valid_bit_error_count", v10["valid_bit_error_count"]],
            ["BER", f"{ber:.6e}"],
            ["Symbol accuracy", f"{symbol_acc:.6%}"],
            ["best_epoch", v10["best_epoch"]],
            ["lr_decay_count", v10["lr_decay_count"]],
            ["cycle_count_last", v10["cycle_count_last"]],
        ],
    )
    doc.add_picture(str(img_v10), width=Cm(16.0))
    add_caption(doc, "图 1  Notepad 打开的 v10 全量 XSim 原始日志截图")

    add_heading(doc, "4. v8 与 v10 优化效果对比", 1)
    add_body_paragraph(
        doc,
        "v8 与 v10 使用相同的数据规模、训练轮数和验证规模，最终 BER 均为 4.25e-4。"
        "在不降低最终验证精度的前提下，v10 的硬件周期数由 21092106067 降至 10941326035，周期加速比为 1.93 倍。"
    )
    add_table(
        doc,
        ["对比项", "v8", "v10", "说明"],
        [
            ["cycle_count_last", str(v8_cycles), str(v10_cycles), f"v10 周期加速 {speedup_cycles:.2f}x"],
            ["XSim elapsed", v8_elapsed, v10_elapsed, f"墙钟时间加速 {speedup_elapsed:.2f}x"],
            ["valid_bit_error_count", v8["valid_bit_error_count"], v10["valid_bit_error_count"], "最终完整验证一致"],
            ["BER", f"{int(v8['valid_bit_error_count']) / (int(v8['valid_full_samples']) * 2):.6e}", f"{ber:.6e}", "未牺牲误码性能"],
            ["status", v8["status"], v10["status"], "两版均通过"],
        ],
    )
    doc.add_picture(str(img_v8), width=Cm(16.0))
    add_caption(doc, "图 2  Notepad 打开的 v8 全量 XSim 原始日志截图")

    add_heading(doc, "5. 综合资源评估", 1)
    add_body_paragraph(
        doc,
        "v10 已完成 out-of-context 综合。资源统计显示，该复用流水训练核心主要消耗 LUT 和 BRAM，DSP 使用量为 114 个，约占 XCVU9P 6840 个 DSP 的 1.67%。"
    )
    add_table(
        doc,
        ["资源", "使用量", "器件总量", "占比"],
        [
            ["CLB LUTs", "255977", "1182240", "21.65%"],
            ["CLB Registers", "16622", "2364480", "0.70%"],
            ["Block RAM Tile", "320.5", "2160", "14.84%"],
            ["DSPs", "114", "6840", "1.67%"],
            ["URAM", "0", "960", "0.00%"],
        ],
    )
    doc.add_picture(str(img_util), width=Cm(16.0))
    add_caption(doc, "图 3  Notepad 打开的 v10 OOC 综合资源报告截图")

    add_heading(doc, "6. 结论", 1)
    add_body_paragraph(
        doc,
        "Adam 训练型 PAM4 神经网络均衡器 v10 已通过完整 XSim 仿真。结果表明，RTL 能完成 200 epoch 训练、best model 保存、学习率衰减和 200000 条样本最终验证。"
        "最终 BER 为 4.25e-4，符号准确率为 99.915%。"
    )
    add_body_paragraph(
        doc,
        "与 v8 相比，v10 在保持相同最终误码结果的基础上，将硬件周期数降低到原来的约 51.9%，对应 1.93 倍周期加速。"
        "OOC 综合显示 DSP 占用较低，说明 LANES=16 复用流水结构在训练硬件中具有较好的资源效率。"
    )

    add_heading(doc, "附录：主要文件路径", 1)
    add_table(
        doc,
        ["文件", "路径"],
        [
            ["v10 结果文件", str(V10_RESULT)],
            ["v10 XSim 日志", str(V10_LOG)],
            ["v8 结果文件", str(V8_RESULT)],
            ["v10 OOC 资源报告", str(UTIL_RPT)],
        ],
    )

    doc.save(REPORT_PATH)
    print(REPORT_PATH)
    print(img_v10)
    print(img_v8)
    print(img_util)


if __name__ == "__main__":
    main()
