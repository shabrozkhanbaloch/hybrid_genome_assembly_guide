# Hybrid Genome Assembly & Annotation Pipeline  
**Illumina short reads + Oxford Nanopore long reads**

---

## Overview

This repository contains a **complete, reproducible hybrid genome assembly pipeline** for bacterial whole-genome sequencing (WGS) data using **Illumina short reads** and **Oxford Nanopore long reads**.

The workflow is modular, script-based, and designed for **research-grade, and publication-ready analyses**.

The pipeline covers:

- Read quality control and preprocessing  
- Short-read, long-read, and hybrid genome assembly  
- Genome quality assessment  
- Genome annotation  
- Plasmid reconstruction  
- Antimicrobial resistance (AMR) gene detection  
- Viral and prophage detection  

---



## 🔑 Core Design Principle (IMPORTANT)

The pipeline NEVER owns raw sequencing data.
Raw data lives in a central sequencing data directory and is linked to each project using symlinks.

### This makes the pipeline:

reusable across multiple projects

safe to clean/reset

GitHub-friendly

## Sequencing Data Layout (External to Pipeline)
Raw sequencing data is stored outside the pipeline repository, for example:
```
/data/sequencing_data/
└── project_02/
    ├── short_reads_clean/
    │   ├── ERR4824536_1.fastq.gz
    │   └── ERR4824536_2.fastq.gz
    └── long_reads/
        └── ERR4824536_long.fastq.gz
```
This directory is never deleted or modified by the pipeline
## Per-Project Directory Structure

### Created using:
00_make_directories.sh
- This directory is never deleted or modified by the pipeline
```
PROJECTS/paper_02/
├── data/
│   ├── short_reads -> /data/sequencing_data/project_02/short_reads_clean
│   └── long_reads  -> /data/sequencing_data/project_02/long_reads
├── results/
│   ├── qc_before/
│   ├── processed_reads/
│   ├── qc_after/
│   ├── assembly/
│   │   ├── 01_short_only/
│   │   ├── 02_long_only/
│   │   └── 03_hybrid/
│   ├── quality/
│   │   ├── checkm2/
│   │   ├── quast/
│   │   └── busco/
│   ├── annotation/
│   │   ├── prokka/
│   │   └── bakta/
│   ├── plasmids/
│   ├── amr/
│   │   ├── assembly_level/
│   │   └── plasmid_level/
│   └── prophage/
│       ├── assembly_level/
│       └── plasmid_level/
└── figures/


```
---



### 🔬 Pipeline Workflow
Step 1 – Raw Read Validation

Confirms exactly one Illumina paired-end sample

Confirms exactly one Oxford Nanopore long-read FASTQ

READ-ONLY check (no files are modified)

Script:
`01_setup_raw_reads.sh`

---
### 2. Quality Control (Before Processing)
- Illumina reads: FastQC + MultiQC
- Nanopore reads: NanoPlot

Script:
`02_qc_reads_before_processing.sh`

---

### 3. Read Processing
- Short reads: adapter trimming, deduplication, quality filtering
  — `fastp -q 30 --dedup`
- Long reads: length and quality filtering
  — `filtlong --min_length 1000 --keep_percent 90`
- Long reads: error correction and trimming
  — `canu maxInputCoverage=100 stopAfter=trimming`

Two long-read files are produced, on purpose:

| File | Produced by | Consumed by |
|---|---|---|
| `*_long.fastq.gz` | Filtlong | Plassembler (07), coverage analysis (05a) — they need real FASTQ quality scores |
| `*_long_corrected.fasta.gz` | Canu | The assembler (04) only |

**Canu needs a genome size estimate.** Set `GENOME_SIZE` to the size of
the closest reference genome for your species (default `5m`):

```bash
GENOME_SIZE=6.1m bash run_pipeline.sh <PROJECT_DIR>
```

NanoPlot runs on the Filtlong output rather than the Canu output,
because `stopAfter=trimming` emits FASTA and per-base quality is no
longer available.

Script:
`03_process_reads.sh`

---

### 4. Genome Assembly
Three assemblies are generated using **Unicycler**
(`--mode normal --min_fasta_length 1000`):
- Short-read only
- Long-read only
- Hybrid (short + long) — **this is the publication assembly**

The hybrid assembly uses the **Canu-corrected** long reads. If they are
missing the script warns loudly and falls back to the Filtlong output,
which is *not* the published method.

Racon polishing is deliberately omitted — see *Relationship to Tufail
et al. 2026* below.

Script:
`04_genome_assembly.sh`

---

### Step 5 – Genome Quality Assessment
Performed independently for all three assemblies:
- **CheckM2** – completeness and contamination
- **QUAST** – assembly statistics
- **BUSCO** – conserved single-copy orthologs
Script:
`05_genome_quality_assessment.sh`

---

### Step 6 – Genome Annotation
Functional annotation using:
- **Prokka**
- **Bakta**

Applied to:
- Short-only assembly
- Long-only assembly
- Hybrid assembly

Script:

`06_genome_annotation.sh`

---

### Step 7 – Plasmid Reconstruction
Plasmids are reconstructed using **Plassembler**, integrating
short- and long-read data.

Script:
`07_plassembler.sh`

---

### Step 8 – Antimicrobial Resistance Detection
AMR genes are detected using **Abricate** at two levels:

- **Assembly-level**  
  Input: Hybrid genome assembly  
  (chromosome + integrated plasmid contigs)

- **Plasmid-level**  
  Input: Plassembler plasmid FASTA only

Databases used:
- NCBI
- ResFinder
- CARD
- VFDB

Script:
`08_abricate.sh`


---

### Step 9 – Viral and Prophage Detection
Detection of viruses, prophages, and mobile genetic elements using **geNomad**.

Analyses performed at:
- Assembly-level (hybrid genome)
- Plasmid-level (Plassembler output)

Script:
`09_genomad.sh`


---

## Running the Complete Pipeline

All steps can be executed automatically using:

Script:
`bash run_pipeline.sh /path/to/PROJECT_DIR`



The pipeline stops immediately if any step fails.

---

## Nextflow Version

The same pipeline is also available as a Nextflow workflow (`main.nf` plus
one file per tool in `modules/`). The bash scripts run one sample at a time;
the Nextflow version runs any number of samples in parallel, restarts from
where it stopped, and builds its own pinned conda environment for every tool.

| | Bash (`run_pipeline.sh`) | Nextflow (`main.nf`) |
|---|---|---|
| Samples per run | one | any number, from a samplesheet |
| Restart after a failure | per-step checks | `-resume` reuses every finished task |
| Software | conda environments created by hand | created automatically, versions pinned in each module |
| Parallel steps | no | yes (e.g. the three assemblies, QC and annotation) |

### Requirements

- Nextflow 26.10 or newer (tested with 26.10.7) and Java 17+
- conda or mamba
- The databases for CheckM2, BUSCO, Bakta, Plassembler and geNomad

### 1. Describe the samples

Copy `samplesheet.example.csv` to `samplesheet.csv`. One row per sample:

```csv
sample,short_1,short_2,long,genome_size
isolate_A,/path/to/isolate_A_1.fastq.gz,/path/to/isolate_A_2.fastq.gz,/path/to/isolate_A_long.fastq.gz,5.4m
```

`genome_size` is the approximate genome size that Canu needs (e.g. `5.4m`).

### 2. Point to the databases

Copy `params.example.yaml` to `params.yaml` and set the paths for your machine.
Both `samplesheet.csv` and `params.yaml` are ignored by Git because they hold
machine-specific paths.

### 3. Run

```bash
nextflow run main.nf --samplesheet samplesheet.csv -params-file params.yaml \
    --outdir /path/to/pipeline_output
```

Useful options:

| Option | What it does |
|---|---|
| `-resume` | Continue a stopped run; finished tasks are not repeated |
| `-stub` | Dry run: checks the wiring of the whole workflow in seconds without running any tool |
| `-with-report report.html` | Run time, CPU and memory of every task |
| `-with-dag dag.mmd` | Diagram of the workflow |

The first run takes longer because Nextflow builds the conda environments
(stored in `.nextflow_conda_envs/`). The output for each sample has the same
layout as the bash pipeline (`<outdir>/<sample>/assembly/03_hybrid/assembly.fasta`
and so on, see Key Output Files).

### Differences from the bash version

On the same sample the two versions give identical read sets, identical
assemblies and identical CheckM2, QUAST and BUSCO results (see
[results/REPORT.md](results/REPORT.md)). There is one intended difference:

- **Plassembler runs without `--no_chromosome`.** With that flag, the bash
  step wrote the whole genome, chromosome included, to the plasmid file on
  the test sample. Without it Plassembler returns only the plasmids.

### Results in this repository

[results/](results/) holds the outcome of a two-sample run: four figures
(PDF and 600 dpi PNG), six tables, and the source data behind every panel.
[results/REPORT.md](results/REPORT.md) explains each figure in plain English.

They are built from the pipeline output with:

```bash
python 11_plots/publication/make_results.py \
    --pipeline-outdir /path/to/pipeline_output --dest results \
    --samples SAMPLE_1 SAMPLE_2
```

---

## Key Output Files

All paths are relative to `<PROJECT_DIR>/results/`.

| Analysis | File |
|--------|------|
| Hybrid genome | `assembly/03_hybrid/assembly.fasta` |
| Assembly graph (for Bandage) | `assembly/03_hybrid/assembly.gfa` |
| Corrected long reads | `processed_reads/long_reads/*_long_corrected.fasta.gz` |
| Plasmid sequences | `plasmids/plassembler_plasmids.fasta` |
| AMR summary (genome) | `amr/assembly_level/abricate_assembly_summary.tsv` |
| AMR summary (plasmids) | `amr/plasmid_level/abricate_plasmid_summary.tsv` |
| Viral/prophage results | `prophage/*/` |

---
## Version Control & Reproducibility

What is tracked in Git:

- scripts, the Nextflow workflow and modules, example samplesheet and parameters
- `results/`: final figures, summary tables, the source data for each figure,
  and the written report

What is **not** tracked:

- raw and processed reads, assemblies, BAM and depth files, annotation
  output, HTML dashboards (large, and regenerated by running the pipeline)
- `pipeline_output/`, Nextflow's `work/` folder and conda environments
- machine-specific files (`samplesheet.csv`, `params.yaml`)
- copies of published papers

This keeps the repository small while everything shown in `results/` can be
traced to the numbers behind it and regenerated from the reads.

## Performance Notes

Tested on:
- Lenovo ThinkPad T15g Gen 2
- 16 CPU threads
- 128 GB RAM

Typical runtime (bacterial genome):
- ~1–1.5 hours end-to-end
(depending on read depth and long-read size)

Nextflow version, two samples on the same machine: Canu correction took 30–40
minutes per sample and the hybrid Unicycler assembly 33–84 minutes; every
other step took under 6 minutes.


## Intended Use

- Bacterial WGS analysis
- Research 
- Publication-ready workflows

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
- Canu's `genomeSize` must be set per species via `GENOME_SIZE`. The
  paper derived it from the closest GTDB-Tk reference genome; this
  pipeline cannot do that automatically without the GTDB-Tk step.

---


## Software Installation

All tools are installed via Conda using the provided `installation.sh` script.
The pipeline has been tested on Linux systems.

The following Conda environments are created:

- Short-read QC: FastQC, fastp
- Long-read QC and filtering: NanoPlot, Filtlong
- Long-read error correction: Canu
- Assembly: Unicycler
- Genome quality assessment: CheckM2, QUAST, BUSCO
- Genome annotation: Prokka, Bakta
- Plasmid reconstruction: Plassembler
- AMR & virulence profiling: Abricate
- Prophage and mobile element detection: geNomad

All required reference databases (CheckM2, BUSCO, Bakta, Plassembler, geNomad) are downloaded automatically.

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

### Versions used locally

These differ slightly from the paper; none of the differences affect
the parameters used here, but record whatever you actually ran.

| Tool | Local | Paper |
|---|---|---|
| fastp | 1.0.1 | 0.23.4 |
| Filtlong | 0.3.1 | 0.2.1 |
| Canu | 2.2 | 2.2 |
| Unicycler | 0.5.1 | 0.5.0 |

---
# 🚀 Quick Start (5-Minute Setup)

Follow these steps to run the complete hybrid genome assembly pipeline from raw FASTQ files to publication-ready results.

## Step 1 – Clone the Repository
https://github.com/shabrozkhanbaloch/hybrid_genome_assembly_guide.git

## Step 2 – Prepare Sequencing Data (Outside the Pipeline)

Raw sequencing data must exist outside the pipeline repository.

### Example layout:
```
/data/sequencing_data/project_02/
├── short_reads_clean/
│   ├── SAMPLE_1.fastq.gz
│   └── SAMPLE_2.fastq.gz
└── long_reads/
    └── SAMPLE_long.fastq.gz

```
## 📌 Important

One Illumina paired-end sample per project

One Nanopore long-read FASTQ per project

Files must be compressed (.fastq.gz)

## Step 3 – Create a New Project
`mkdir -p /data/wgs_assembly/PROJECTS/paper_02
bash 00_make_directories.sh /data/wgs_assembly/PROJECTS/paper_02`

### This command:

- Creates the full project structure

- Creates data/, results/, and figures/

- Prepares all pipeline-required subdirectories

## Step 4 – Sequencing Data (Automatic Linking)

🚫 Manual symlinks are NOT required

The script: `00_make_directories.sh` automatically links:


## 🔒 Why symlinks?

Raw data is never copied or modified

Multiple projects can reuse the same sequencing data

Safe cleanup and reproducibility

## Step 5 – Preflight Check (REQUIRED)
`bash preflight_check.sh /data/wgs_assembly/PROJECTS/paper_02`


## Expected output:

✅ PRE-FLIGHT CHECK PASSED
🚀 Safe to run pipeline

## Step 6 – Run the Complete Pipeline
`bash run_pipeline.sh /data/wgs_assembly/PROJECTS/paper_02`


## The pipeline:

Executes all steps sequentially

Stops immediately if an error occurs

Produces fully reproducible results

## Optional – Cleanup & Re-Run

To remove heavy intermediate files while keeping final outputs:

`bash cleanup_project.sh /data/wgs_assembly/PROJECTS/paper_02`

⚠️ Important Rules

❌ Never copy FASTQ files into the pipeline repository

✅ Always use symlinks for raw sequencing data

✅ Results can be safely deleted and regenerated

⚠️ One sample per project directory (by design)

🎯 Done.

From raw FASTQ files to publication-ready assemblies in a single command.
# 📊 Automated Plots & Figures

This pipeline automatically generates publication-ready figures directly from analysis results.
All plots are fully reproducible, script-generated, and require no manual intervention.

Figures are created after genome assembly and quality assessment steps and are designed for direct inclusion in manuscripts.

## 📈 Implemented Figures

The pipeline currently generates the following types of plots:

Assembly Quality Comparison

Completeness vs contamination (CheckM2)

Comparison across:

Short-read assembly

Long-read assembly

Hybrid assembly

Read Coverage Analysis

Short reads mapped to short-only assembly

Short reads mapped to hybrid assembly

Long reads mapped to hybrid assembly

Quality Summary Visualizations

Aggregated QC metrics

Assembly-level comparisons suitable for figures and supplements

## 📁 Figure Output Location

All figures are saved in the project-specific figures/ directory:
```
PROJECTS/paper_02/
└── figures/
    ├── Figure1_CheckM2_Completeness_Contamination.png
    ├── Figure2_Coverage_Distribution.png
    ├── Figure3_Assembly_Statistics.png
    └── ...
```
🔁 Reproducibility of Figures

Figures are generated only from pipeline output files

No manual plotting or post-processing is required

Figures can be safely deleted and regenerated at any time
# ⚙️ Generating & Cleaning Figures (One-Go)

This pipeline provides fully automated figure generation.
All plots can be generated or regenerated using single commands, without any manual steps.

## ▶️ Generate All Figures (One Command)

To generate all plots at once from existing pipeline results:

`bash run_plots.sh /path/to/PROJECT_DIR`


This script:

reads finalized analysis outputs (assemblies, QC metrics, coverage results)

generates all publication-ready plots

saves them in the project figures/ directory

📁 Output:
```
PROJECTS/paper_02/
└── figures/
    ├── Figure1_CheckM2_Completeness_Contamination.png
    ├── Figure2_Coverage_Distribution.png
    ├── Figure3_Assembly_Statistics.png
    └── ...
```
## 🧹 Clean All Figures (Safe)

To remove all generated plots while keeping analysis results intact:

`bash cleanup_plots.sh /path/to/PROJECT_DIR`


This:

deletes only files inside figures/

does not touch raw data or results

is safe to run multiple times

## 🔁 Clean & Regenerate Figures (Recommended)

To fully regenerate plots from scratch:

`bash cleanup_plots.sh /path/to/PROJECT_DIR`
`bash run_plots.sh /path/to/PROJECT_DIR`

🔐 Safety Guarantees

❌ Raw sequencing data is never modified

❌ Analysis results are never deleted

✅ Only figure files are removed/regenerated

## Acknowledgements

This pipeline was developed with significant guidance, training, and conceptual support from **Codanics**.

Special thanks to:

**Dr. Muhammad Aammar Tufail**  
Founder & Lead Instructor, Codanics  


---

## Software Citations

If you use this pipeline or its components, please cite the following tools appropriately:

- **Unicycler**  
  Wick RR et al. (2017). *Unicycler: Resolving bacterial genome assemblies from short and long sequencing reads*.  
  PLOS Computational Biology 13(6): e1005595.

- **Plassembler**  
  Bouras G et al. (2023). *Plassembler: A hybrid assembly pipeline for accurate plasmid reconstruction*.  
  Microbial Genomics.

- **CheckM2**  
  Chklovski A et al. (2023). *CheckM2: a rapid, scalable and accurate tool for assessing microbial genome quality*.  
  Nature Methods.

- **QUAST**  
  Gurevich A et al. (2013). *QUAST: quality assessment tool for genome assemblies*.  
  Bioinformatics 29(8): 1072–1075.

- **BUSCO**  
  Manni M et al. (2021). *BUSCO Update: from single-copy orthologs to gene markers*.  
  Molecular Biology and Evolution.

- **Prokka**  
  Seemann T. (2014). *Prokka: rapid prokaryotic genome annotation*.  
  Bioinformatics 30(14): 2068–2069.

- **Bakta**  
  Schwengers O et al. (2021). *Bakta: rapid and standardized annotation of bacterial genomes*.  
  Nucleic Acids Research.

- **Abricate**  
  Seemann T.  
  https://github.com/tseemann/abricate

- **geNomad**  
  Camargo AP et al. (2023). *geNomad: identification of mobile genetic elements*.  
  Nature Biotechnology.

---

## Citation of This Pipeline

If you use or adapt this pipeline, please cite it as:

> Hybrid Genome Assembly and Analysis Pipeline  
> Illumina + Oxford Nanopore sequencing  
> Developed with training support from Codanics.
