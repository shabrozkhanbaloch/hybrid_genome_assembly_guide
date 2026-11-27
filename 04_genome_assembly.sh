#!/bin/bash
set -euo pipefail
shopt -s nullglob

eval "$(conda shell.bash hook)"

# =====================================================================
# Genome assembly — Tufail et al. 2026 (AEM, 10.1128/aem.01306-26)
#
# Hybrid assembly uses the CANU-CORRECTED long reads and
# --min_fasta_length 1000 --mode normal, per the paper's Methods.
#
# Racon polishing is deliberately NOT applied: the paper tested it and
# found completeness dropped to 60-80% with contamination up to +5%,
# so it was dropped from the final workflow.
#
# The short-only and long-only assemblies are kept for the Fig. 2 style
# comparison; only 03_hybrid is the publication assembly.
# =====================================================================

RESULTS=${1:-}

if [[ -z "$RESULTS" ]]; then
  echo "Usage: 04_genome_assembly.sh <RESULTS_DIR>"
  exit 1
fi

SHORT_PROC="$RESULTS/processed_reads/short_reads"
LONG_PROC="$RESULTS/processed_reads/long_reads"
ASM_OUT="$RESULTS/assembly"

THREADS=${THREADS:-14}

mkdir -p \
  "$ASM_OUT/01_short_only" \
  "$ASM_OUT/02_long_only" \
  "$ASM_OUT/03_hybrid"

############################
# Detect sample name
############################
cd "$SHORT_PROC"
R1_FILES=(*_1.fastq.gz)

if [[ ${#R1_FILES[@]} -ne 1 ]]; then
  echo "❌ ERROR: Expected exactly ONE processed short-read sample"
  exit 1
fi

SAMPLE_NAME="${R1_FILES[0]%%_1.fastq.gz}"

R1="$SHORT_PROC/${SAMPLE_NAME}_1.fastq.gz"
R2="$SHORT_PROC/${SAMPLE_NAME}_2.fastq.gz"

# Filtlong-filtered FASTQ (fallback) and Canu-corrected reads (preferred)
LONG_FILTERED="$LONG_PROC/${SAMPLE_NAME}_long.fastq.gz"
CORR_FILES=("$LONG_PROC/${SAMPLE_NAME}_long_corrected".fast?.gz)

if [[ ${#CORR_FILES[@]} -gt 0 ]]; then
  LONG="${CORR_FILES[0]}"
  LONG_KIND="Canu-corrected"
elif [[ -f "$LONG_FILTERED" ]]; then
  LONG="$LONG_FILTERED"
  LONG_KIND="Filtlong-only (⚠️  NOT the published method)"
  echo "⚠️  WARNING: no Canu-corrected reads found in $LONG_PROC"
  echo "⚠️  Falling back to Filtlong output. Re-run 03_process_reads.sh"
  echo "⚠️  to reproduce the paper's Canu + Unicycler workflow."
else
  LONG=""
  LONG_KIND="none"
fi

echo "=========================================="
echo " Sample     : $SAMPLE_NAME"
echo " Threads    : $THREADS"
echo " Long reads : $LONG_KIND"
[[ -n "$LONG" ]] && echo "              $LONG"
echo "=========================================="

############################
# Activate Unicycler
############################
conda activate 04_unicycler

############################
# Short-read only assembly
############################
echo
echo "[1/3] Unicycler — short reads only"

unicycler \
  -1 "$R1" \
  -2 "$R2" \
  -o "$ASM_OUT/01_short_only" \
  -t "$THREADS" \
  --min_fasta_length 1000

############################
# Long-read only assembly
############################
echo
if [[ -n "$LONG" ]]; then
  echo "[2/3] Unicycler — long reads only"
  unicycler \
    -l "$LONG" \
    -o "$ASM_OUT/02_long_only" \
    -t "$THREADS" \
    --min_fasta_length 1000
else
  echo "[2/3] ⚠️ Long reads not found — skipping long-only assembly"
fi

############################
# Hybrid assembly (publication assembly)
############################
echo
if [[ -n "$LONG" ]]; then
  echo "[3/3] Unicycler — HYBRID (short + long)"
  unicycler \
    -1 "$R1" \
    -2 "$R2" \
    -l "$LONG" \
    -o "$ASM_OUT/03_hybrid" \
    -t "$THREADS" \
    --mode normal \
    --min_fasta_length 1000 \
    --verbosity 2
else
  echo "[3/3] ⚠️ Long reads not found — skipping hybrid assembly"
fi

echo
echo "✅ Genome assembly complete."
echo " Sample  : $SAMPLE_NAME"
echo " Results : $ASM_OUT"
echo " Inspect $ASM_OUT/03_hybrid/assembly.gfa in Bandage to check circularity."
