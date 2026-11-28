// =============================================================================
// Hybrid genome assembly pipeline (Nextflow)
// =============================================================================
//
// PURPOSE
//   Take Illumina short reads and Nanopore long reads of a bacterial isolate
//   and produce a finished, quality-checked, annotated genome, with its
//   plasmids, resistance genes and prophages, and summary figures.
//   This is the Nextflow version of the bash scripts in this repository
//   (01_... to 09_..., run_pipeline.sh) and gives the same results.
//
// WHAT YOU GET, per sample, under <outdir>/<sample>/
//   qc_before/        quality reports of the raw reads
//   processed_reads/  trimmed short reads, filtered and corrected long reads
//   qc_after/         quality reports of the processed reads
//   assembly/         three assemblies: short-only, long-only, hybrid
//   quality/          CheckM2, QUAST, BUSCO and read depth
//   annotation/       genes, from Prokka and Bakta
//   plasmids/         plasmids from Plassembler
//   amr/              resistance and virulence genes from Abricate
//   prophage/         viruses, prophages and plasmid calls from geNomad
//   figures/          Figure1 ... Figure8
//
// HOW TO RUN
//   nextflow run main.nf --samplesheet samplesheet.csv -params-file params.yaml -resume
//
//   samplesheet.csv  one row per sample (see samplesheet.example.csv)
//   params.yaml      where the databases are (see params.example.yaml)
//   -resume          skip every step that already finished
//
// THE FLOW
//
//   short reads --+--> FASTQC --> MULTIQC
//                 +--> FASTP ----------------+
//                                            +--> UNICYCLER --> 3 assemblies
//   long reads ---+--> NANOPLOT_RAW          |        |
//                 +--> FILTLONG --> CANU ----+        +--> CHECKM2, QUAST, BUSCO
//                          |                          +--> PROKKA, BAKTA
//                          +--> NANOPLOT_FILTERED     +--> COVERAGE
//                                                     +--> ABRICATE, GENOMAD
//   FASTP + FILTLONG --> PLASSEMBLER --> plasmids ------> ABRICATE, GENOMAD
//
//   everything above --> PLOTS --> figures
//
// HOW TO READ THIS FILE
//   "include" brings in a process from the modules/ folder; each module file
//   explains its own tool. Start with modules/fastp.nf, the annotated example.
//
//   A "channel" is a queue of items moving between steps - usually one item
//   per sample. The words used on channels below:
//     map        change the shape of each item
//     join       put two channels side by side, matching by sample name
//     mix        pour several channels into one
//     filter     keep only the items that pass a test
//     groupTuple collect all items of one sample into a single item
//
//   Nothing here says in which order to run things. Nextflow works that out
//   from who needs whose output, and runs independent steps at the same time.
// =============================================================================

// The tools, one file each. NANOPLOT is included twice under two names
// ("as"), because it is used on the raw and on the filtered long reads.
include { FASTQC                        } from './modules/fastqc'
include { MULTIQC                       } from './modules/multiqc'
include { NANOPLOT as NANOPLOT_RAW      } from './modules/nanoplot'
include { NANOPLOT as NANOPLOT_FILTERED } from './modules/nanoplot'
include { FASTP                         } from './modules/fastp'
include { FILTLONG                      } from './modules/filtlong'
include { CANU                          } from './modules/canu'
include { UNICYCLER                     } from './modules/unicycler'
include { CHECKM2                       } from './modules/checkm2'
include { QUAST                         } from './modules/quast'
include { BUSCO                         } from './modules/busco'
include { COVERAGE                      } from './modules/coverage'
include { PROKKA                        } from './modules/prokka'
include { BAKTA                         } from './modules/bakta'
include { PLASSEMBLER                   } from './modules/plassembler'
include { ABRICATE                      } from './modules/abricate'
include { GENOMAD                       } from './modules/genomad'
include { PLOTS                         } from './modules/plots'

workflow {
    // ------------------------------------------------------------------
    // Inputs
    // ------------------------------------------------------------------
    // Stop at once, with a clear message, if a required setting is missing.
    def required = ['samplesheet', 'checkm2_db', 'busco_downloads', 'bakta_db', 'plassembler_db', 'genomad_db']
    def missing = required.findAll { name -> !params[name] }
    if( missing ) {
        error "Missing settings: ${missing.join(', ')}. Give them on the command line (--name value) or in a params file (see params.example.yaml)."
    }

    // The databases and the plotting scripts, as files. checkIfExists stops
    // the run before it starts if a path is wrong.
    def checkm2_db      = file(params.checkm2_db, checkIfExists: true)
    def busco_downloads = file(params.busco_downloads, checkIfExists: true)
    def bakta_db        = file(params.bakta_db, checkIfExists: true)
    def plassembler_db  = file(params.plassembler_db, checkIfExists: true)
    def genomad_db      = file(params.genomad_db, checkIfExists: true)
    def plot_scripts    = file("${projectDir}/11_plots/scripts", checkIfExists: true)

    // Read the samplesheet. splitCsv turns the file into one item per row,
    // so samples_ch holds one item per sample.
    samples_ch = channel
        .fromPath(params.samplesheet, checkIfExists: true)
        .splitCsv(header: true)

    // Three views of the samplesheet, each in the shape a process expects:
    //   short_reads_ch  (sample, R1, R2)
    //   long_reads_ch   (sample, long reads)
    //   genome_size_ch  (sample, genome size)
    short_reads_ch = samples_ch.map { row ->
        tuple(
            row.sample,
            file(row.short_1, checkIfExists: true),
            file(row.short_2, checkIfExists: true)
        )
    }

    long_reads_ch = samples_ch.map { row ->
        tuple(row.sample, file(row.long, checkIfExists: true))
    }

    genome_size_ch = samples_ch.map { row ->
        tuple(row.sample, row.genome_size)
    }

    // ------------------------------------------------------------------
    // QC of the raw reads
    // ------------------------------------------------------------------
    // FASTQC.out.report is the output of FASTQC; passing it to MULTIQC is
    // what makes MULTIQC run after FASTQC.
    FASTQC(short_reads_ch)
    MULTIQC(FASTQC.out.report)
    NANOPLOT_RAW(long_reads_ch)

    // ------------------------------------------------------------------
    // Read processing
    // ------------------------------------------------------------------
    // Short reads: trim and de-duplicate.
    FASTP(short_reads_ch)

    // Long reads: filter, then QC and error correction side by side.
    FILTLONG(long_reads_ch)
    NANOPLOT_FILTERED(FILTLONG.out.reads)

    // Canu also needs the genome size, so match it to the reads by sample name.
    canu_input_ch = FILTLONG.out.reads.join(genome_size_ch)
    CANU(canu_input_ch)

    // ------------------------------------------------------------------
    // Assembly: three kinds per sample, one process
    // ------------------------------------------------------------------
    // Build the three inputs for UNICYCLER from the processed reads.
    // [] means "no reads of this type".
    short_only_ch = FASTP.out.reads.map { sample, r1, r2 ->
        tuple(sample, '01_short_only', [r1, r2], [])
    }
    long_only_ch = CANU.out.reads.map { sample, long_reads ->
        tuple(sample, '02_long_only', [], long_reads)
    }
    hybrid_ch = FASTP.out.reads.join(CANU.out.reads).map { sample, r1, r2, long_reads ->
        tuple(sample, '03_hybrid', [r1, r2], long_reads)
    }

    // mix puts the three kinds into one channel, so UNICYCLER runs three
    // times per sample.
    UNICYCLER(short_only_ch.mix(long_only_ch, hybrid_ch))

    // (sample, kind, assembly.fasta) for all three kinds
    assemblies_ch = UNICYCLER.out.assembly

    // Only the short-only or only the hybrid assembly, as (sample, assembly.fasta).
    // A name starting with _ marks a value that is not used in that line.
    short_asm_ch = assemblies_ch
        .filter { _sample, kind, _fasta -> kind == '01_short_only' }
        .map { sample, _kind, fasta -> tuple(sample, fasta) }
    hybrid_asm_ch = assemblies_ch
        .filter { _sample, kind, _fasta -> kind == '03_hybrid' }
        .map { sample, _kind, fasta -> tuple(sample, fasta) }

    // ------------------------------------------------------------------
    // Assembly quality and annotation, on all three assemblies
    // ------------------------------------------------------------------
    // These five do not depend on each other, so they run at the same time.
    CHECKM2(assemblies_ch, checkm2_db)
    QUAST(assemblies_ch)
    BUSCO(assemblies_ch, busco_downloads)
    PROKKA(assemblies_ch)
    BAKTA(assemblies_ch, bakta_db)

    // ------------------------------------------------------------------
    // Read depth: three read-to-assembly mappings per sample
    // ------------------------------------------------------------------
    // Each item: (sample, group, name, minimap2 preset, assembly, reads).
    // "sr" is the preset for short reads, "map-ont" for Nanopore reads.
    short_vs_short_ch = short_asm_ch.join(FASTP.out.reads).map { sample, fasta, r1, r2 ->
        tuple(sample, 'short_reads', 'short_vs_short', 'sr', fasta, [r1, r2])
    }
    short_vs_hybrid_ch = hybrid_asm_ch.join(FASTP.out.reads).map { sample, fasta, r1, r2 ->
        tuple(sample, 'short_reads', 'short_vs_hybrid', 'sr', fasta, [r1, r2])
    }
    long_vs_hybrid_ch = hybrid_asm_ch.join(FILTLONG.out.reads).map { sample, fasta, long_reads ->
        tuple(sample, 'long_reads', 'long_vs_hybrid', 'map-ont', fasta, long_reads)
    }

    COVERAGE(short_vs_short_ch.mix(short_vs_hybrid_ch, long_vs_hybrid_ch))

    // ------------------------------------------------------------------
    // Plasmids, resistance genes, prophages
    // ------------------------------------------------------------------
    // Plassembler needs the short and the long reads of the same sample.
    PLASSEMBLER(FASTP.out.reads.join(FILTLONG.out.reads), plassembler_db)

    // Samples without plasmids are dropped here.
    plasmid_fasta_ch = PLASSEMBLER.out.fasta.filter { _sample, fasta -> fasta.size() > 0 }

    // The hybrid assembly and the plasmids go through the same two tools.
    screen_ch = hybrid_asm_ch
        .map { sample, fasta -> tuple(sample, 'assembly_level', fasta) }
        .mix(plasmid_fasta_ch.map { sample, fasta -> tuple(sample, 'plasmid_level', fasta) })

    ABRICATE(screen_ch)
    GENOMAD(screen_ch, genomad_db)

    // ------------------------------------------------------------------
    // Figures: collect every result of a sample, then plot
    // ------------------------------------------------------------------
    // groupTuple turns three (sample, folder) items into one
    // (sample, [folder, folder, folder]); join puts the lists side by side.
    plots_input_ch = UNICYCLER.out.dir.groupTuple()
        .join(CHECKM2.out.dir.groupTuple())
        .join(QUAST.out.dir.groupTuple())
        .join(BUSCO.out.dir.groupTuple())
        .join(COVERAGE.out.dir.groupTuple())
        .join(ABRICATE.out.dir.groupTuple())
        .join(GENOMAD.out.dir.groupTuple())

    PLOTS(plots_input_ch, plot_scripts)
}
