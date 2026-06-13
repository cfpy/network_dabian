from __future__ import annotations

from pathlib import Path
from typing import Dict, List

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_CELL_VERTICAL_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor


ROOT = Path(r"C:\Users\19145\Desktop\dc\shaolu")
PROJ = ROOT / "adam_equalizer_71_64_1_project"
OUT_DIR = PROJ / "outputs"
REPORT_DIR = ROOT / "报告输出"
IMG_DIR = REPORT_DIR / "clean_log_screenshots_wrapped"
REPORT_PATH = REPORT_DIR / "Adam训练型PAM4神经网络均衡器硬件仿真总结报告_详细说明版.docx"

V8_RESULT = OUT_DIR / "adam_equalizer_v8_full_result.txt"
V10_RESULT = OUT_DIR / "adam_equalizer_v10_full_result.txt"
V8_LOG = OUT_DIR / "adam_equalizer_v8_full_etafix_run_console.log"
V10_LOG = PROJ / "xsim_cli_v10_full" / "xsim_full_stdout.log"
UTIL_RPT = OUT_DIR / "synth_adam_v10_ooc_utilization.rpt"

IMG_V10 = IMG_DIR / "clean_v10_xsim_full_log.png"
IMG_V8 = IMG_DIR / "clean_v8_xsim_full_log.png"
IMG_UTIL = IMG_DIR / "clean_v10_ooc_utilization.png"


def parse_kv(path: Path) -> Dict[str, str]:
    data: Dict[str, str] = {}
    for line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            data[k.strip()] = v.strip()
    return data


def set_run_font(run, size: float, bold: bool = False, font: str = "宋体") -> None:
    run.font.name = font
    run._element.rPr.rFonts.set(qn("w:eastAsia"), font)
    run.font.size = Pt(size)
    run.font.bold = bold
    run.font.color.rgb = RGBColor(0, 0, 0)


def add_heading_cn(doc: Document, text: str, level: int) -> None:
    size_map = {1: 16, 2: 14, 3: 12, 4: 11}
    before_map = {1: 220, 2: 160, 3: 110, 4: 80}
    p = doc.add_paragraph()
    p.paragraph_format.space_before = Pt(before_map.get(level, 80) / 20)
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.line_spacing = 1.15
    r = p.add_run(text)
    set_run_font(r, size_map.get(level, 11), bold=True)


def add_body(doc: Document, text: str) -> None:
    p = doc.add_paragraph()
    p.paragraph_format.first_line_indent = Cm(0.74)
    p.paragraph_format.line_spacing = 1.25
    p.paragraph_format.space_after = Pt(4)
    r = p.add_run(text)
    set_run_font(r, 10.5, bold=False)


def add_caption(doc: Document, text: str) -> None:
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(6)
    r = p.add_run(text)
    set_run_font(r, 10, bold=False)


def shade_cell(cell, fill: str) -> None:
    tc_pr = cell._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:fill"), fill)
    tc_pr.append(shd)


def set_cell(cell, text: str, bold: bool = False) -> None:
    cell.text = ""
    p = cell.paragraphs[0]
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER if len(text) < 18 else WD_ALIGN_PARAGRAPH.LEFT
    r = p.add_run(text)
    set_run_font(r, 9.5, bold=bold)
    cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER


def add_table(doc: Document, headers: List[str], rows: List[List[str]]) -> None:
    table = doc.add_table(rows=1, cols=len(headers))
    table.style = "Table Grid"
    for idx, header in enumerate(headers):
        set_cell(table.rows[0].cells[idx], header, bold=True)
        shade_cell(table.rows[0].cells[idx], "D9EAF7")
    for row in rows:
        cells = table.add_row().cells
        for idx, value in enumerate(row):
            set_cell(cells[idx], value)
    doc.add_paragraph()


def main() -> None:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    for img in (IMG_V10, IMG_V8, IMG_UTIL):
        if not img.exists():
            raise FileNotFoundError(f"截图不存在，请先运行 capture_clean_powershell_log_screenshots.ps1: {img}")

    v8 = parse_kv(V8_RESULT)
    v10 = parse_kv(V10_RESULT)

    v8_cycles = int(v8["cycle_count_last"])
    v10_cycles = int(v10["cycle_count_last"])
    speedup_cycles = v8_cycles / v10_cycles
    ber = int(v10["valid_bit_error_count"]) / (int(v10["valid_full_samples"]) * 2)
    symbol_acc = 1 - int(v10["valid_symbol_error_count"]) / int(v10["valid_full_samples"])

    doc = Document()
    section = doc.sections[0]
    section.page_width = Cm(21.0)
    section.page_height = Cm(29.7)
    section.top_margin = Cm(2.2)
    section.bottom_margin = Cm(2.0)
    section.left_margin = Cm(2.4)
    section.right_margin = Cm(2.4)

    normal = doc.styles["Normal"]
    normal.font.name = "宋体"
    normal._element.rPr.rFonts.set(qn("w:eastAsia"), "宋体")
    normal.font.size = Pt(10.5)
    normal.font.color.rgb = RGBColor(0, 0, 0)

    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run("Adam 训练型 PAM4 神经网络均衡器硬件仿真总结报告")
    set_run_font(r, 18, bold=True)

    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r = p.add_run("基于 71-64-1 网络结构的 v10 复用流水实现")
    set_run_font(r, 11, bold=False)

    add_heading_cn(doc, "一、工程概述", 1)
    add_heading_cn(doc, "（一）验证目标", 2)
    add_body(
        doc,
        "本报告总结 Adam 训练型 PAM4 神经网络均衡器的硬件仿真结果。验证对象为 v10 版本 RTL，重点检查完整训练流程、验证流程、学习率衰减、best model 保存以及最终误码统计是否能够在仿真中稳定完成。"
    )
    add_heading_cn(doc, "1. 网络和数据配置", 3)
    add_body(
        doc,
        "网络结构为 71 tap 输入、64 个隐藏层神经元和 1 个线性输出；训练窗口数为 9930，完整验证窗口数为 200000，训练轮数为 200 epoch。"
    )
    add_heading_cn(doc, "① 证据来源", 4)
    add_body(
        doc,
        f"本报告使用的证据来自原始 XSim 日志、v8 对比日志和 Vivado OOC 综合报告，路径分别为：{V10_LOG}、{V8_LOG}、{UTIL_RPT}。"
    )

    add_heading_cn(doc, "（二）v10 版本的实现边界", 2)
    add_body(
        doc,
        "v10 版本实现的是光通信 PAM4 均衡算法中的神经网络训练与验证硬件核心。它能够在 RTL 仿真中读取训练样本、执行前向传播、计算误差、完成反向传播梯度累加、执行 Adam 参数更新，并在验证集上统计符号错误数和 bit 错误数。"
    )
    add_body(
        doc,
        "需要明确的是，v10 不是完整的高速光接收链路板级工程。它不包含 ADC、SerDes、CDR、实时采样同步、跨时钟域数据搬运、AXI/UART/JTAG 主机接口、板级约束、bitstream 生成和上板 ILA 验证等内容。"
    )
    add_heading_cn(doc, "1. 已实现与未实现内容", 3)
    add_table(
        doc,
        ["类别", "v10 当前状态", "说明"],
        [
            ["神经网络前向传播", "已实现", "71 tap 输入、64 hidden、Leaky ReLU、1 路线性输出"],
            ["训练误差计算", "已实现", "输出与目标 PAM4 类别对应的定点目标值比较"],
            ["反向传播梯度", "已实现", "包含输出层梯度、隐藏层误差回传和 w1/w2/b1/b2 梯度累加"],
            ["Adam 参数更新", "已实现", "包含 m/v 状态、偏置校正表、开方、除法和 master weight 更新"],
            ["验证集 BER 统计", "已实现", "支持训练中子集验证和训练后 200000 条完整验证"],
            ["best model 保存", "已实现", "验证 bit error 变小时保存当前最佳 12-bit 推理权重"],
            ["学习率衰减", "已实现", "连续未提升后右移衰减，仿真中触发 3 次"],
            ["高速光电接口", "未实现", "未包含 ADC/SerDes/CDR/实时采样接口"],
            ["板级工程", "未实现", "未生成 v10 bitstream，未进行 v10 上板测试"],
            ["主机控制接口", "未实现", "未封装 AXI、UART、PCIe 或 JTAG 寄存器控制"],
        ],
    )

    add_heading_cn(doc, "二、v10 硬件实现方案", 1)
    add_heading_cn(doc, "（一）训练核心结构", 2)
    add_body(
        doc,
        "v10 版本保留高精度 master weight、Adam 一阶和二阶矩状态、周期性验证、学习率衰减和 best model 保存机制。计算结构采用 LANES=16 的复用流水方式，以减少重复状态推进和验证阶段的周期消耗。"
    )
    add_heading_cn(doc, "1. 主要参数", 3)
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
            ["完整验证窗口", "200000 条"],
            ["并行复用度", "LANES=16"],
        ],
    )

    add_heading_cn(doc, "（二）前向传播硬件实现", 2)
    add_body(
        doc,
        "前向传播部分是均衡器推理功能的核心。每个输入样本由 71 个抽头组成，每个抽头采用 12-bit 定点数据表示，拼接后形成 71×12 bit 的输入窗口。该输入窗口对应光信号均衡中的滑动采样窗口，用于恢复当前 PAM4 符号。"
    )
    add_heading_cn(doc, "1. 隐藏层计算", 3)
    add_body(
        doc,
        "隐藏层共有 64 个神经元。v10 没有把 71×64 个乘法完全展开，而是采用 LANES=16 的复用结构分组完成乘加。这样可以在保持一定并行度的同时显著降低 DSP 和组合逻辑压力。隐藏层加权和完成后进入 Leaky ReLU 激活函数，负半轴按固定比例泄放。"
    )
    add_heading_cn(doc, "① 输出层和判决", 4)
    add_body(
        doc,
        "输出层为 64 到 1 的线性输出。输出定点值经过阈值判决映射为 PAM4 类别 0/1/2/3。验证阶段会将该预测类别与 y_valid 标签比较，同时统计 symbol error 和 PAM4 bit error。也就是说，v10 内部不仅能算出神经网络输出，还能直接形成面向 BER 统计的判决结果。"
    )

    add_heading_cn(doc, "（三）反向传播和 Adam 更新实现", 2)
    add_body(
        doc,
        "反向传播部分用于在硬件中训练均衡器权重。v10 对每个训练样本执行前向传播后，计算输出误差 delta2，再根据输出层权重和 Leaky ReLU 导数回传隐藏层误差。随后按 mini-batch 累加 w2、b2、w1、b1 的梯度。"
    )
    add_heading_cn(doc, "1. 梯度累加", 3)
    add_body(
        doc,
        "w2 和 b1 相关的回传累加采用 16 lane 分组处理；w1 梯度规模最大，深度为 71×64=4544，因此 v10 保留顺序累加方式，以便 Vivado 能完成 OOC 综合并将主要存储结构映射为更可控的存储资源。"
    )
    add_heading_cn(doc, "① Adam 状态更新", 4)
    add_body(
        doc,
        "每个 batch 结束后，v10 对参数执行 Adam 更新。硬件中保存一阶矩 m 和二阶矩 v，读取 beta1/beta2 偏置校正查找表，计算 m_hat 和 v_hat，并通过整数平方根和逐位除法得到更新步长。更新首先作用在 32-bit master weight 上，再量化回 12-bit 推理权重，避免小学习率更新长期被 12-bit 量化步长吞掉。"
    )

    add_heading_cn(doc, "（四）训练控制和验证机制", 2)
    add_body(
        doc,
        "v10 的训练控制逻辑覆盖完整 200 epoch 训练流程。每个 epoch 包含 20 个 batch，其中前 19 个 batch 为 512 条样本，最后一个 batch 为 202 条样本，共 9930 条训练窗口。训练过程中每隔 10 个 epoch 触发一次 8192 条样本的验证子集评估。"
    )
    add_heading_cn(doc, "1. best model 与学习率衰减", 3)
    add_body(
        doc,
        "当验证子集 bit error 小于历史最优值时，硬件会保存当前 12-bit 推理权重作为 best model。若连续多次验证没有进一步降低 bit error，则学习率右移一位实现衰减。全量仿真结果显示，v10 在 200 epoch 训练过程中学习率衰减触发 3 次，best_epoch 为 90。"
    )
    add_heading_cn(doc, "① 最终完整验证", 4)
    add_body(
        doc,
        "训练结束后，v10 会恢复 best model，并对 200000 条完整验证样本进行最终统计。最终结果为 valid_symbol_error_count=170、valid_bit_error_count=170，对应 BER=4.25e-4。"
    )

    add_heading_cn(doc, "三、v10 与完整光信号均衡器系统的关系", 1)
    add_heading_cn(doc, "（一）已经覆盖的均衡器核心功能", 2)
    add_body(
        doc,
        "从算法功能看，v10 已覆盖神经网络均衡器最关键的数字处理闭环：输入窗口进入网络，网络完成前向判决，判决误差驱动反向传播，Adam 更新权重，训练后使用最佳权重进行验证。因此它可以称为训练型神经网络均衡器核心的 RTL 实现。"
    )
    add_heading_cn(doc, "1. 与前向上板工程的区别", 3)
    add_body(
        doc,
        "此前已经完成的前向 ILA 工程主要验证训练后固定权重的 FPGA 推理复现能力，即板上输出是否与 MATLAB 定点结果一致。v10 则进一步加入了训练过程本身，权重不是固定不变，而是在 RTL 中通过反向传播和 Adam 规则更新。"
    )
    add_heading_cn(doc, "① 尚未覆盖的板级系统", 4)
    add_body(
        doc,
        "完整光信号均衡器系统还需要实时输入输出接口、时钟复位、跨时钟域处理、板级约束、调试接口、上板 bitstream 和实际硬件链路验证。v10 当前停留在 XSim 全量仿真和 OOC 综合阶段，因此不能表述为已经完成整条光接收链路的硬件实现。"
    )

    add_heading_cn(doc, "四、全量仿真结果", 1)
    add_heading_cn(doc, "（一）v10 全量 XSim 通过情况", 2)
    add_body(
        doc,
        "v10 全量 XSim 仿真完成后输出 TEST_PASSED。最终完整验证检查 200000 个 PAM4 符号，符号错误数为 170，bit 错误数为 170。"
    )
    add_heading_cn(doc, "1. 关键计数结果", 3)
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
    add_heading_cn(doc, "① 原始日志截图", 4)
    doc.add_picture(str(IMG_V10), width=Cm(16.0))
    add_caption(doc, "图 1  PowerShell 读取 v10 原始 XSim 日志的截图")

    add_heading_cn(doc, "五、v8 与 v10 加速效果对比", 1)
    add_heading_cn(doc, "（一）周期数对比", 2)
    add_body(
        doc,
        "v8 与 v10 使用相同的数据规模、训练轮数和完整验证规模，最终 valid_bit_error_count 均为 170。v10 的硬件周期数由 v8 的 21092106067 降至 10941326035，周期加速比为 1.93 倍。"
    )
    add_heading_cn(doc, "1. 对比结果", 3)
    add_table(
        doc,
        ["对比项", "v8", "v10", "说明"],
        [
            ["cycle_count_last", str(v8_cycles), str(v10_cycles), f"v10 周期加速 {speedup_cycles:.2f}x"],
            ["XSim elapsed", "10:27:23", "03:13:16", "仿真墙钟时间约 3.25x"],
            ["valid_bit_error_count", v8["valid_bit_error_count"], v10["valid_bit_error_count"], "完整验证结果一致"],
            ["BER", f"{int(v8['valid_bit_error_count']) / (int(v8['valid_full_samples']) * 2):.6e}", f"{ber:.6e}", "未牺牲误码性能"],
            ["status", v8["status"], v10["status"], "两版均通过"],
        ],
    )
    add_heading_cn(doc, "① v8 原始日志截图", 4)
    doc.add_picture(str(IMG_V8), width=Cm(16.0))
    add_caption(doc, "图 2  PowerShell 读取 v8 原始 XSim 日志的截图")

    add_heading_cn(doc, "六、综合资源评估", 1)
    add_heading_cn(doc, "（一）OOC 综合结果", 2)
    add_body(
        doc,
        "v10 已完成 Vivado out-of-context 综合。资源统计显示，该复用流水训练核心主要消耗 LUT 和 BRAM，DSP 使用量为 114 个，约占 XCVU9P 器件 DSP 总量的 1.67%。"
    )
    add_heading_cn(doc, "1. 资源利用率", 3)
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
    add_heading_cn(doc, "① 原始综合报告截图", 4)
    doc.add_picture(str(IMG_UTIL), width=Cm(16.0))
    add_caption(doc, "图 3  PowerShell 读取 v10 OOC 综合资源报告的截图")

    add_heading_cn(doc, "七、结论", 1)
    add_heading_cn(doc, "（一）验证结论", 2)
    add_body(
        doc,
        "v10 版本已经实现神经网络均衡器训练核心的 RTL 闭环，包括前向传播、反向传播、Adam 更新、best model 保存、学习率衰减和完整验证 BER 统计。它通过了 200 epoch 全量 XSim 仿真，并完成 200000 条样本的最终验证。最终 BER 为 4.25e-4，符号准确率为 99.915%。"
    )
    add_heading_cn(doc, "1. 优化结论", 3)
    add_body(
        doc,
        "与 v8 相比，v10 在保持相同最终误码结果的基础上，将硬件周期数降低到原来的约 51.9%，对应约 1.93 倍周期加速。"
    )
    add_heading_cn(doc, "① 后续工作", 4)
    add_body(
        doc,
        "后续可在保持当前训练正确性的基础上继续开展时序约束、接口封装和板级验证工作。"
    )

    doc.save(REPORT_PATH)
    print(REPORT_PATH)


if __name__ == "__main__":
    main()
