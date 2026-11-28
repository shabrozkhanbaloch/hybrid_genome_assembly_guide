# Hybrid Genome Assembly & Annotation Pipeline

**Bacterial genomes from Illumina short reads + Oxford Nanopore long reads — as bash scripts and as a Nextflow workflow**

This repository takes the raw reads of a bacterial isolate and produces an
assembled, quality-checked and annotated genome, together with its plasmids,
antimicrobial resistance genes and prophages.

The pipeline exists in two forms that give the same results:

- **bash scripts** (`run_pipeline.sh`), one sample at a time — written first
- **Nextflow** (`main.nf`), any number of samples in parallel, restartable,
  with pinned software versions

Read processing and assembly follow the method of
[Tufail et al. 2026](https://doi.org/10.1128/aem.01306-26)
(see [Relationship to Tufail et al. 2026](#relationship-to-tufail-et-al-2026)).

## Example result

Each sample is assembled three ways. Short reads alone give an accurate but
fragmented genome; long reads alone give a contiguous but error-rich one; the
hybrid assembly is both contiguous and accurate.

![Three assembly strategies compared on two isolates](results/figures/Figure2_assembly_comparison.png)

| Sample | Hybrid assembly | Chromosome contig | Completeness | Contamination | Plasmids |
|---|---|---|---|---|---|
| *Bacteroides fragilis* DCMSKEJBY0001B | 10 contigs, 5.42 Mb | 5.23 Mb | 99.36% | 0.45% | 3 circular |
| *Bacteroides muris* 241155E | 4 contigs, 4.45 Mb | 4.33 Mb | 99.12% | 0.31% | 1 circular |

Completeness and contamination are from CheckM2 (general model). All four
figures are explained in plain English in
**[results/REPORT.md](results/REPORT.md)**.

## Contents

- [What the pipeline does](#what-the-pipeline-does)
- [Bash or Nextflow?](#bash-or-nextflow)
- [Run with Nextflow](#run-with-nextflow)
- [Run with bash](#run-with-bash)
- [Output files](#output-files)
- [Results in this repository](#results-in-this-repository)
- [Method notes](#method-notes)
- [Relationship to Tufail et al. 2026](#relationship-to-tufail-et-al-2026)
- [Software installation (bash version)](#software-installation-bash-version)
- [What is tracked in Git](#what-is-tracked-in-git)
- [Performance](#performance)
- [Acknowledgements](#acknowledgements)
- [Software citations](#software-citations)
- [Citation of this pipeline](#citation-of-this-pipeline)

---

## What the pipeline does

![Workflow: reads, read processing, three Unicycler assemblies, quality checks, annotation, plasmids, resistance genes and prophages](results/figures/Workflow.png)

Blue is the short-read path, orange the long-read path, green the final
products (hybrid assembly and plasmids). The diagram is drawn by
`11_plots/publication/make_workflow_figure.py`.

| # | Step | Tools and settings | Bash script | Nextflow module |
|---|---|---|---|---|
| 1 | Check the raw reads (read-only) | one paired Illumina sample, one Nanopore FASTQ | `01_setup_raw_reads.sh` | samplesheet check in `main.nf` |
| 2 | QC before processing | FastQC + MultiQC (short), NanoPlot (long) | `02_qc_reads_before_processing.sh` | `fastqc`, `multiqc`, `nanoplot` |
| 3 | Read processing | `fastp -q 30 --dedup`; `filtlong --min_length 1000 --keep_percent 90`; `canu maxInputCoverage=100 stopAfter=trimming` | `03_process_reads.sh` | `fastp`, `filtlong`, `canu` |
| 4 | Assembly, three ways | Unicycler `--mode normal --min_fasta_length 1000`: short-only, long-only, **hybrid** | `04_genome_assembly.sh` | `unicycler` |
| 5 | Assembly quality | CheckM2 (completeness, contamination), QUAST (statistics), BUSCO (conserved genes) | `05_genome_quality_assessment.sh` | `checkm2`, `quast`, `busco` |
| 5a | Read coverage | minimap2 + samtools depth | `05a_coverage_analysis.sh` | `coverage` |
| 6 | Annotation | Prokka and Bakta, on all three assemblies | `06_genome_annotation.sh` | `prokka`, `bakta` |
| 7 | Plasmids | Plassembler (short + long reads) | `07_plassembler.sh` | `plassembler` |
| 8 | Resistance and virulence genes | Abricate with NCBI, ResFinder, CARD and VFDB; on the hybrid assembly and on the plasmids | `08_abricate.sh` | `abricate` |
| 9 | Viruses, prophages, mobile elements | geNomad; on the hybrid assembly and on the plasmids | `09_genomad.sh` | `genomad` |
| 10 | Figures | matplotlib | `run_plots.sh` | `plots` |

The **hybrid assembly** (`03_hybrid`) is the final genome. The short-only and
long-only assemblies are built for comparison.

## Bash or Nextflow?

| | Bash (`run_pipeline.sh`) | Nextflow (`main.nf`) |
|---|---|---|
| Samples per run | one | any number, from a samplesheet |
| Restart after a failure | per-step checks | `-resume` reuses every finished task |
| Software | conda environments created once with `installation.sh` | created automatically, versions pinned in each module |
| Parallel steps | no | yes (the three assemblies, QC, annotation, …) |
| Good for | learning each step, one isolate | several isolates, repeatable runs |

On the same sample the two give identical processed reads, identical
assemblies and identical CheckM2, QUAST and BUSCO results.

Both run Plassembler without `--no_chromosome`. The bash script used that
flag until version 1.0.0; with it, Plassembler wrote the whole genome,
chromosome included, to the plasmid file on the test sample. Without it
Plassembler returns only the plasmids. A sample with no plasmids then has an
empty plasmid file, and steps 8 and 9 skip their plasmid-level part.

---

## Run with Nextflow

### Requirements

- Nextflow 26.10 or newer (tested with 26.10.7), Java 17+
- conda or mamba
- Databases for CheckM2, BUSCO, Bakta, Plassembler and geNomad
  (`installation.sh` shows how each is downloaded)

### 1. Clone

```bash
git clone https://github.com/shabrozkhanbaloch/hybrid_genome_assembly_guide.git
cd hybrid_genome_assembly_guide
```

### 2. Describe the samples

Copy `samplesheet.example.csv` to `samplesheet.csv`; one row per sample:

```csv
sample,short_1,short_2,long,genome_size
isolate_A,/path/to/isolate_A_1.fastq.gz,/path/to/isolate_A_2.fastq.gz,/path/to/isolate_A_long.fastq.gz,5.4m
isolate_B,/path/to/isolate_B_1.fastq.gz,/path/to/isolate_B_2.fastq.gz,/path/to/isolate_B_long.fastq.gz,6.1m
```

`genome_size` is the approximate genome size Canu needs — use the size of the
closest reference genome for the species.

### 3. Point to the databases

Copy `params.example.yaml` to `params.yaml` and set the paths for your
machine. `samplesheet.csv` and `params.yaml` are ignored by Git because they
hold machine-specific paths.

### 4. Run

```bash
nextflow run main.nf --samplesheet samplesheet.csv -params-file params.yaml \
    --outdir /path/to/pipeline_output
```

| Option | What it does |
|---|---|
| `-resume` | Continue a stopped run; finished tasks are not repeated |
| `-stub` | Dry run: checks the wiring of the whole workflow in seconds without running any tool |
| `-with-report report.html` | Run time, CPU and memory of every task |
| `-with-dag dag.mmd` | Diagram of the workflow |

The first run takes longer because Nextflow builds the conda environments
(kept in `.nextflow_conda_envs/` and reused afterwards).

### How the code is organised

- `main.nf` — the workflow: reads the samplesheet and connects the steps.
  Its header explains the flow and the channels.
- `modules/<tool>.nf` — one process per tool. Each file starts with a comment
  block: what the step does, why, what goes in, what comes out, and which
  bash script it replaces.
- `nextflow.config` — default parameters, CPUs per step, conda settings.
- `envs/` — the exact package list of every conda environment used for the
  results in this repository.

---

## Run with bash

The bash version handles **one sample per project directory**, and never
copies raw data: reads live in a central folder and are linked into each
project.

### 1. Put the reads outside the repository

```
/data/sequencing_data/project_02/
├── short_reads/
│   ├── SAMPLE_1.fastq.gz
│   └── SAMPLE_2.fastq.gz
└── long_reads/
    └── SAMPLE_long.fastq.gz
```

One paired Illumina sample and one Nanopore FASTQ, gzip-compressed.

### 2. Create the project

```bash
mkdir -p /data/wgs_assembly/PROJECTS/paper_02
bash 00_make_directories.sh /data/wgs_assembly/PROJECTS/paper_02
```

This creates `data/`, `results/` and `figures/`, and links the reads
automatically: the number at the end of the project name (`paper_02`) selects
`/data/sequencing_data/project_02`. No manual symlinks are needed.

### 3. Preflight check

```bash
bash preflight_check.sh /data/wgs_assembly/PROJECTS/paper_02
```

Expected: `PRE-FLIGHT CHECK PASSED`.

### 4. Run the pipeline

```bash
GENOME_SIZE=5.4m bash run_pipeline.sh /data/wgs_assembly/PROJECTS/paper_02
```

All steps run in order and the pipeline stops at the first error. Running the
same command again skips steps that are already finished. `GENOME_SIZE`
(default `5m`) is the genome size estimate for Canu.

### 5. Figures and cleanup

```bash
bash run_plots.sh       /path/to/PROJECT_DIR   # build all per-sample figures
bash cleanup_plots.sh   /path/to/PROJECT_DIR   # delete only the figures
bash cleanup_project.sh /path/to/PROJECT_DIR   # remove heavy intermediate files, keep final outputs
```

Figures are made only from pipeline output files, so they can be deleted and
rebuilt at any time. Raw reads are never modified by any script.

---

## Output files

Bash writes to `<PROJECT_DIR>/results/`; Nextflow writes the same layout to
`<outdir>/<sample>/`.

```
├── qc_before/            FastQC, MultiQC, NanoPlot on raw reads
├── processed_reads/      trimmed short reads, filtered and corrected long reads
├── qc_after/             NanoPlot on filtered long reads
├── assembly/
│   ├── 01_short_only/
│   ├── 02_long_only/
│   └── 03_hybrid/        the final genome
├── quality/              checkm2/, quast/, busco/, coverage/
├── annotation/           prokka/, bakta/
├── plasmids/             Plassembler output
├── amr/                  assembly_level/, plasmid_level/
├── prophage/             assembly_level/, plasmid_level/
└── figures/              per-sample figures
```

| Result | File |
|---|---|
| Hybrid genome | `assembly/03_hybrid/assembly.fasta` |
| Assembly graph (open in Bandage) | `assembly/03_hybrid/assembly.gfa` |
| Corrected long reads | `processed_reads/long_reads/*_long_corrected.fasta.gz` |
| Plasmid sequences | `plasmids/plassembler_plasmids.fasta` |
| Resistance genes, genome | `amr/assembly_level/abricate_assembly_summary.tsv` |
| Resistance genes, plasmids | `amr/plasmid_level/abricate_plasmid_summary.tsv` |
| Viruses and prophages | `prophage/*/` |

---

## Results in this repository

[results/](results/) holds the outcome of running the Nextflow version on two
isolates:

| Folder | Content |
|---|---|
| [results/REPORT.md](results/REPORT.md) | Every figure explained in plain English, with the numbers |
| [results/figures/](results/figures/) | Four figures, each as PDF and 600 dpi PNG |
| [results/tables/](results/tables/) | Six tables: reads, assemblies, contigs, plasmids, resistance genes, mobile elements |
| [results/source_data/](results/source_data/) | The exact numbers behind every figure panel |

### Test data

| Sample | Organism | Short reads | Long reads | BioSample | BioProject |
|---|---|---|---|---|---|
| SRR8893090 | *Bacteroides fragilis* DCMSKEJBY0001B | SRR8893090 (Illumina MiSeq) | SRR8893087 (MinION) | SAMN02730069 | PRJNA244942 |
| 241155E | *Bacteroides muris* 241155E | SRR38187868 (Illumina NovaSeq 6000) | SRR38187858 (GridION) | SAMN57365447 | PRJNA1455430 |

The first sample is public data from Odense University Hospital and is not
part of Tufail et al. 2026; the second is one isolate from that paper's data
set.

To download the reads (sra-tools):

```bash
# sample SRR8893090: short reads, then long reads (a different run of the same BioSample)
fasterq-dump --split-files SRR8893090 && gzip SRR8893090_1.fastq SRR8893090_2.fastq
fasterq-dump SRR8893087 && gzip SRR8893087.fastq

# sample 241155E
fasterq-dump --split-files SRR38187868 && gzip SRR38187868_1.fastq SRR38187868_2.fastq
fasterq-dump SRR38187858 && gzip SRR38187858.fastq
```

Then list the six files in `samplesheet.csv` with genome sizes `5.4m` and
`4.4m`.

### Rebuilding the figures and tables

Needs Python with matplotlib, pandas, numpy, seaborn, scipy and biopython
(exact versions in `envs/plots.txt`).

```bash
python 11_plots/publication/make_results.py \
    --pipeline-outdir /path/to/pipeline_output --dest results \
    --samples SAMPLE_1 SAMPLE_2

# the workflow diagram (needs no pipeline output)
python 11_plots/publication/make_workflow_figure.py --dest results
```

---

## Method notes

**Two long-read files are produced, on purpose.**

| File | Produced by | Used by |
|---|---|---|
| `*_long.fastq.gz` | Filtlong | Plassembler and coverage analysis — they need real FASTQ quality scores |
| `*_long_corrected.fasta.gz` | Canu | The assembler only |

**NanoPlot after processing runs on the Filtlong output**, not the Canu
output, because `stopAfter=trimming` writes FASTA and per-base quality is no
longer available.

**The hybrid assembly uses the Canu-corrected reads.** If they are missing,
the bash script warns loudly and falls back to the Filtlong output, which is
*not* the published method.

**Racon polishing is deliberately left out** — see the next section.

---

## Relationship to Tufail et al. 2026

This repository is **not** the official code of any published paper. It
is an independent implementation whose read-processing and assembly
parameters follow the method described in:

> Tufail MA, Bethge H, Chibani CM, Ladewig L, Schmitz RA (2026).
> Hybrid genome assemblies of Bacteroidota isolates uncover mobile
> genetic elements, antimicrobial resistance genes, and novel
> antimicrobial peptides. *Appl Environ Microbiol*.
> https://doi.org/10.1128/aem.01306-26

The authors' own pipeline is at
<https://github.com/AammarTufail/hybrid_genome_assembly_pipeline>
(MIT licence). Cite the paper and use their repository if you need the
exact published workflow.

### Parameters matched to the paper

| Step | Setting |
|---|---|
| fastp | `-q 30 --dedup` |
| Filtlong | `--min_length 1000 --keep_percent 90` |
| Canu | `maxInputCoverage=100 stopAfter=trimming` |
| Unicycler | `--mode normal --min_fasta_length 1000` |
| Racon | **not used** — the paper found it dropped completeness to 60–80% and raised contamination by up to 5% |

### Where this pipeline differs

Deliberate additions, not in the paper:

- **BUSCO** alongside CheckM2 and QUAST
- **VFDB** in the Abricate database set, which also screens for
  virulence factors such as the *B. fragilis* toxin `bft`
- Short-only and long-only assemblies are built every run, so the
  three-way comparison in the paper's Fig. 2 can be reproduced per isolate

Still missing relative to the paper — add these before claiming full
reproduction:

- **GTDB-Tk** for taxonomic classification. The paper used it to
  reclassify isolate 241156E from *B. muris* to *B. caecimuris*; 16S
  alone was wrong. An environment (`gtdbtk-2.6.1`) is already created by
  `installation.sh`, but no pipeline step calls it yet.
- **dbCAN3** (CAZymes / PULs), **TXSScan** (secretion systems),
  **MUMmer** (plasmid comparison), and the **amPEPpy/Macrel** AMP
  screen are not implemented here.
- Canu's genome size must be set per sample (`GENOME_SIZE` in bash, the
  `genome_size` column in Nextflow). The paper derived it from the closest
  GTDB-Tk reference genome; this pipeline cannot do that automatically
  without the GTDB-Tk step.

---

## Software installation (bash version)

The Nextflow version needs no manual installation of tools. For the bash
version, all tools are installed with conda by `installation.sh` (tested on
Linux). It creates one environment per group of tools:

- Short-read QC: FastQC, fastp
- Long-read QC and filtering: NanoPlot, Filtlong
- Long-read error correction: Canu
- Assembly: Unicycler
- Genome quality assessment: CheckM2, QUAST, BUSCO
- Genome annotation: Prokka, Bakta
- Plasmid reconstruction: Plassembler
- AMR & virulence profiling: Abricate
- Prophage and mobile element detection: geNomad

The reference databases (CheckM2, BUSCO, Bakta, Plassembler, geNomad) are
downloaded by the same script.

### Pin Canu to 2.2

An unpinned `conda install canu` can resolve to **Canu v1.5 (2017)**,
which has no `maxInputCoverage` and expects `-nanopore-raw` instead of
`-nanopore`. `03_process_reads.sh` checks the version and aborts with a
clear message if it finds Canu < 2.0. Install it as:

```bash
conda create -n 03d_long_read_canu -c conda-forge -c bioconda canu=2.2 -y
```

### `conda activate <name>` must resolve

Every script activates its environment **by name**. If conda cannot
resolve the name, the script fails immediately. Check with:

```bash
conda activate 04_unicycler && unicycler --version
```

If that reports `EnvironmentNameNotFound` while `conda info --envs`
clearly lists the environment, the directory holding it is missing from
`envs_dirs`. This happens after switching between Miniconda, Miniforge
and Mambaforge installs. Add the directory to `~/.condarc`:

```yaml
envs_dirs:
  - /data/conda/envs
  - /home/home/miniforge3/envs
  - /home/home/miniconda3/envs    # whichever prefix holds the envs
```

The first entry is where **new** environments get created, so existing
ones may end up spread across several prefixes. That is harmless as
long as each resolves by name.

### Versions

The Nextflow modules pin these versions. Where the paper states a version it
is listed for comparison; none of the differences affect the parameters used
here.

| Tool | This pipeline | Paper |
|---|---|---|
| fastp | 1.0.1 | 0.23.4 |
| Filtlong | 0.3.1 | 0.2.1 |
| Canu | 2.2 | 2.2 |
| Unicycler | 0.5.1 | 0.5.0 |
| FastQC / MultiQC / NanoPlot | 0.12.1 / 1.33 / 1.46.2 | |
| CheckM2 / QUAST / BUSCO | 1.1.0 / 5.3.0 / 5.6.1 | |
| minimap2 / samtools | 2.30 / 1.23 | |
| Prokka / Bakta | 1.15.6 / 1.11.4 | |
| Plassembler | 1.8.1 | |
| Abricate | 1.2.0 | |
| geNomad | 1.8.1 | |

**Exact environments.** A module pins its main tools, but conda still chooses
the versions of their dependencies, and a newer dependency can break a tool.
`envs/<module>.txt` therefore records every package, with build, of each
environment that produced the results in this repository (linux-64). To
recreate one exactly:

```bash
conda create --name unicycler_exact --file envs/unicycler.txt
```

### Databases used for the results

Assemblies do not depend on any database. Quality scores, annotation,
plasmid matches, resistance genes and prophage calls do, so results from
those steps can change with a newer database.

| Database | Version used |
|---|---|
| CheckM2 | `uniref100.KO.1.dmnd` (downloaded February 2025) |
| BUSCO | `bacteria_odb10`, created 2024-01-08 (OrthoDB 10.1, 124 genes) |
| Bakta | light database v6.0, 2025-02-24 (doi 10.5281/zenodo.14916843) |
| Plassembler | PLSDB `2023_11_03_v2` |
| geNomad | database v1.7 |
| Abricate (NCBI, ResFinder, CARD, VFDB) | bundled with Abricate 1.2.0, dated 2025-12-05 |

---

## What is tracked in Git

Tracked:

- scripts, the Nextflow workflow and modules, example samplesheet and parameters
- `results/`: final figures, summary tables, the source data for each figure,
  and the written report

Not tracked:

- raw and processed reads, assemblies, BAM and depth files, annotation
  output, HTML dashboards (large, and regenerated by running the pipeline)
- `pipeline_output/`, Nextflow's `work/` folder and conda environments
- machine-specific files (`samplesheet.csv`, `params.yaml`)
- copies of published papers

This keeps the repository small, while everything shown in `results/` can be
traced to the numbers behind it and regenerated from the reads.

## Performance

Tested on a Lenovo ThinkPad T15g Gen 2 (16 CPU threads, 128 GB RAM).

- Bash, one bacterial genome: about 1–1.5 hours end to end, depending on
  read depth and long-read size.
- Nextflow, two samples: per sample, Canu correction took 30–40 minutes,
  the short-only Unicycler assembly 18–57 minutes and the hybrid assembly
  33–84 minutes; every other step took under 6 minutes.

## Intended use

Bacterial whole-genome sequencing analysis for research, with one Illumina
paired-end library and one Nanopore library per isolate. Resistance genes
reported here are sequence-based predictions, not laboratory test results.

---

## Acknowledgements

This pipeline was developed with significant guidance, training, and conceptual support from **Codanics**.

Special thanks to:

**Dr. Muhammad Aammar Tufail**  
Founder & Lead Instructor, Codanics  

---

## Software citations

If you use this pipeline or its components, please cite the tools it runs:

- **Nextflow**  
  Di Tommaso P et al. (2017). *Nextflow enables reproducible computational workflows*.  
  Nature Biotechnology 35(4): 316–319. https://doi.org/10.1038/nbt.3820

- **FastQC**  
  Andrews S.  
  https://www.bioinformatics.babraham.ac.uk/projects/fastqc/

- **MultiQC**  
  Ewels P et al. (2016). *MultiQC: summarize analysis results for multiple tools and samples in a single report*.  
  Bioinformatics 32(19): 3047–3048. https://doi.org/10.1093/bioinformatics/btw354

- **NanoPlot**  
  De Coster W et al. (2018). *NanoPack: visualizing and processing long-read sequencing data*.  
  Bioinformatics 34(15): 2666–2669. https://doi.org/10.1093/bioinformatics/bty149

- **fastp**  
  Chen S et al. (2018). *fastp: an ultra-fast all-in-one FASTQ preprocessor*.  
  Bioinformatics 34(17): i884–i890. https://doi.org/10.1093/bioinformatics/bty560

- **Filtlong**  
  Wick RR.  
  https://github.com/rrwick/Filtlong

- **Canu**  
  Koren S et al. (2017). *Canu: scalable and accurate long-read assembly via adaptive k-mer weighting and repeat separation*.  
  Genome Research 27(5): 722–736. https://doi.org/10.1101/gr.215087.116

- **Unicycler**  
  Wick RR et al. (2017). *Unicycler: Resolving bacterial genome assemblies from short and long sequencing reads*.  
  PLOS Computational Biology 13(6): e1005595. https://doi.org/10.1371/journal.pcbi.1005595

- **minimap2**  
  Li H. (2018). *Minimap2: pairwise alignment for nucleotide sequences*.  
  Bioinformatics 34(18): 3094–3100. https://doi.org/10.1093/bioinformatics/bty191

- **SAMtools**  
  Danecek P et al. (2021). *Twelve years of SAMtools and BCFtools*.  
  GigaScience 10(2): giab008. https://doi.org/10.1093/gigascience/giab008

- **Plassembler**  
  Bouras G et al. (2023). *Plassembler: an automated bacterial plasmid assembly tool*.  
  Bioinformatics 39(7): btad409. https://doi.org/10.1093/bioinformatics/btad409

- **CheckM2**  
  Chklovski A et al. (2023). *CheckM2: a rapid, scalable and accurate tool for assessing microbial genome quality using machine learning*.  
  Nature Methods 20(8): 1203–1212. https://doi.org/10.1038/s41592-023-01940-w

- **QUAST**  
  Gurevich A et al. (2013). *QUAST: quality assessment tool for genome assemblies*.  
  Bioinformatics 29(8): 1072–1075. https://doi.org/10.1093/bioinformatics/btt086

- **BUSCO**  
  Manni M et al. (2021). *BUSCO Update: Novel and Streamlined Workflows along with Broader and Deeper Phylogenetic Coverage for Scoring of Eukaryotic, Prokaryotic, and Viral Genomes*.  
  Molecular Biology and Evolution 38(10): 4647–4654. https://doi.org/10.1093/molbev/msab199

- **Prokka**  
  Seemann T. (2014). *Prokka: rapid prokaryotic genome annotation*.  
  Bioinformatics 30(14): 2068–2069. https://doi.org/10.1093/bioinformatics/btu153

- **Bakta**  
  Schwengers O et al. (2021). *Bakta: rapid and standardized annotation of bacterial genomes via alignment-free sequence identification*.  
  Microbial Genomics 7(11): 000685. https://doi.org/10.1099/mgen.0.000685

- **Abricate**  
  Seemann T.  
  https://github.com/tseemann/abricate

- **geNomad**  
  Camargo AP et al. (2024). *Identification of mobile genetic elements with geNomad*.  
  Nature Biotechnology 42(8): 1303–1312. https://doi.org/10.1038/s41587-023-01953-y

---

## Citation of this pipeline

If you use or adapt this pipeline, please cite it as:

> Baloch SK (2026). Hybrid Genome Assembly and Analysis Pipeline:
> Illumina + Oxford Nanopore sequencing, in bash and Nextflow. Version 1.0.0.  
> https://github.com/shabrozkhanbaloch/hybrid_genome_assembly_guide  
> Developed with training support from Codanics.

The same information is in [CITATION.cff](CITATION.cff), which GitHub shows
as "Cite this repository".

Licence: MIT (see [LICENSE](LICENSE)).
