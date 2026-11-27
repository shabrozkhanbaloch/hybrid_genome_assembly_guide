#!/bin/bash
set -euo pipefail
shopt -s nullglob

eval "$(conda shell.bash hook)"

# =====================================================================
# Read processing — Tufail et al. 2026 (AEM, 10.1128/aem.01306-26)
#
# Short reads : fastp   -q 30 --dedup
# Long reads  : Filtlong --min_length 1000 --keep_percent 90
#               Canu     maxInputCoverage=100 stopAfter=trimming
#
# NOTE ON OUTPUTS — two long-read files are produced on purpose:
#   *_long.fastq.gz           Filtlong-filtered FASTQ.
#                             Used by Plassembler (07) and coverage (05a),
#                             which need real FASTQ with quality scores.
#   *_long_corrected.fasta.gz Canu error-corrected/trimmed reads.
#                             Used ONLY by the assembler (04).
# =====================================================================

RAW=${1:-}
RESULTS=${2:-}

if [[ -z "$RAW" || -z "$RESULTS" ]]; then
  echo "Usage: 03_process_reads.sh <RAW_DIR> <RESULTS_DIR>"
  exit 1
fi

RAW_SHORT="$RAW/short_reads"
RAW_LONG="$RAW/long_reads"

PROC_SHORT="$RESULTS/processed_reads/short_reads"
PROC_LONG="$RESULTS/processed_reads/long_reads"
CANU_WORK="$RESULTS/processed_reads/canu"

QC_SHORT="$RESULTS/qc_after/short_reads"
QC_LONG="$RESULTS/qc_after/long_reads"

mkdir -p "$PROC_SHORT" "$PROC_LONG" "$CANU_WORK" "$QC_SHORT" "$QC_LONG"

THREADS=${THREADS:-14}

# ---------------------------------------------------------------------
# Expected genome size for Canu (NOT optional — Canu needs an estimate).
#
# The paper assembled each isolate twice: first provisionally with
# genomeSize=5m, then again with genomeSize set to the size of the
# closest GTDB-Tk reference genome. Set GENOME_SIZE accordingly, e.g.
#
#   Bacteroides fragilis        ~5.3m
#   Bacteroides xylanisolvens   ~6.1m
#   Bacteroides ovatus          ~6.6m
#   Bacteroides caecimuris      ~4.8m
#   Bacteroides muris           ~4.5m
#   Phocaeicola sartorii        ~5.4m
#
#   GENOME_SIZE=6.1m bash 03_process_reads.sh <RAW> <RESULTS>
# ---------------------------------------------------------------------
GENOME_SIZE=${GENOME_SIZE:-5m}

############################
# Detect sample name
############################
cd "$RAW_SHORT"
R1_FILES=(*_1.fastq.gz)

if [[ ${#R1_FILES[@]} -ne 1 ]]; then
  echo "❌ ERROR: Expected exactly ONE short-read sample"
  exit 1
fi

SAMPLE_NAME="${R1_FILES[0]%%_1.fastq.gz}"

echo "=========================================="
echo " Sample      : $SAMPLE_NAME"
echo " Threads     : $THREADS"
echo " Genome size : $GENOME_SIZE  (Canu estimate)"
echo "=========================================="

############################
# Short reads (fastp)
############################
echo
echo "[1/4] fastp — trimming + deduplication (-q 30 --dedup)"

conda activate 01_short_read_qc

fastp \
  -i "$RAW_SHORT/${SAMPLE_NAME}_1.fastq.gz" \
  -I "$RAW_SHORT/${SAMPLE_NAME}_2.fastq.gz" \
  -o "$PROC_SHORT/${SAMPLE_NAME}_1.fastq.gz" \
  -O "$PROC_SHORT/${SAMPLE_NAME}_2.fastq.gz" \
  -q 30 \
  --dedup \
  -w "$THREADS" \
  -h "$QC_SHORT/fastp_report.html" \
  -j "$QC_SHORT/fastp_report.json"

############################
# Long reads (Filtlong)
############################
cd "$RAW_LONG"
LONG_FILES=(*.fastq.gz)

if [[ ${#LONG_FILES[@]} -ne 1 ]]; then
  echo "❌ ERROR: Expected exactly ONE long-read FASTQ file"
  exit 1
fi

RAW_LONG_FQ="$RAW_LONG/${LONG_FILES[0]}"
FILTERED_FQ="$PROC_LONG/${SAMPLE_NAME}_long.fastq.gz"

echo
echo "[2/4] Filtlong — discard reads <1000 bp and worst 10%"

conda activate 03c_long_read_filtlong

filtlong \
  --min_length 1000 \
  --keep_percent 90 \
  "$RAW_LONG_FQ" \
  | gzip > "$FILTERED_FQ"

if [[ ! -s "$FILTERED_FQ" ]]; then
  echo "❌ ERROR: Filtlong produced an empty file"
  exit 1
fi

############################
# QC after filtering (NanoPlot)
############################
echo
echo "[3/4] NanoPlot — QC of filtered long reads"

# Run on the Filtlong output, not the Canu output: Canu with
# stopAfter=trimming emits FASTA, so per-base quality is unavailable
# downstream (the paper notes this same limitation).
conda activate 03a_long_read_nanoplot

NanoPlot \
  --fastq "$FILTERED_FQ" \
  --outdir "$QC_LONG" \
  --threads "$THREADS"

############################
# Long-read error correction (Canu)
############################
echo
echo "[4/4] Canu — error correction + trimming (genomeSize=$GENOME_SIZE)"

conda activate 03d_long_read_canu

# Fail fast on Canu 1.x: it has no maxInputCoverage and wants
# -nanopore-raw, so the command below would error out mid-run.
CANU_VER=$(canu -version 2>&1 | head -1 | grep -oE '[0-9]+\.[0-9]+' | head -1)
if [[ -z "$CANU_VER" || "${CANU_VER%%.*}" -lt 2 ]]; then
  echo "❌ ERROR: Canu ${CANU_VER:-unknown} detected; this script needs Canu >= 2.0"
  echo "   (the paper used v2.2). Reinstall with a pinned version:"
  echo "     conda create -n 03d_long_read_canu -c conda-forge -c bioconda canu=2.2 -y"
  exit 1
fi
echo "      Canu version: $CANU_VER"

CANU_OUT="$CANU_WORK/$SAMPLE_NAME"
rm -rf "$CANU_OUT"

canu \
  -p "$SAMPLE_NAME" \
  -d "$CANU_OUT" \
  genomeSize="$GENOME_SIZE" \
  maxInputCoverage=100 \
  stopAfter=trimming \
  useGrid=false \
  maxThreads="$THREADS" \
  -nanopore "$FILTERED_FQ"

# Canu names its trimmed output <prefix>.trimmedReads.fasta.gz, but the
# extension has moved between releases — glob for whatever it wrote.
# The '?' keeps these real globs, so nullglob can drop the misses.
CORRECTED=("$CANU_OUT/${SAMPLE_NAME}".trimmedReads.fast?.gz)

if [[ ${#CORRECTED[@]} -eq 0 ]]; then
  CORRECTED=("$CANU_OUT/${SAMPLE_NAME}".correctedReads.fast?.gz)
fi

if [[ ${#CORRECTED[@]} -eq 0 ]]; then
  echo "❌ ERROR: Canu produced no trimmed reads in $CANU_OUT"
  echo "   Most common cause: long-read coverage too low for genomeSize=$GENOME_SIZE."
  echo "   Check $CANU_OUT/canu.out, then re-run with a corrected GENOME_SIZE."
  exit 1
fi

# Keep whichever extension Canu used so downstream tools read it correctly.
case "${CORRECTED[0]}" in
  *.fasta.gz) CORR_EXT="fasta.gz" ;;
  *)          CORR_EXT="fastq.gz" ;;
esac

CORRECTED_OUT="$PROC_LONG/${SAMPLE_NAME}_long_corrected.${CORR_EXT}"
rm -f "$PROC_LONG/${SAMPLE_NAME}_long_corrected".fast?.gz
cp "${CORRECTED[0]}" "$CORRECTED_OUT"

############################
# Summary
############################
count_reads() {
  if [[ "$1" == *.fasta.gz ]]; then
    zcat "$1" | grep -c '^>' || true
  else
    echo $(( $(zcat "$1" | wc -l) / 4 ))
  fi
}

raw_n=$(count_reads "$RAW_LONG_FQ")
flt_n=$(count_reads "$FILTERED_FQ")
cor_n=$(count_reads "$CORRECTED_OUT")

echo
echo "✅ Read processing complete."
echo "------------------------------------------"
echo " Long reads raw        : $raw_n"
echo " After Filtlong        : $flt_n"
echo " After Canu correction : $cor_n"
echo "------------------------------------------"
echo " Short reads     : $PROC_SHORT"
echo " Long (filtered) : $FILTERED_FQ"
echo " Long (corrected): $CORRECTED_OUT"
