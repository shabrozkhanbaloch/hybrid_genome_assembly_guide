#!/bin/bash
# Compare two pipeline runs of the SAME sample.
#   usage: compare_runs.sh <OLD_PROJECT_DIR> <NEW_PROJECT_DIR>
set -uo pipefail
shopt -s nullglob

OLD=${1:?usage: compare_runs.sh <OLD_PROJECT> <NEW_PROJECT>}
NEW=${2:?usage: compare_runs.sh <OLD_PROJECT> <NEW_PROJECT>}

# --- helpers ---------------------------------------------------------
quast_val() {  # $1=results dir  $2=column name
  local r
  r=$(find "$1/quality/quast/03_hybrid" -name transposed_report.tsv 2>/dev/null | head -1)
  [[ -z "$r" ]] && { echo "-"; return; }
  awk -F'\t' -v want="$2" '
    NR==1 { for (i=1;i<=NF;i++) if ($i==want) c=i }
    NR==2 { print (c ? $c : "-") }' "$r"
}

checkm2_val() {  # $1=results dir  $2=column name
  local r
  r=$(find "$1/quality/checkm2" -name quality_report.tsv -path "*hybrid*" 2>/dev/null | head -1)
  [[ -z "$r" ]] && { echo "-"; return; }
  awk -F'\t' -v want="$2" '
    NR==1 { for (i=1;i<=NF;i++) if ($i==want) c=i }
    NR==2 { print (c ? $c : "-") }' "$r"
}

contig_count() {
  local f="$1/assembly/03_hybrid/assembly.fasta"
  [[ -f "$f" ]] && grep -c '^>' "$f" || echo "-"
}

readcount() {  # handles fasta.gz and fastq.gz
  local f=$1
  [[ -f "$f" ]] || { echo "-"; return; }
  if [[ "$f" == *.fasta.gz ]]; then zcat "$f" | grep -c '^>'
  else echo $(( $(zcat "$f" | wc -l) / 4 )); fi
}

row() { printf '| %-26s | %18s | %18s |\n' "$1" "$2" "$3"; }

OR="$OLD/results"; NR_="$NEW/results"

echo
echo "OLD: $OLD"
echo "NEW: $NEW"
echo
printf '| %-26s | %18s | %18s |\n' "Metric" "OLD (pre-Canu)" "NEW (Canu)"
printf '|%s|%s|%s|\n' "----------------------------" "--------------------" "--------------------"

# read processing
for d in "$OR" "$NR_"; do :; done
o_lr=("$OR"/processed_reads/long_reads/*_long.fastq.gz)
n_lr=("$NR_"/processed_reads/long_reads/*_long.fastq.gz)
n_cr=("$NR_"/processed_reads/long_reads/*_long_corrected.fast?.gz)

row "long reads, filtered"  "$( [[ ${#o_lr[@]} -gt 0 ]] && readcount "${o_lr[0]}" || echo - )" \
                            "$( [[ ${#n_lr[@]} -gt 0 ]] && readcount "${n_lr[0]}" || echo - )"
row "long reads, corrected" "n/a" \
                            "$( [[ ${#n_cr[@]} -gt 0 ]] && readcount "${n_cr[0]}" || echo - )"

# assembly
row "contigs (fasta)"   "$(contig_count "$OR")"                  "$(contig_count "$NR_")"
row "contigs (QUAST)"   "$(quast_val "$OR" '# contigs')"         "$(quast_val "$NR_" '# contigs')"
row "N50"               "$(quast_val "$OR" 'N50')"               "$(quast_val "$NR_" 'N50')"
row "largest contig"    "$(quast_val "$OR" 'Largest contig')"    "$(quast_val "$NR_" 'Largest contig')"
row "total length"      "$(quast_val "$OR" 'Total length')"      "$(quast_val "$NR_" 'Total length')"
row "misassemblies"     "$(quast_val "$OR" '# misassemblies')"   "$(quast_val "$NR_" '# misassemblies')"

# quality
row "completeness (gen)" "$(checkm2_val "$OR" 'Completeness_General')" "$(checkm2_val "$NR_" 'Completeness_General')"
row "completeness (spec)" "$(checkm2_val "$OR" 'Completeness_Specific')" "$(checkm2_val "$NR_" 'Completeness_Specific')"
row "contamination"     "$(checkm2_val "$OR" 'Contamination')"   "$(checkm2_val "$NR_" 'Contamination')"
echo
