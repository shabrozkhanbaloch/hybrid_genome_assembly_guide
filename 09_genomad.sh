#!/bin/bash
set -euo pipefail
shopt -s nullglob

eval "$(conda shell.bash hook)"
conda activate 08_genomad

# ===============================
# INPUT ARGUMENT
# ===============================
RESULTS=${1:-}

if [[ -z "$RESULTS" ]]; then
  echo "Usage: 09_genomad.sh <RESULTS_DIR>"
  exit 1
fi

ASM="$RESULTS/assembly/03_hybrid/assembly.fasta"
PLASM_DIR="$RESULTS/plasmids"
DB="/data/databases_important/genomad_db"
OUT="$RESULTS/prophage"

############################
# Sanity checks
############################
[[ -f "$ASM" ]] || { echo "❌ Assembly FASTA not found: $ASM"; exit 1; }
[[ -d "$DB" ]]  || { echo "❌ geNomad DB not found: $DB"; exit 1; }

# Plassembler writes an EMPTY plasmid FASTA when the sample has no plasmids.
# That is a valid result, not an error, so only non-empty files are used and
# the plasmid-level part is skipped when there are none.
PLASM_FILES=()
for f in "$PLASM_DIR"/*.fasta; do
  if [[ -s "$f" ]]; then PLASM_FILES+=("$f"); fi
done

if [[ ${#PLASM_FILES[@]} -lt 1 ]]; then
  echo "ℹ️  No plasmids in $PLASM_DIR — plasmid-level geNomad will be skipped"
fi

############################
# Safe output dirs
############################
mkdir -p "$OUT/assembly_level" "$OUT/plasmid_level"

############################
# Assembly-level geNomad
############################
genomad end-to-end \
  --cleanup \
  --splits 8 \
  "$ASM" \
  "$OUT/assembly_level" \
  "$DB" \
  --threads 14

############################
# Plasmid-level geNomad
############################
for fasta in "${PLASM_FILES[@]}"; do
  base=$(basename "$fasta" .fasta)

  genomad end-to-end \
    --cleanup \
    --splits 8 \
    "$fasta" \
    "$OUT/plasmid_level/$base" \
    "$DB" \
    --threads 14
done

rm -f "$OUT/plasmid_level/no_plasmids.txt"
if [[ ${#PLASM_FILES[@]} -lt 1 ]]; then
  # marker file: tells run_pipeline.sh this step is finished
  echo "Plassembler found no plasmids, so there was nothing to search." \
    > "$OUT/plasmid_level/no_plasmids.txt"
fi

echo "✅ geNomad completed successfully."
echo "Results:"
echo "  - $OUT/assembly_level"
echo "  - $OUT/plasmid_level"
