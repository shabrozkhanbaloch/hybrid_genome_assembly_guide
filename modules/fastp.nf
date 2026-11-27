// Short-read trimming and deduplication with fastp.
// Same settings as 03_process_reads.sh: -q 30 --dedup (Tufail et al. 2026).

process FASTP {
    tag "${sample}"
    conda 'bioconda::fastp=1.0.1'

    publishDir path: { "${params.outdir}/${sample}/processed_reads/short_reads" }, mode: 'copy', pattern: '*.fastq.gz'
    publishDir path: { "${params.outdir}/${sample}/qc_after/short_reads" }, mode: 'copy', pattern: '*.fastp.*'

    input:
    tuple val(sample), path(r1), path(r2)

    output:
    tuple val(sample), path("${sample}_trimmed_1.fastq.gz"), path("${sample}_trimmed_2.fastq.gz"), emit: reads
    path "${sample}.fastp.json", emit: json
    path "${sample}.fastp.html", emit: html

    script:
    """
    fastp \\
        -i ${r1} \\
        -I ${r2} \\
        -o ${sample}_trimmed_1.fastq.gz \\
        -O ${sample}_trimmed_2.fastq.gz \\
        -q 30 \\
        --dedup \\
        -w ${task.cpus} \\
        -j ${sample}.fastp.json \\
        -h ${sample}.fastp.html
    """

    stub:
    """
    touch ${sample}_trimmed_1.fastq.gz ${sample}_trimmed_2.fastq.gz
    touch ${sample}.fastp.json ${sample}.fastp.html
    """
}
