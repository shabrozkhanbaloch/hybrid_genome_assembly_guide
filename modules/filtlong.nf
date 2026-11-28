// STEP 2b - Filter the long reads (Filtlong)
//
// What it does : Throws away long reads shorter than 1000 bp, then throws
//                away the worst 10% of the remaining bases.
// Why          : Very short and very poor Nanopore reads add errors without
//                helping to join contigs.
// Goes in      : sample name, one raw long-read FASTQ file
// Comes out    : <sample>_long_filtered.fastq.gz
// Used next by : NANOPLOT_FILTERED (QC), CANU (error correction), COVERAGE
//                (read depth), PLASSEMBLER (plasmids)
// Bash version : 03_process_reads.sh
// Settings     : --min_length 1000 --keep_percent 90, as in Tufail et al. 2026
//
// The output is called "_long_filtered" and not "_long" (the bash name)
// because the raw input file is often already called <sample>_long.fastq.gz,
// and input and output sit in the same task folder.

process FILTLONG {
    tag "${sample}"
    conda 'bioconda::filtlong=0.3.1'

    publishDir path: { "${params.outdir}/${sample}/processed_reads/long_reads" }, mode: 'copy'

    input:
    tuple val(sample), path(long_reads)

    output:
    tuple val(sample), path("${sample}_long_filtered.fastq.gz"), emit: reads

    script:
    """
    filtlong \\
        --min_length 1000 \\
        --keep_percent 90 \\
        ${long_reads} \\
        | gzip > ${sample}_long_filtered.fastq.gz
    """

    stub:
    """
    touch ${sample}_long_filtered.fastq.gz
    """
}
