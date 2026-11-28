// STEP 1c and 2c - Quality report for long reads (NanoPlot)
//
// What it does : Reports read lengths, read quality and total yield of
//                Nanopore reads, with plots.
// Why          : Long reads are judged mainly by length and quality. Running
//                this before and after filtering shows what filtering changed.
// Goes in      : sample name, one long-read FASTQ file
// Comes out    : a "nanoplot" folder with the report and plots
// Used next by : nothing - this is a report for a person to read
// Bash version : 02_qc_reads_before_processing.sh and 03_process_reads.sh
//
// This process is used TWICE in main.nf under two names:
//   NANOPLOT_RAW       on the raw long reads
//   NANOPLOT_FILTERED  on the reads after Filtlong
// The code is written once here. Where each copy saves its report is set in
// nextflow.config (look for NANOPLOT_RAW and NANOPLOT_FILTERED).

process NANOPLOT {
    tag "${sample}"
    // plotly is pinned too: NanoPlot 1.46.2 fails with plotly 7.
    conda 'bioconda::nanoplot=1.46.2 conda-forge::plotly=6.5.0'

    input:
    tuple val(sample), path(long_reads)

    output:
    tuple val(sample), path("nanoplot"), emit: report

    script:
    """
    NanoPlot \\
        --fastq ${long_reads} \\
        --outdir nanoplot \\
        --threads ${task.cpus}
    """

    stub:
    """
    mkdir nanoplot
    touch nanoplot/NanoPlot-report.html
    """
}
