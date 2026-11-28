#!/usr/bin/env python3
"""
Draw the workflow diagram shown at the top of the readme.

PURPOSE
    One picture of the whole pipeline: which reads go into which tool, and
    what comes out. It is drawn with matplotlib (not Mermaid) so that it
    looks the same on GitHub, in a PDF and on a slide, and so that it uses
    the same fonts and colours as Figures 1-4.

    The diagram is fixed: it describes the pipeline, not the data, so the
    script takes no pipeline output.

USAGE
    python make_workflow_figure.py --dest results

OUTPUT
    <dest>/figures/Workflow.pdf   vector
    <dest>/figures/Workflow.png   600 dpi
"""

import argparse
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch

MM = 1 / 25.4  # millimetres to inches

# Okabe-Ito colours, the same ones as in Figures 1-4
BLUE, ORANGE, GREEN, GREY = "#0072B2", "#D55E00", "#009E73", "#999999"
# pale versions of the same colours, used to fill the boxes
PALE = {BLUE: "#DCEBF5", ORANGE: "#F8E3D6", GREEN: "#D9F0EA", GREY: "#F0F0F0"}

plt.rcParams.update({
    "font.family": "sans-serif",
    "font.sans-serif": ["Arial", "Liberation Sans", "DejaVu Sans"],
    "font.size": 7, "pdf.fonttype": 42, "ps.fonttype": 42,
})


def box(ax, x, y, w, h, title, detail="", color=GREY):
    """A rounded box centred on (x, y): tool name in bold, one line of detail below."""
    ax.add_patch(FancyBboxPatch((x - w / 2, y - h / 2), w, h,
                                boxstyle="round,pad=0,rounding_size=0.8",
                                facecolor=PALE[color], edgecolor=color, linewidth=0.8, zorder=3))
    if detail:
        ax.text(x, y + h * 0.17, title, ha="center", va="center", fontweight="bold", fontsize=7, zorder=4)
        ax.text(x, y - h * 0.22, detail, ha="center", va="center", fontsize=5.5, color="#333333", zorder=4)
    else:
        ax.text(x, y, title, ha="center", va="center", fontweight="bold", fontsize=7, zorder=4)


def stage(ax, x0, y0, x1, y1, label):
    """A pale frame around the boxes of one stage, with the stage name at the top left."""
    ax.add_patch(FancyBboxPatch((x0, y0), x1 - x0, y1 - y0,
                                boxstyle="round,pad=0,rounding_size=1.0",
                                facecolor="#FAFAFA", edgecolor="#CCCCCC", linewidth=0.5, zorder=1))
    ax.text(x0 + 1.2, y1 - 1.0, label, ha="left", va="top", fontsize=6, color="#666666", zorder=2)


def arrow(ax, start, end, color="#444444"):
    """A straight arrow from one point to another."""
    ax.annotate("", xy=end, xytext=start, zorder=2,
                arrowprops=dict(arrowstyle="-|>", color=color, linewidth=0.8,
                                shrinkA=0, shrinkB=0, mutation_scale=7))


def note(ax, x, y, text, ha="center"):
    """Small grey text beside an arrow."""
    ax.text(x, y, text, ha=ha, va="center", fontsize=5.5, color="#555555", zorder=4)


def draw():
    fig, ax = plt.subplots(figsize=(183 * MM, 128 * MM))
    ax.set_xlim(0, 100)
    ax.set_ylim(0, 70)
    ax.axis("off")
    fig.subplots_adjust(left=0.01, right=0.99, top=0.99, bottom=0.01)

    W, H = 17, 5.6  # size of a normal box

    # ---- 1. input reads, with the read-only quality checks at the sides ----
    box(ax, 34, 66, W, H, "Short reads", "Illumina, paired FASTQ", BLUE)
    box(ax, 64, 66, W, H, "Long reads", "Oxford Nanopore FASTQ", ORANGE)
    box(ax, 10, 66, W, H, "FastQC + MultiQC", "quality of raw reads", GREY)
    box(ax, 88, 66, W, H, "NanoPlot", "raw and filtered reads", GREY)
    arrow(ax, (34 - W / 2, 66), (10 + W / 2, 66))
    arrow(ax, (64 + W / 2, 66), (88 - W / 2, 66))

    # ---- 2. read processing ----
    stage(ax, 20, 39.5, 78, 59.5, "Read processing")
    box(ax, 34, 53, W, H, "fastp", "trim, Q30, remove duplicates", BLUE)
    box(ax, 64, 53, W, H, "Filtlong", "≥ 1 kb, keep best 90%", ORANGE)
    box(ax, 64, 44, W, H, "Canu", "read correction", ORANGE)
    arrow(ax, (34, 66 - H / 2), (34, 53 + H / 2))
    arrow(ax, (64, 66 - H / 2), (64, 53 + H / 2))
    arrow(ax, (64, 53 - H / 2), (64, 44 + H / 2))

    # ---- 3. plasmids: built from the processed reads, beside the main line ----
    box(ax, 90, 49.5, 16, H, "Plassembler", "plasmids", GREEN)
    arrow(ax, (78, 49.5), (90 - 8, 49.5))
    note(ax, 90, 55.0, "trimmed short reads +\nfiltered long reads")

    # ---- 4. assembly, three ways ----
    stage(ax, 12, 22.5, 78, 34.5, "Assembly with Unicycler")
    box(ax, 24, 27, W, H, "Short-only", "comparison", BLUE)
    box(ax, 45, 27, W, H, "Hybrid", "final genome", GREEN)
    box(ax, 66, 27, W, H, "Long-only", "comparison", ORANGE)
    arrow(ax, (32, 53 - H / 2), (29.5, 27 + H / 2), BLUE)
    arrow(ax, (38, 53 - H / 2), (43, 27 + H / 2), BLUE)
    arrow(ax, (61, 44 - H / 2), (47, 27 + H / 2), ORANGE)
    arrow(ax, (66, 44 - H / 2), (66, 27 + H / 2), ORANGE)

    # ---- 5. what is done with the assemblies ----
    box(ax, 20, 12, 32, H, "CheckM2 · QUAST · BUSCO · read depth", "quality of all three; depth of short-only and hybrid", GREY)
    box(ax, 50, 12, 20, H, "Prokka · Bakta", "gene annotation", GREY)
    box(ax, 80, 12, 28, H, "Abricate · geNomad", "resistance genes, prophages", GREY)
    arrow(ax, (20, 22.5), (20, 12 + H / 2))
    arrow(ax, (50, 22.5), (50, 12 + H / 2))
    arrow(ax, (72, 22.5), (72, 12 + H / 2))
    arrow(ax, (90, 49.5 - H / 2), (90, 12 + H / 2))
    note(ax, 21, 18.6, "all three assemblies", ha="left")
    note(ax, 51, 18.6, "all three assemblies", ha="left")
    note(ax, 71, 18.6, "hybrid assembly", ha="right")
    note(ax, 91, 18.6, "plasmids", ha="left")

    # ---- 6. results ----
    box(ax, 50, 2.9, 60, 4.6, "Tables, figures and report", "", GREY)
    arrow(ax, (20, 12 - H / 2), (26, 2.9 + 2.3))
    arrow(ax, (50, 12 - H / 2), (50, 2.9 + 2.3))
    arrow(ax, (80, 12 - H / 2), (74, 2.9 + 2.3))
    return fig


def main():
    parser = argparse.ArgumentParser(description="Draw the workflow diagram.")
    parser.add_argument("--dest", default="results", help="results folder (default: results)")
    args = parser.parse_args()

    out = Path(args.dest) / "figures"
    out.mkdir(parents=True, exist_ok=True)
    fig = draw()
    # no date or software stamp, so the same script always gives the same files
    fig.savefig(out / "Workflow.pdf", metadata={"CreationDate": None, "ModDate": None})
    fig.savefig(out / "Workflow.png", dpi=600, metadata={"Software": None})
    plt.close(fig)
    print("wrote figures/Workflow.pdf and .png")


if __name__ == "__main__":
    main()
