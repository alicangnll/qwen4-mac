#!/usr/bin/env python3
"""Regenerate qwen4-mac benchmark assets (EN/TR/ZH) with current measurements.

Layout mirrors the existing assets/benchmark-*.png: three horizontal bar panels
(decode speed, context window, process RSS) on the repo's dark theme.
"""

from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

OUT_DIR = Path(__file__).resolve().parent

BG     = "#0d1117"
PANEL  = "#161b22"
BORDER = "#30363d"
TEXT   = "#f0f6fc"
MUTED  = "#8b949e"
BLUE   = "#338ced"
AQUA   = "#00a888"
GREEN  = "#0aac23"
AMBER  = "#d28e05"
VIOLET = "#9887ef"
GRAY   = "#8b949e"
RED    = "#eb6263"

ROWS = [
    # label line 1, line 2, color, decode, ctx_k, rss
    ("Qwen4 Unsloth Turbo 80K", "(80K ctx, q8_0 KV, MTP 78%)", BLUE, 47.60, 80, 12.15),
    ("Qwen4 Unsloth Censored", "(196K ctx, T4/T3, MTP 75%)", AQUA, 39.70, 196, 12.53),
    ("Qwen4 Unsloth + Heretic-v3", "(128K filled @ 160K, T4/T3)", GREEN, 38.92, 160, 12.68),
    ("Qwen4 AtomicChat AD-IQ2_XXS", "(5.3K TR chat @ 196K, no LoRA)", BLUE, 33.93, 196, 12.54),
    ("Bilge-9B-Talimat f16 K/turbo4 V", "(16K bench, fa on, +7% prefill vs f16)", AMBER, 17.50, 32, 7.30),
    ("Inkling-2-Mini AD-IQ2_M", "(DSpark MTP, 256K, T4/T3)", VIOLET, 18.65, 256, 10.78),
    ("Qwen4 Stock Cap", "(-ngl 30, 44K ctx)", GRAY, 18.70, 44, 9.10),
]

TRANSLATIONS = {
    "en": {
        "title": "Apple M4 Mac mini (16 GB) - Live Measured Benchmarks (llama.cpp b13494 + TurboQuant+)",
        "sub": "Raw single-machine measurements on 16 GB unified memory  |  Zero OOM  |  -ngl 99 (wired=14336 MB)",
        "p1": "Decode Speed (tok/s)", "p2": "Context Window (K tokens)", "p3": "Process RSS (GB)",
        "gb_limit": "16 GB",
        "suffix": {4: " (dense, KV-tuned)", 5: " (M4 Pro/Max rec.)", 6: ""},
    },
    "tr": {
        "title": "Apple M4 Mac mini (16 GB) - Canlı Ölçümler (llama.cpp b13494 + TurboQuant+)",
        "sub": "16 GB birleşik bellekte tek makine ölçümleri  |  Sıfır OOM  |  -ngl 99 (wired=14336 MB)",
        "p1": "Decode Hızı (tok/s)", "p2": "Bağlam Penceresi (K token)", "p3": "Süreç RSS (GB)",
        "gb_limit": "16 GB",
        "suffix": {4: " (dense, KV-ayarlı)", 5: " (M4 Pro/Max önerilir)", 6: ""},
    },
    "zh": {
        "title": "Apple M4 Mac mini (16 GB) - 实测数据 (llama.cpp b13494 + TurboQuant+)",
        "sub": "16 GB 统一内存单机实测  |  零 OOM  |  -ngl 99 (wired=14336 MB)",
        "p1": "Decode 速度 (tok/s)", "p2": "上下文窗口 (K tokens)", "p3": "进程 RSS (GB)",
        "gb_limit": "16 GB",
        "suffix": {4: " (稠密, KV 调优)", 5: " (推荐 M4 Pro/Max)", 6: ""},
    },
}

FILENAMES = {"en": "benchmark-en.png", "tr": "benchmark-tr.png", "zh": "benchmark.png"}


def render(lang: str):
    t = TRANSLATIONS[lang]
    n = len(ROWS)
    ys = np.arange(n)[::-1]

    if lang == "zh":
        matplotlib.rcParams["font.family"] = ["Hiragino Sans GB", "DejaVu Sans"]

    fig, axes = plt.subplots(1, 3, figsize=(29.7, 11.16), facecolor=BG,
                             gridspec_kw={"width_ratios": [1.25, 1.0, 1.0]})
    fig.subplots_adjust(left=0.155, right=0.985, top=0.80, bottom=0.10, wspace=0.42)

    decodes  = [r[3] for r in ROWS]
    ctxs     = [r[4] for r in ROWS]
    rss      = [r[5] for r in ROWS]
    colors   = [r[2] for r in ROWS]

    # Panel 1: decode speed
    ax = axes[0]
    ax.set_facecolor(PANEL)
    ax.barh(ys, decodes, height=0.62, color=colors, edgecolor=BG, linewidth=2, zorder=3)
    for y, v, r in zip(ys, decodes, ROWS):
        extra = t["suffix"].get(list(ROWS.index(x) for x in ROWS if x is r)[0], "") if False else ""
        ax.text(v + 0.8, y, f"{v:.2f}", va="center", ha="left", color=TEXT,
                fontsize=13, fontweight="bold")
    ax.set_yticks(ys)
    ax.set_yticklabels([f"{r[0]}\n{r[1]}" for r in ROWS], color=TEXT, fontsize=11.5)
    ax.set_title(t["p1"], color=TEXT, fontsize=16, fontweight="bold", pad=12)
    ax.set_xlim(0, 62)
    ax.tick_params(axis="x", colors=MUTED, labelsize=10)
    ax.tick_params(axis="y", length=0)
    ax.grid(axis="x", color=BORDER, linewidth=0.6, alpha=0.55, zorder=0)
    for s in ax.spines.values():
        s.set_color(BORDER)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.spines["left"].set_visible(False)

    # Panel 2: context window
    ax = axes[1]
    ax.set_facecolor(PANEL)
    ax.barh(ys, ctxs, height=0.62, color=colors, edgecolor=BG, linewidth=2, zorder=3)
    for y, v in zip(ys, ctxs):
        ax.text(v + 4, y, f"{v}K", va="center", ha="left", color=TEXT,
                fontsize=13, fontweight="bold")
    ax.set_yticks(ys)
    ax.set_yticklabels([])
    ax.set_title(t["p2"], color=TEXT, fontsize=16, fontweight="bold", pad=12)
    ax.set_xlim(0, 300)
    ax.tick_params(axis="x", colors=MUTED, labelsize=10)
    ax.tick_params(axis="y", length=0)
    ax.grid(axis="x", color=BORDER, linewidth=0.6, alpha=0.55, zorder=0)
    for s in ax.spines.values():
        s.set_color(BORDER)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.spines["left"].set_visible(False)

    # Panel 3: RSS
    ax = axes[2]
    ax.set_facecolor(PANEL)
    ax.barh(ys, rss, height=0.62, color=colors, edgecolor=BG, linewidth=2, zorder=3)
    for y, v in zip(ys, rss):
        ax.text(v - 0.25, y, f"{v:.2f}", va="center", ha="right", color=BG,
                fontsize=13, fontweight="bold")
    ax.axvline(16, color=RED, linewidth=1.6, linestyle=":", zorder=4)
    ax.text(16.15, n - 0.45, t["gb_limit"], color=RED, fontsize=11, ha="left", va="top")
    ax.set_yticks(ys)
    ax.set_yticklabels([])
    ax.set_title(t["p3"], color=TEXT, fontsize=16, fontweight="bold", pad=12)
    ax.set_xlim(0, 21)
    ax.tick_params(axis="x", colors=MUTED, labelsize=10)
    ax.tick_params(axis="y", length=0)
    ax.grid(axis="x", color=BORDER, linewidth=0.6, alpha=0.55, zorder=0)
    for s in ax.spines.values():
        s.set_color(BORDER)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.spines["left"].set_visible(False)

    fig.suptitle(t["title"], color=TEXT, fontsize=22, fontweight="bold", y=0.955)
    fig.text(0.5, 0.875, t["sub"], ha="center", color=MUTED, fontsize=13)

    out = OUT_DIR / FILENAMES[lang]
    fig.savefig(out, dpi=100, facecolor=BG)
    plt.close(fig)
    print(f"saved {out}")


def main():
    for lang in ("en", "tr", "zh"):
        render(lang)


if __name__ == "__main__":
    main()
