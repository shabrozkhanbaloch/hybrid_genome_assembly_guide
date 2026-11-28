// STEP 1b - One summary page for the FastQC reports (MultiQC)
//
// What it does : Reads the FastQC reports of a sample and builds a single
//                HTML page from them.
// Why          : One page is quicker to check than several separate reports.
// Goes in      : sample name, the "fastqc" folder made by FASTQC
// Comes out    : a "multiqc" folder with multiqc_report.html
// Used next by : nothing - this is a report for a person to read
// Bash version : 02_qc_reads_before_processing.sh

process MULTIQC {
    tag "${sample}"
    conda 'bioconda::multiqc=1.33'

    publishDir path: { "${params.outdir}/${sample}/qc_before/short_reads" }, mode: 'copy'

    input:
    tuple val(sample), path(fastqc_dir)

    output:
    path "multiqc", emit: report

    script:
    """
    multiqc ${fastqc_dir} -o multiqc -p
    """

    stub:
    """
    mkdir multiqc
    touch multiqc/multiqc_report.html
    """
}
