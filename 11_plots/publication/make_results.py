#!/usr/bin/env python3
"""
Build the publication results kept in git: summary tables, figures in
journal format, and the numbers behind every figure.

PURPOSE
    The pipeline writes many large files per sample (reads, alignments,
    assemblies). Those stay out of git. This script reads the pipeline
    output of ALL samples and writes the small, citable part:

        <dest>/tables/        summary tables (TSV), one row per sample or item
        <dest>/figures/       Figure 1-4 as PDF (vector) and PNG (600 dpi)
        <dest>/source_data/   for each figure panel, the numbers that are drawn

    Every figure is drawn only from its source_data file, so a reader can
    check or redraw any figure from the TSV alone.

USAGE
    python make_results.py --pipeline-outdir <outdir of the Nextflow run> --dest results

    Needs pandas and matplotlib (the environment of the PLOTS process).

FIGURES
    Figure 1  Read processing: what each cleaning step removed
    Figure 2  Short-only, long-only and hybrid assemblies compared
    Figure 3  The hybrid assembly, contig by contig, and its read depth
    Figure 4  Plasmids, resistance genes and prophages

FORMAT
    183 mm wide (two-column width of Nature-family journals), Arial,
    text 5-7 pt, panel letters in bold lower case, colour-blind-safe
    colours (Okabe-Ito), fonts kept as text in the PDF.
"""

import argparse
import gzip
import json
import re
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Patch
import numpy as np
import pandas as pd

# ----------------------------------------------------------------------------
# Style
# ----------------------------------------------------------------------------
MM = 1 / 25.4            # millimetres to inches
FULL_WIDTH = 183 * MM    # two-column figure width

KINDS = ["01_short_only", "02_long_only", "03_hybrid"]
KIND_LABEL = {"01_short_only": "Short-only", "02_long_only": "Long-only", "03_hybrid": "Hybrid"}
KIND_COLOR = {"01_short_only": "#0072B2", "02_long_only": "#D55E00", "03_hybrid": "#009E73"}
BLUE, ORANGE, GREEN, PURPLE, GREY, YELLOW, SKY = (
    "#0072B2", "#D55E00", "#009E73", "#CC79A7", "#999999", "#E69F00", "#56B4E9")

plt.rcParams.update({
    "font.family": "sans-serif",
    "font.sans-serif": ["Arial", "Liberation Sans", "DejaVu Sans"],
    "font.size": 7, "axes.labelsize": 7, "axes.titlesize": 7,
    "xtick.labelsize": 6, "ytick.labelsize": 6, "legend.fontsize": 6,
    "axes.linewidth": 0.5, "xtick.major.width": 0.5, "ytick.major.width": 0.5,
    "xtick.major.size": 2.5, "ytick.major.size": 2.5,
    "axes.spines.top": False, "axes.spines.right": False,
    "legend.frameon": False, "lines.linewidth": 0.8,
    "pdf.fonttype": 42, "ps.fonttype": 42, "savefig.dpi": 600,
})


def panel_letter(ax, letter):
    """Bold lower-case panel letter at the top left of a panel."""
    ax.text(-0.16, 1.08, letter, transform=ax.transAxes, fontsize=8,
            fontweight="bold", va="bottom", ha="right")


def save(fig, dest, name):
    """Save a figure as PDF (vector) and PNG (600 dpi)."""
    out = dest / "figures"
    out.mkdir(parents=True, exist_ok=True)
    # no creation date / software stamp in the files, so that the same data always
    # gives byte-identical figures (a re-run then shows no change in Git)
    fig.savefig(out / f"{name}.pdf", metadata={"CreationDate": None, "ModDate": None})
    fig.savefig(out / f"{name}.png", dpi=600, metadata={"Software": None})
    plt.close(fig)
    print(f"  wrote figures/{name}.pdf and .png")


def write_table(df, dest, folder, name):
    out = dest / folder
    out.mkdir(parents=True, exist_ok=True)
    df = df.copy()
    for column in df.select_dtypes("float").columns:
        # counts read from text reports arrive as floats; write whole numbers as integers
        values = df[column].dropna()
        if len(values) and (values % 1 == 0).all():
            df[column] = df[column].astype("Int64")
    df.to_csv(out / name, sep="\t", index=False, float_format="%.4g")
    print(f"  wrote {folder}/{name} ({len(df)} rows)")
    return df


def label_bars(ax, bars, fmt="{:,.0f}", size=5):
    for bar in bars:
        h = bar.get_height()
        if np.isfinite(h):
            ax.annotate(fmt.format(h), (bar.get_x() + bar.get_width() / 2, h),
                        xytext=(0, 1), textcoords="offset points",
                        ha="center", va="bottom", fontsize=size)


# ----------------------------------------------------------------------------
# Readers: one small function per kind of pipeline output file
# ----------------------------------------------------------------------------
def nanostats(path):
    """Number of reads, total bases and N50 from a NanoPlot NanoStats.txt."""
    out = {}
    for line in Path(path).read_text().splitlines():
        if ":" in line:
            key, value = line.split(":", 1)
            value = value.strip().replace(",", "")
            if re.fullmatch(r"[\d.]+", value):
                out[key.strip()] = float(value)
    return {"reads": out.get("Number of reads"), "bases": out.get("Total bases"),
            "n50": out.get("Read length N50")}


def fasta_lengths(path):
    """(name, length, header) for every sequence of a FASTA file (plain or .gz)."""
    opener = gzip.open if str(path).endswith(".gz") else open
    records, name, header, length = [], None, None, 0
    with opener(path, "rt") as handle:
        for line in handle:
            if line.startswith(">"):
                if name is not None:
                    records.append((name, length, header))
                header = line[1:].strip()
                name, length = header.split()[0], 0
            else:
                length += len(line.strip())
    if name is not None:
        records.append((name, length, header))
    return records


def n50(lengths):
    lengths = sorted(lengths, reverse=True)
    half, running = sum(lengths) / 2, 0
    for length in lengths:
        running += length
        if running >= half:
            return length
    return 0


def read_tsv(path, **kwargs):
    """Read a TSV; an absent or empty file gives an empty table."""
    path = Path(path)
    if not path.exists() or path.stat().st_size == 0:
        return pd.DataFrame()
    try:
        return pd.read_csv(path, sep="\t", **kwargs)
    except pd.errors.EmptyDataError:
        return pd.DataFrame()


# ----------------------------------------------------------------------------
# Tables
# ----------------------------------------------------------------------------
def table_read_processing(samples, root):
    rows = []
    for s in samples:
        base = root / s
        fastp = json.loads((base / "qc_after/short_reads" / f"{s}.fastp.json").read_text())
        before, after = fastp["summary"]["before_filtering"], fastp["summary"]["after_filtering"]
        raw = nanostats(base / "qc_before/long_reads/nanoplot/NanoStats.txt")
        filt = nanostats(base / "qc_after/long_reads/nanoplot/NanoStats.txt")
        corrected = [length for _, length, _ in
                     fasta_lengths(base / "processed_reads/long_reads" / f"{s}_long_corrected.fasta.gz")]
        rows.append({
            "sample": s,
            "short_reads_raw": before["total_reads"], "short_bases_raw": before["total_bases"],
            "short_q30_rate_raw": before["q30_rate"],
            "short_reads_trimmed": after["total_reads"], "short_bases_trimmed": after["total_bases"],
            "short_q30_rate_trimmed": after["q30_rate"],
            "short_duplication_rate": fastp["duplication"]["rate"],
            "long_reads_raw": raw["reads"], "long_bases_raw": raw["bases"], "long_n50_raw": raw["n50"],
            "long_reads_filtered": filt["reads"], "long_bases_filtered": filt["bases"],
            "long_n50_filtered": filt["n50"],
            "long_reads_corrected": len(corrected), "long_bases_corrected": sum(corrected),
            "long_n50_corrected": n50(corrected),
        })
    return pd.DataFrame(rows)


def table_assemblies(samples, root):
    rows = []
    for s in samples:
        for kind in KINDS:
            base, short = root / s, kind[3:]
            contigs = fasta_lengths(base / "assembly" / kind / "assembly.fasta")
            lengths = [length for _, length, _ in contigs]
            quast = read_tsv(base / "quality/quast" / kind / "transposed_report.tsv").iloc[0]
            checkm = read_tsv(base / "quality/checkm2" / short / "quality_report.tsv").iloc[0]
            busco_file = next((base / "quality/busco" / short).glob("short_summary*.json"))
            busco = json.loads(busco_file.read_text())["results"]
            bakta = {}
            bakta_txt = base / "annotation/bakta" / kind / f"{kind}.txt"
            if bakta_txt.exists():
                for line in bakta_txt.read_text().splitlines():
                    if ":" in line:
                        key, value = line.split(":", 1)
                        bakta[key.strip()] = value.strip()
            rows.append({
                "sample": s, "assembly": KIND_LABEL[kind],
                "contigs": len(lengths), "total_length_bp": sum(lengths),
                "largest_contig_bp": max(lengths), "n50_bp": n50(lengths),
                "circular_contigs": sum("circular=true" in header for _, _, header in contigs),
                "gc_percent": float(quast["GC (%)"]),
                "checkm2_completeness": float(checkm["Completeness_General"]),
                "checkm2_contamination": float(checkm["Contamination"]),
                # CheckM2 runs with --allmodels and reports two completeness estimates.
                # The figures use the general model for all assemblies so that they are
                # comparable; the specific-model value and the model CheckM2 itself
                # would pick are kept in the table for transparency.
                "checkm2_completeness_specific_model": float(checkm["Completeness_Specific"]),
                "checkm2_model_selected": str(checkm["Completeness_Model_Used"]),
                "busco_complete_single": busco["Single copy percentage"],
                "busco_complete_duplicated": busco["Multi copy percentage"],
                "busco_fragmented": busco["Fragmented percentage"],
                "busco_missing": busco["Missing percentage"],
                "busco_markers": busco["n_markers"],
                "bakta_cds": bakta.get("CDSs"), "bakta_rrna": bakta.get("rRNAs"),
                "bakta_trna": bakta.get("tRNAs"), "bakta_hypothetical": bakta.get("hypotheticals"),
            })
    return pd.DataFrame(rows)


def depth_per_contig(path):
    """Mean depth of every contig, and the list of depths, from samtools depth."""
    depth = pd.read_csv(path, sep="\t", header=None, names=["contig", "pos", "depth"],
                        dtype={"contig": str, "pos": np.int32, "depth": np.int32})
    return depth


def table_hybrid_contigs(samples, root):
    """One row per contig of the hybrid assembly, plus depth histograms."""
    rows, hist_rows = [], []
    bins = np.logspace(0, 4, 81)   # depth 1x to 10,000x, 20 bins per tenfold
    for s in samples:
        base = root / s
        contigs = fasta_lengths(base / "assembly/03_hybrid/assembly.fasta")
        mean_depth = {}
        for tech, folder in [("short", "short_reads/short_vs_hybrid"), ("long", "long_reads/long_vs_hybrid")]:
            depth = depth_per_contig(base / "quality/coverage" / folder / "depth.txt")
            # samtools depth leaves out positions with no reads, so divide the
            # summed depth by the contig length, not by the number of rows.
            summed = depth.groupby("contig")["depth"].sum()
            for name, length, _ in contigs:
                mean_depth[(tech, name)] = summed.get(name, 0) / length
            counts, _ = np.histogram(depth["depth"].clip(lower=1), bins=bins)
            for low, high, count in zip(bins[:-1], bins[1:], counts):
                hist_rows.append({"sample": s, "reads": tech, "depth_from": low, "depth_to": high,
                                  "positions": int(count), "fraction": count / counts.sum()})
        plasmid = read_tsv(base / "prophage/assembly_level/assembly_summary/assembly_plasmid_summary.tsv")
        virus = read_tsv(base / "prophage/assembly_level/assembly_summary/assembly_virus_summary.tsv")
        genomad_plasmids = set(plasmid["seq_name"].astype(str)) if len(plasmid) else set()
        provirus_count = (virus["seq_name"].astype(str).str.split("|").str[0].value_counts().to_dict()
                          if len(virus) else {})
        for name, length, header in contigs:
            unicycler_depth = re.search(r"depth=([\d.]+)x", header)
            rows.append({
                "sample": s, "contig": name, "length_bp": length,
                "circular": "circular=true" in header,
                "unicycler_depth_x": float(unicycler_depth.group(1)) if unicycler_depth else np.nan,
                "mean_depth_short": mean_depth[("short", name)],
                "mean_depth_long": mean_depth[("long", name)],
                "genomad_plasmid": name in genomad_plasmids,
                "genomad_viruses_or_proviruses": provirus_count.get(name, 0),
            })
    return pd.DataFrame(rows), pd.DataFrame(hist_rows)


def table_plasmids(samples, root):
    frames = []
    for s in samples:
        summary = read_tsv(root / s / "plasmids/plassembler_summary.tsv")
        if not len(summary):
            continue
        summary = summary[summary["contig"].astype(str) != "chromosome"].copy()
        # Keep circular sequences only. Plassembler also returns linear,
        # low-copy sequences with no PLSDB match; these come and go between
        # repeat runs of the same data, so they are not counted as plasmids.
        if "circularity" in summary.columns:
            summary = summary[summary["circularity"].astype(str) == "circular"].copy()
        keep = ["contig", "length", "mean_depth_short", "mean_depth_long",
                "plasmid_copy_number_short", "plasmid_copy_number_long", "circularity",
                "PLSDB_hit", "NUCCORE_ACC", "mash_distance", "NUCCORE_Description"]
        summary = summary[[c for c in keep if c in summary.columns]]
        summary.insert(0, "sample", s)
        frames.append(summary)
    return pd.concat(frames, ignore_index=True) if frames else pd.DataFrame(columns=["sample", "contig", "length"])


def table_amr(samples, root):
    frames = []
    for s in samples:
        for level in ["assembly_level", "plasmid_level"]:
            folder = root / s / "amr" / level
            for path in sorted(folder.glob("abricate_*.tsv")):
                if "summary" in path.name:
                    continue
                hits = read_tsv(path)
                if not len(hits):
                    continue
                hits = hits.rename(columns={"#FILE": "file", "SEQUENCE": "sequence", "START": "start",
                                            "END": "end", "GENE": "gene", "%COVERAGE": "coverage_percent",
                                            "%IDENTITY": "identity_percent", "DATABASE": "database",
                                            "ACCESSION": "accession", "PRODUCT": "product",
                                            "RESISTANCE": "resistance"})
                hits = hits[["sequence", "start", "end", "gene", "coverage_percent", "identity_percent",
                             "database", "accession", "product", "resistance"]]
                hits.insert(0, "searched", "hybrid assembly" if level == "assembly_level" else "plasmids")
                hits.insert(0, "sample", s)
                frames.append(hits)
    columns = ["sample", "searched", "sequence", "start", "end", "gene", "coverage_percent",
               "identity_percent", "database", "accession", "product", "resistance"]
    return pd.concat(frames, ignore_index=True) if frames else pd.DataFrame(columns=columns)


def table_mobile_elements(samples, root):
    rows = []
    for s in samples:
        for level, label, pattern in [("assembly_level", "hybrid assembly", "assembly_level/*_summary"),
                                      ("plasmid_level", "plasmids", "plasmid_level/*/*_summary")]:
            for folder in sorted((root / s / "prophage").glob(pattern)):
                for kind in ["virus", "plasmid"]:
                    for path in folder.glob(f"*_{kind}_summary.tsv"):
                        table = read_tsv(path)
                        for _, row in table.iterrows():
                            rows.append({
                                "sample": s, "searched": label, "call": kind,
                                "sequence": row["seq_name"], "length_bp": row["length"],
                                "topology": row["topology"], "genes": row["n_genes"],
                                "score": row[f"{kind}_score"], "hallmark_genes": row["n_hallmarks"],
                                "taxonomy": row.get("taxonomy", ""),
                                "conjugation_genes": row.get("conjugation_genes", ""),
                                "amr_genes": row.get("amr_genes", ""),
                            })
    columns = ["sample", "searched", "call", "sequence", "length_bp", "topology", "genes", "score",
               "hallmark_genes", "taxonomy", "conjugation_genes", "amr_genes"]
    return pd.DataFrame(rows, columns=columns)


# ----------------------------------------------------------------------------
# Figures. Each one writes its source data first and draws from that table.
# ----------------------------------------------------------------------------
def figure1(reads, dest):
    """Read processing."""
    long = []
    for _, r in reads.iterrows():
        long += [
            {"sample": r["sample"], "panel": "a", "reads": "short", "stage": "Raw", "value": r["short_bases_raw"] / 1e6, "unit": "Mb"},
            {"sample": r["sample"], "panel": "a", "reads": "short", "stage": "Trimmed", "value": r["short_bases_trimmed"] / 1e6, "unit": "Mb"},
        ]
        for panel, key, unit, scale in [("b", "reads", "reads", 1), ("c", "bases", "Mb", 1e6), ("d", "n50", "kb", 1e3)]:
            for stage, column in [("Raw", "raw"), ("Filtered", "filtered"), ("Corrected", "corrected")]:
                long.append({"sample": r["sample"], "panel": panel, "reads": "long", "stage": stage,
                             "value": r[f"long_{key}_{column}"] / scale, "unit": unit})
    src = write_table(pd.DataFrame(long), dest, "source_data", "Figure1_read_processing.tsv")

    samples = list(reads["sample"])
    fig, axes = plt.subplots(1, 4, figsize=(FULL_WIDTH, 55 * MM))
    panels = [("a", "Short-read bases (Mb)", ["Raw", "Trimmed"], [GREY, BLUE], "{:,.0f}"),
              ("b", "Long reads (thousands)", ["Raw", "Filtered", "Corrected"], [GREY, SKY, ORANGE], "{:,.1f}"),
              ("c", "Long-read bases (Mb)", ["Raw", "Filtered", "Corrected"], [GREY, SKY, ORANGE], "{:,.0f}"),
              ("d", "Long-read N50 (kb)", ["Raw", "Filtered", "Corrected"], [GREY, SKY, ORANGE], "{:,.1f}")]
    for ax, (letter, ylabel, stages, colors, fmt) in zip(axes, panels):
        data = src[src["panel"] == letter]
        width = 0.8 / len(stages)
        for i, (stage, color) in enumerate(zip(stages, colors)):
            values = [data[(data["sample"] == s) & (data["stage"] == stage)]["value"].iloc[0] for s in samples]
            if letter == "b":
                values = [v / 1e3 for v in values]
            bars = ax.bar(np.arange(len(samples)) + (i - (len(stages) - 1) / 2) * width, values,
                          width * 0.92, color=color, label=stage)
            label_bars(ax, bars, fmt, size=5)
        ax.set_xticks(np.arange(len(samples)), samples)
        ax.set_ylabel(ylabel)
        ax.margins(y=0.12)
        ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.14), ncol=len(stages),
                  handlelength=1, columnspacing=0.8, handletextpad=0.4)
        panel_letter(ax, letter)
    fig.tight_layout(w_pad=1.2)
    save(fig, dest, "Figure1_read_processing")


def figure2(assemblies, dest):
    """Three assembly strategies compared."""
    src = write_table(assemblies[["sample", "assembly", "contigs", "n50_bp", "largest_contig_bp",
                                  "total_length_bp", "checkm2_completeness", "checkm2_contamination",
                                  "busco_complete_single", "busco_complete_duplicated",
                                  "busco_fragmented", "busco_missing"]],
                      dest, "source_data", "Figure2_assembly_comparison.tsv")
    samples = list(dict.fromkeys(src["sample"]))
    labels = [KIND_LABEL[k] for k in KINDS]
    colors = [KIND_COLOR[k] for k in KINDS]
    x = np.arange(len(samples))
    width = 0.8 / 3

    def value(sample, assembly, column):
        return src[(src["sample"] == sample) & (src["assembly"] == assembly)][column].iloc[0]

    # two rows of three panels; the sixth cell is left empty and holds the two legends
    fig, grid = plt.subplots(2, 3, figsize=(FULL_WIDTH, 105 * MM))
    axes = grid.ravel()
    axes[5].axis("off")
    simple = [("a", "contigs", "Contigs", 1, "{:,.0f}", True),
              ("b", "n50_bp", "N50 (Mb)", 1e6, "{:.2f}", False),
              ("c", "checkm2_completeness", "Completeness (%)\nCheckM2 general model", 1, "{:.1f}", False),
              ("d", "checkm2_contamination", "Contamination (%)", 1, "{:.2f}", False)]
    for ax, (letter, column, ylabel, scale, fmt, log) in zip(axes, simple):
        for i, (label, color) in enumerate(zip(labels, colors)):
            values = [value(s, label, column) / scale for s in samples]
            bars = ax.bar(x + (i - 1) * width, values, width * 0.92, color=color, label=label)
            label_bars(ax, bars, fmt, size=4.5)
        if log:
            ax.set_yscale("log")
            ax.set_ylim(1, src[column].max() * 3)
        else:
            ax.margins(y=0.12)
        ax.set_xticks(x, samples)
        ax.set_ylabel(ylabel)
        panel_letter(ax, letter)
    handles, names = axes[0].get_legend_handles_labels()
    first_legend = axes[5].legend(handles, names, title="Assembly (panels a–d)", loc="upper left",
                                  bbox_to_anchor=(0.05, 0.95), handlelength=1, alignment="left")
    axes[5].add_artist(first_legend)

    # e: BUSCO as stacked bars, one bar per assembly
    ax = axes[4]
    parts = [("busco_complete_single", "Complete, single", GREEN), ("busco_complete_duplicated", "Complete, duplicated", SKY),
             ("busco_fragmented", "Fragmented", YELLOW), ("busco_missing", "Missing", ORANGE)]
    positions, ticks = [], []
    for si, s in enumerate(samples):
        for ki, label in enumerate(labels):
            positions.append((si * 3.6 + ki, s, label))
            ticks.append(label.replace("-only", ""))
    bottom = np.zeros(len(positions))
    for column, name, color in parts:
        values = np.array([value(s, label, column) for _, s, label in positions])
        ax.bar([p for p, _, _ in positions], values, 0.85, bottom=bottom, color=color, label=name)
        bottom += values
    ax.set_xticks([p for p, _, _ in positions], ticks, rotation=45, ha="right", rotation_mode="anchor")
    for si, s in enumerate(samples):
        ax.text(si * 3.6 + 1, 102, s, ha="center", va="bottom", fontsize=6)
    ax.set_ylim(0, 100)
    ax.set_ylabel("BUSCO genes (%)")
    handles, names = ax.get_legend_handles_labels()
    axes[5].legend(handles, names, title="BUSCO genes (panel e)", loc="upper left",
                   bbox_to_anchor=(0.05, 0.50), handlelength=1, alignment="left")
    panel_letter(ax, "e")
    fig.tight_layout(w_pad=1.5, h_pad=2.0)
    save(fig, dest, "Figure2_assembly_comparison")


def figure3(contigs, hist, dest):
    """Hybrid assembly contig by contig, and read depth."""
    write_table(contigs, dest, "source_data", "Figure3_hybrid_contigs.tsv")
    write_table(hist, dest, "source_data", "Figure3_depth_histograms.tsv")
    samples = list(dict.fromkeys(contigs["sample"]))
    fig, axes = plt.subplots(len(samples), 2, figsize=(FULL_WIDTH, 62 * MM * len(samples)), squeeze=False)
    letters = iter("abcdefgh")
    for row, s in enumerate(samples):
        # left: contig length against short-read depth
        ax = axes[row][0]
        data = contigs[contigs["sample"] == s]
        chromosome_depth = data.sort_values("length_bp").iloc[-1]["mean_depth_short"]
        for circular, plasmid, marker, color, label in [
                (False, False, "o", GREY, "Linear contig"),
                (True, False, "o", BLUE, "Circular contig"),
                (True, True, "D", ORANGE, "Circular, plasmid (geNomad)"),
                (False, True, "D", PURPLE, "Linear, plasmid (geNomad)")]:
            part = data[(data["circular"] == circular) & (data["genomad_plasmid"] == plasmid)]
            if len(part):
                ax.scatter(part["length_bp"], part["mean_depth_short"], s=16, marker=marker,
                           color=color, edgecolor="black", linewidth=0.3, label=label, zorder=3)
        ax.axhline(chromosome_depth, color=GREY, linestyle="--", linewidth=0.5, zorder=1)
        ax.text(0.55, chromosome_depth * 0.97, "chromosome depth", transform=ax.get_yaxis_transform(),
                ha="center", va="top", fontsize=5, color="#555555")
        for _, c in data.iterrows():
            # odd contig numbers are labelled above the point, even ones below, so that
            # neighbouring points do not write over each other
            above = int(c["contig"]) % 2 == 1
            ax.annotate(str(c["contig"]), (c["length_bp"], c["mean_depth_short"]),
                        xytext=(3, 3 if above else -7), textcoords="offset points", fontsize=5)
        ax.set_xscale("log")
        ax.set_yscale("log")
        ax.set_xlabel("Contig length (bp)")
        ax.set_ylabel("Mean short-read depth (×)")
        ax.set_title(f"{s}: contigs of the hybrid assembly", loc="left")
        ax.legend(loc="upper right", handletextpad=0.2)
        ax.margins(0.12)
        # at least one full decade on the depth axis, so the ticks are plain powers of ten
        ax.set_ylim(min(data["mean_depth_short"].min() / 2, 10), data["mean_depth_short"].max() * 3)
        panel_letter(ax, next(letters))

        # right: distribution of depth over all positions
        ax = axes[row][1]
        for tech, color, label in [("short", BLUE, "Short reads"), ("long", ORANGE, "Long reads")]:
            part = hist[(hist["sample"] == s) & (hist["reads"] == tech)]
            centre = np.sqrt(part["depth_from"] * part["depth_to"])
            ax.step(centre, part["fraction"] * 100, where="mid", color=color, label=label)
            ax.fill_between(centre, part["fraction"] * 100, step="mid", color=color, alpha=0.15)
        ax.set_xscale("log")
        ax.set_xlim(1, 5000)
        ax.set_ylim(bottom=0)
        ax.set_xlabel("Read depth (×)")
        ax.set_ylabel("Positions of the assembly (%)")
        ax.set_title(f"{s}: read depth on the hybrid assembly", loc="left")
        ax.legend(loc="upper right")
        panel_letter(ax, next(letters))
    fig.tight_layout(h_pad=1.5, w_pad=1.5)
    save(fig, dest, "Figure3_hybrid_assembly_depth")


def figure4(plasmids, amr, mobile, samples, dest):
    """Plasmids, resistance genes, prophages."""
    fig, axes = plt.subplots(1, 3, figsize=(FULL_WIDTH, 70 * MM), gridspec_kw={"width_ratios": [1.15, 1.25, 0.9]})

    # a: circular plasmids found by Plassembler - length, with copy number written on the bar
    ax = axes[0]
    src_a = plasmids.copy()
    if len(src_a):
        src_a["label"] = src_a["sample"] + " · " + src_a["contig"].astype(str)
        src_a["order"] = src_a["sample"].map({s: i for i, s in enumerate(samples)})
        src_a = src_a.sort_values(["order", "length"], ascending=[True, False]).drop(columns="order").reset_index(drop=True)
    write_table(src_a, dest, "source_data", "Figure4a_plasmids.tsv")
    if len(src_a):
        ax.barh(np.arange(len(src_a)), src_a["length"] / 1e3, color=ORANGE)
        for i, (_, p) in enumerate(src_a.iterrows()):
            copy = p.get("plasmid_copy_number_short")
            text = f"{p['length'] / 1e3:,.1f} kb"
            if pd.notna(copy) and np.isfinite(copy):
                text += f", {copy:.1f} copies"
            ax.text(p["length"] / 1e3, i, " " + text, va="center", fontsize=5)
        ax.set_yticks(np.arange(len(src_a)), src_a["label"])
        ax.invert_yaxis()
        ax.set_xscale("log")
        ax.set_xlim(1, src_a["length"].max() / 1e3 * 25)
    else:
        ax.text(0.5, 0.5, "No plasmids found", transform=ax.transAxes, ha="center", va="center")
        ax.set_yticks([])
    ax.set_xlabel("Plasmid length (kb)")
    ax.set_title("Circular plasmids (Plassembler)", loc="left")
    panel_letter(ax, "a")

    # b: resistance genes - which gene in which sample, and where it sits
    ax = axes[1]
    ncbi = amr[(amr["database"] == "ncbi")].copy() if len(amr) else amr
    rows = []
    if len(ncbi):
        on_plasmid = ncbi[ncbi["searched"] == "plasmids"].groupby(["sample", "gene"]).size()
        in_assembly = ncbi[ncbi["searched"] == "hybrid assembly"].groupby(["sample", "gene"]).size()
        for (s, gene), copies in in_assembly.items():
            plasmid_copies = int(on_plasmid.get((s, gene), 0))
            rows.append({"sample": s, "gene": gene, "copies_in_hybrid_assembly": int(copies),
                         "copies_on_plasmids": plasmid_copies,
                         "resistance": "; ".join(sorted(set(
                             ncbi[(ncbi["sample"] == s) & (ncbi["gene"] == gene)]["resistance"].astype(str))))})
    src_b = write_table(pd.DataFrame(rows, columns=["sample", "gene", "copies_in_hybrid_assembly",
                                                    "copies_on_plasmids", "resistance"]),
                        dest, "source_data", "Figure4b_resistance_genes.tsv")
    if len(src_b):
        genes = sorted(src_b["gene"].unique())
        for _, r in src_b.iterrows():
            on_plasmid = r["copies_on_plasmids"] > 0
            ax.scatter(samples.index(r["sample"]), genes.index(r["gene"]), s=60,
                       color=ORANGE if on_plasmid else BLUE, edgecolor="black", linewidth=0.3, zorder=3)
            ax.text(samples.index(r["sample"]), genes.index(r["gene"]), str(r["copies_in_hybrid_assembly"]),
                    ha="center", va="center", fontsize=5, color="white", fontweight="bold", zorder=4)
        ax.set_yticks(np.arange(len(genes)), genes, fontstyle="italic")
        ax.set_ylim(-0.6, len(genes) - 0.4)
        ax.invert_yaxis()
        ax.scatter([], [], s=30, color=BLUE, edgecolor="black", linewidth=0.3, label="Chromosome only")
        ax.scatter([], [], s=30, color=ORANGE, edgecolor="black", linewidth=0.3, label="Also on a plasmid")
        ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.12), ncol=2, handletextpad=0.2, columnspacing=0.8)
    else:
        ax.text(0.5, 0.5, "No resistance genes found", transform=ax.transAxes, ha="center", va="center")
        ax.set_yticks([])
    ax.set_xticks(np.arange(len(samples)), samples)
    ax.set_xlim(-0.6, len(samples) - 0.4)
    ax.grid(axis="y", linewidth=0.3, color="#dddddd", zorder=0)
    ax.set_title("Resistance genes (NCBI database)", loc="left")
    panel_letter(ax, "b")

    # c: geNomad calls on the hybrid assembly
    ax = axes[2]
    assembly_calls = mobile[mobile["searched"] == "hybrid assembly"] if len(mobile) else mobile
    rows = []
    for s in samples:
        part = assembly_calls[assembly_calls["sample"] == s] if len(assembly_calls) else assembly_calls
        virus = part[part["call"] == "virus"] if len(part) else part
        proviruses = int(virus["topology"].astype(str).eq("Provirus").sum()) if len(virus) else 0
        rows.append({"sample": s, "proviruses": proviruses,
                     "other_virus_sequences": (len(virus) - proviruses) if len(virus) else 0,
                     "plasmid_sequences": int((part["call"] == "plasmid").sum()) if len(part) else 0})
    src_c = write_table(pd.DataFrame(rows), dest, "source_data", "Figure4c_mobile_elements.tsv")
    x = np.arange(len(samples))
    for i, (column, label, color) in enumerate([("proviruses", "Prophages", PURPLE),
                                                ("other_virus_sequences", "Other virus sequences", SKY),
                                                ("plasmid_sequences", "Plasmid sequences", ORANGE)]):
        bars = ax.bar(x + (i - 1) * 0.27, src_c[column], 0.25, color=color, label=label)
        label_bars(ax, bars, "{:.0f}", size=5)
    ax.set_xticks(x, samples)
    ax.set_ylabel("Sequences in the hybrid assembly")
    ax.yaxis.set_major_locator(matplotlib.ticker.MaxNLocator(integer=True))
    ax.margins(y=0.15)
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.12), ncol=1, handlelength=1)
    ax.set_title("Mobile elements (geNomad)", loc="left")
    panel_letter(ax, "c")

    fig.tight_layout(w_pad=1.2)
    save(fig, dest, "Figure4_plasmids_resistance_prophages")


# ----------------------------------------------------------------------------
def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--pipeline-outdir", required=True, help="outdir of the Nextflow run (one folder per sample)")
    parser.add_argument("--dest", required=True, help="where to write tables/, figures/ and source_data/")
    parser.add_argument("--samples", nargs="*", help="samples to include, in this order (default: all, sorted)")
    args = parser.parse_args()

    root, dest = Path(args.pipeline_outdir), Path(args.dest)
    samples = args.samples or sorted(p.name for p in root.iterdir() if (p / "assembly/03_hybrid/assembly.fasta").exists())
    if not samples:
        raise SystemExit(f"No finished samples found in {root}")
    print(f"Samples: {', '.join(samples)}")

    print("Tables")
    reads = write_table(table_read_processing(samples, root), dest, "tables", "read_processing.tsv")
    assemblies = write_table(table_assemblies(samples, root), dest, "tables", "assemblies.tsv")
    contigs, hist = table_hybrid_contigs(samples, root)
    write_table(contigs, dest, "tables", "hybrid_assembly_contigs.tsv")
    plasmids = write_table(table_plasmids(samples, root), dest, "tables", "plasmids.tsv")
    amr = write_table(table_amr(samples, root), dest, "tables", "resistance_and_virulence_genes.tsv")
    mobile = write_table(table_mobile_elements(samples, root), dest, "tables", "mobile_elements.tsv")

    print("Figures")
    figure1(reads, dest)
    figure2(assemblies, dest)
    figure3(contigs, hist, dest)
    figure4(plasmids, amr, mobile, samples, dest)
    print("Done.")


if __name__ == "__main__":
    main()
