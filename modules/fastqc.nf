// STEP 1a - Quality report for the RAW short reads (FastQC)
//
// What it does : Looks at the Illumina reads exactly as they came from the
//                sequencer and reports base quality, adapter content, GC
//                content and duplication.
// Why          : To know how good the data is before anything is changed,
//                and to compare with the reads after trimming.
// Goes in      : sample name, R1 file, R2 file (raw short reads)
// Comes out    : a "fastqc" folder with one report per read file
// Used next by : MULTIQC, which turns the reports into one page
// Bash version : 02_qc_reads_before_processing.sh

process FASTQC {
    tag "${sample}"
    conda 'bioconda::fastqc=0.12.1'

    publishDir path: { "${params.outdir}/${sample}/qc_before/short_reads" }, mode: 'copy'

    input:
    tuple val(sample), path(r1), path(r2)

    output:
    tuple val(sample), path("fastqc"), emit: report

    script:
    """
    mkdir fastqc
    fastqc \\
        -t ${task.cpus} \\
        --extract \\
        --svg \\
        -o fastqc \\
        ${r1} ${r2}
    """

    stub:
    """
    mkdir fastqc
    touch fastqc/stub_fastqc.html
    """
}
