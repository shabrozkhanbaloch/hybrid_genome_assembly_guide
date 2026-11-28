# Results report

This report explains, in plain English, every figure and table produced by
the Nextflow version of this pipeline (`main.nf`) on two bacterial isolates.
Each figure section says what was measured, how to read the plot, and what
it shows for these two samples.

Everything here can be regenerated: the pipeline produces the per-sample
output, and one script turns that output into the tables and figures in this
folder (see [How to regenerate](#how-to-regenerate)).

## Contents of this folder

| Folder | What is in it |
|---|---|
| `figures/` | Four figures, each as a vector PDF and a 600 dpi PNG (183 mm wide, Arial, colour-blind-safe palette) |
| `tables/` | Six tab-separated tables with the full numbers |
| `source_data/` | One file per figure panel holding exactly the numbers that were plotted |

## Samples

| Sample | Organism | Short reads | Long reads | Genome size given to Canu | BioSample | BioProject |
|---|---|---|---|---|---|---|
| SRR8893090 | *Bacteroides fragilis* DCMSKEJBY0001B | SRR8893090 (Illumina MiSeq, paired) | SRR8893087 (Oxford Nanopore MinION) | 5.4 Mb | SAMN02730069 | PRJNA244942 |
| 241155E | *Bacteroides muris* 241155E (mouse caecum) | SRR38187868 (Illumina NovaSeq 6000, paired) | SRR38187858 (Oxford Nanopore GridION) | 4.4 Mb | SAMN57365447 | PRJNA1455430 |

The first sample is public data submitted by Odense University Hospital and
is not part of Tufail et al. 2026. The second is one isolate from the data
set of that paper. Organism names are those recorded in the SRA and in the
paper; this pipeline does not classify species itself.

Both samples went through the same steps with the same settings, which follow
the Methods of Tufail et al. 2026 (*Applied and Environmental Microbiology*,
doi 10.1128/aem.01306-26): fastp (`-q 30 --dedup`), Filtlong
(`--min_length 1000 --keep_percent 90`), Canu 2.2 read correction, Unicycler
0.5.1 (`--mode normal --min_fasta_length 1000`, no Racon polishing), then
CheckM2, QUAST, BUSCO, Prokka, Bakta, Plassembler, Abricate and geNomad.

---

## Figure 1 — Read processing

![Figure 1](figures/Figure1_read_processing.png)

**What it shows.** How much sequencing data each sample had before and after
cleaning.

- **a** Short-read data in megabases (Mb): raw, and after fastp trimming.
- **b** Number of long reads: raw, after Filtlong filtering, and after Canu
  correction.
- **c** The same three stages as total long-read bases (Mb).
- **d** Long-read N50 in kilobases. N50 is a "typical length": half of all
  bases sit in reads at least this long.

**How to read it.** Cleaning always removes data, so bars should go down in
a–c. That is intended: the reads that are removed are the short and
low-quality ones. In panel d the bars should go *up*, because removing short
reads makes the typical read longer.

**What it shows here.**

- fastp kept 89% and 88% of the short-read bases (471 → 421 Mb and
  823 → 722 Mb).
- SRR8893090 began with 34,258 long reads, but many were short: Filtlong
  dropped 45% of the reads and only 10% of the bases. 241155E had fewer but
  longer reads (15,963 reads, N50 22.0 kb against 12.1 kb).
- After Canu correction 16,887 reads (157 Mb) and 8,895 reads (123 Mb)
  remained. That is roughly 29× and 28× long-read coverage of each genome,
  which is enough for Unicycler to bridge repeats.
- Long-read N50 rose at each step in both samples (12.1 → 14.0 kb and
  22.0 → 23.8 kb).

Full numbers: `tables/read_processing.tsv`.

---

## Figure 2 — Three ways of assembling the same genome

![Figure 2](figures/Figure2_assembly_comparison.png)

**What it shows.** Each sample was assembled three times with Unicycler:
from short reads only, from long reads only, and from both together
(hybrid). The figure compares the three results.

- **a** Number of contigs (pieces). Fewer is better; a finished bacterial
  genome is one chromosome plus any plasmids. The axis is logarithmic.
- **b** Assembly N50 in Mb. Higher is better; it approaches the chromosome
  size when the chromosome is in one piece.
- **c** CheckM2 completeness: the percentage of expected genes that were
  found. Higher is better. CheckM2 has two prediction models; the general
  model is shown for every assembly so the bars are comparable (see the
  note under the table).
- **d** CheckM2 contamination: the percentage of genes found in extra
  copies that should not be there. Lower is better.
- **e** BUSCO: 124 genes that nearly all bacteria carry in a single copy,
  each scored as complete (single or duplicated), fragmented or missing.

**How to read it.** A good assembly is both *contiguous* (a, b) and
*accurate* (c, d, e). The two do not always go together, and that is the
point of this figure.

**What it shows here.**

| Sample | Assembly | Contigs | N50 (Mb) | Completeness (%) | Contamination (%) | BUSCO complete (%) |
|---|---|---|---|---|---|---|
| SRR8893090 | Short-only | 59 | 0.28 | 99.49 | 0.45 | 98.4 |
| SRR8893090 | Long-only | 11 | 1.52 | 44.32 | 2.17 | 21.0 |
| SRR8893090 | Hybrid | 10 | 5.23 | 99.36 | 0.45 | 98.4 |
| 241155E | Short-only | 68 | 0.17 | 99.13 | 0.32 | 98.4 |
| 241155E | Long-only | 2 | 4.46 | 88.48 | 4.43 | 79.0 |
| 241155E | Hybrid | 4 | 4.33 | 99.12 | 0.31 | 98.4 |

- **Short reads alone are accurate but fragmented.** Completeness is above
  99%, but the genome is in 59 and 68 pieces, because short reads cannot
  span repeats.
- **Long reads alone are contiguous but inaccurate.** With no polishing,
  the remaining Nanopore errors break genes: completeness falls to 44% and
  88%, and Bakta predicts 12,263 genes in the SRR8893090 long-only assembly
  against about 4,500 in the other two, a sign of genes split by errors.
  For 241155E the long-only assembly has the fewest contigs (2), yet it is
  the worst of the three on every accuracy measure.
- **The hybrid assembly has both.** The chromosome is essentially one
  contig (N50 5.23 Mb and 4.33 Mb) and accuracy matches the short-read
  assembly (completeness 99.4% and 99.1%, contamination below 0.5%).

**Note on CheckM2 completeness.** CheckM2 was run with `--allmodels`, which
reports a "general" and a "specific" estimate. This report uses the general
model throughout, as the bash version of the pipeline does. For the
short-only and hybrid assemblies CheckM2 itself would select the specific
model, which gives 100.0% (SRR8893090) and 99.99% (241155E) instead of
99.1–99.5%. For the long-only assemblies it selects the general model
(specific: 55.1% and 92.6%). The conclusion is the same with either model.
Both values and the selected model are in `tables/assemblies.tsv`.

Full numbers, including Bakta gene counts: `tables/assemblies.tsv`.

---

## Figure 3 — The hybrid assembly, contig by contig

![Figure 3](figures/Figure3_hybrid_assembly_depth.png)

**What it shows.** A closer look at the hybrid assembly of each sample.

- **a, c** Every contig as one point: its length (x) against its mean
  short-read depth (y), both logarithmic. Depth is the number of reads
  covering each base. The dashed line is the depth of the chromosome.
  Orange diamonds are contigs that Unicycler closed into a circle *and*
  geNomad classified as plasmid.
- **b, d** How read depth is distributed over all positions of the
  assembly, for short reads (blue) and long reads (orange).

**How to read it.** A contig that sits on the dashed line is present once
per cell, like the chromosome. A contig far above the line is present in
many copies per cell, which is typical for small plasmids. In b and d, one
narrow peak per technology means the genome is covered evenly; a second
peak far to the right comes from multi-copy plasmids.

**What it shows here.**

- **SRR8893090 (a, b).** Contig 1 (5,233,529 bp) is the chromosome at 72×
  short-read depth. Three circular contigs lie above the line: contig 2
  (78,085 bp, about 2.4 copies per chromosome), contig 5 (8,331 bp, about
  20 copies) and contig 6 (5,595 bp, about 22 copies). The other six
  contigs are linear, lie close to the chromosome line (50–88×) and add up
  to about 91 kb;
  they are most likely pieces of the chromosome that Unicycler could not
  place. Median depth is 72× (short reads) and 31× (long reads).
- **241155E (c, d).** Contig 1 (4,330,798 bp) is the chromosome at 161×.
  Contig 4 (9,126 bp) is circular, at about 3.5 copies, and called a
  plasmid. Contigs 2 and 3 (57.9 kb and 53.7 kb) are linear and at
  chromosome depth.
- Neither chromosome was closed into a circle by Unicycler. Both are a
  single contig holding 97% of the assembly, but they should be described
  as near-complete, not closed.

Full numbers: `tables/hybrid_assembly_contigs.tsv`.

---

## Figure 4 — Plasmids, resistance genes and prophages

![Figure 4](figures/Figure4_plasmids_resistance_prophages.png)

**What it shows.** The mobile and clinically relevant parts of each genome.

- **a** Circular plasmids rebuilt by Plassembler, a tool that assembles
  plasmids separately from the chromosome. Bar length is plasmid size
  (logarithmic); the text gives the size and the copy number estimated from
  short reads. Only circular sequences are shown and listed in
  `tables/plasmids.tsv`; linear sequences returned by Plassembler are left
  out because they are not repeatable (see "Can the results be reproduced?").
- **b** Antimicrobial resistance genes found by Abricate with the NCBI
  database. The number in each circle is the number of copies in the hybrid
  assembly. Blue means the gene is only on the chromosome; orange means it
  was also found on a plasmid.
- **c** Mobile elements found by geNomad in the hybrid assembly: prophages
  (viruses integrated in the chromosome), other virus-like sequences, and
  plasmid sequences.

**What it shows here.**

- **Plasmids.** SRR8893090 carries three circular plasmids (78.1 kb, 8.3 kb
  and 5.6 kb). They are the same three circular contigs seen in Figure 3a,
  so two independent methods agree, and all three match known *Bacteroides*
  plasmids in the PLSDB database. The 78.1 kb and 5.6 kb plasmids match
  pBFS01_1 and pBFS01_3 of the published genome of this same strain. 241155E has one circular plasmid of
  9.1 kb. Plassembler also returned a second sequence for 241155E (87.8 kb)
  that is not circular, has a copy number of 0.8, has no PLSDB match and is
  not called a plasmid by geNomad; it is more likely a piece of chromosome
  than a real plasmid and is not shown.
- **Resistance genes.** SRR8893090 carries *cfiA28* (carbapenems),
  *erm(F)* (macrolides and clindamycin), two copies of *tet(Q)*
  (tetracycline) and *nimE* (metronidazole). Only *nimE* is on a plasmid,
  the 8.3 kb one at about 20 copies per cell; the others are chromosomal.
  241155E carries a single chromosomal *cblA* (cephalosporins). CARD
  reports the same genes. ResFinder reports the same genes for SRR8893090
  but names the *cfiA* allele *cfiA13*, and has no hit for *cblA*. VFDB
  (virulence factors) returned no hits in either sample.
- **Prophages.** geNomad found three prophages in the SRR8893090
  chromosome (19–43 kb) plus one short virus-like contig, and four
  prophages in the 241155E chromosome (6–58 kb). All are tailed phages
  (*Caudoviricetes*).

These are gene *predictions* from sequence. Presence of a resistance gene
does not prove the isolate is resistant; that needs a laboratory test.

Full numbers: `tables/plasmids.tsv`,
`tables/resistance_and_virulence_genes.tsv`, `tables/mobile_elements.tsv`.

---

## Does the Nextflow version give the same answer as the bash version?

SRR8893090 was run through both. Where the two use the same commands, the
results are identical.

| Step | Compared | Result |
|---|---|---|
| fastp | Reads after filtering | Identical (2,844,566) |
| Filtlong | Output file checksum | Identical (18,888 reads) |
| Canu | Output file checksum | Identical (16,887 reads) |
| Unicycler, all three modes | `assembly.fasta` checksum | Identical |
| CheckM2 | Completeness and contamination | Identical |
| QUAST | All report columns | Identical |
| BUSCO | Summary line | Identical |
| Plassembler | Plasmid file | **Different**, see below |

**The one difference.** When this comparison was made, the bash script
`07_plassembler.sh` ran Plassembler with `--no_chromosome`. On this sample
that flag put the whole genome, chromosome included, into the plasmid file
(11 sequences). The Nextflow version leaves the flag out, and Plassembler
then returns only the three plasmids. The step also became faster (22 → 6
minutes). The flag has since been removed from the bash script as well, so
both versions now run the same Plassembler command; the bash script was not
run again after that change.

## Can the results be reproduced?

The whole analysis was repeated from nothing: the four read sets were
downloaded again from the SRA, the repository was cloned fresh, every conda
environment was built again, and the pipeline was run without `-resume`
(68 tasks, none failed). The new output was then compared with the files in
this folder.

| Compared | Result |
|---|---|
| All six assemblies (`assembly.fasta`, both samples, three modes) | Byte-identical |
| Filtered and Canu-corrected long reads | Byte-identical |
| Trimmed short reads | Same reads, written in a different order |
| Tables: reads, assemblies, hybrid contigs | Identical |
| Resistance genes and mobile elements in the hybrid assembly | Identical |
| Figures 1 and 2 | Byte-identical |
| Read-depth histogram (Figure 3b, d) | 7 of 320 bins differ, by at most 0.02% of positions |
| Plassembler output for SRR8893090 (Figure 4a) | Same three circular plasmids, plus one extra linear sequence |

Two things are not exactly repeatable, and both are understood:

- **Read order.** fastp writes the same reads in a different order on each
  run because it works in parallel. The assemblies are not affected, but
  the read mapper places a few hundred reads differently, which moves the
  depth histogram very slightly. Mean depth per contig is unchanged to four
  significant figures.
- **Linear sequences from Plassembler.** In the repeat run Plassembler
  returned the same three circular plasmids for SRR8893090 (same lengths,
  same database matches, copy numbers within 0.06) and, in addition, a
  19,980 bp linear sequence with a copy number of 0.7 and no database match.
  Sequences of this kind (linear, about one copy or less, no PLSDB match)
  come and go between runs and are not counted as plasmids. The 87.8 kb
  linear sequence that Plassembler returned for 241155E is of the same
  kind. For this reason Figure 4a and `tables/plasmids.tsv` list circular
  sequences only; the circular plasmids are the reproducible result.
  Plassembler numbers its sequences per run, so the contig number of a
  plasmid can differ between runs while the plasmid itself is the same.

## What is not in this repository

Reads, assemblies, BAM files, per-base depth files and annotation files are
too large for Git. They are produced by running the pipeline. The reads can
be downloaded from the SRA with the accessions in the table above.

## Limits

- Two isolates only. The figures show how the pipeline behaves; they are
  not a study of a population.
- No reference genome was used, so QUAST cannot report misassemblies.
- Neither chromosome was circularised.
- Copy numbers are estimates from read depth.
- 241155E was assembled here with this pipeline's settings; the numbers
  are not taken from Tufail et al. 2026 and need not match their published
  assembly of that isolate.

## How to regenerate

```bash
# 1. run the pipeline on the samples
nextflow run main.nf --samplesheet samplesheet.csv -params-file params.yaml \
    --outdir /path/to/pipeline_output

# 2. build tables, source data and figures from that output
python 11_plots/publication/make_results.py \
    --pipeline-outdir /path/to/pipeline_output \
    --dest results --samples SRR8893090 241155E
```

Software versions are pinned in the `conda` line of each file in `modules/`;
the complete package list of every environment is in `envs/`, and the
database versions are listed in the README.
