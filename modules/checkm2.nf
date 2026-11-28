// STEP 4a - Completeness and contamination (CheckM2)
//
// What it does : Estimates how much of the expected genome is present
//                (completeness) and how much sequence looks foreign or
//                duplicated (contamination).
// Why          : The standard first check of a bacterial genome. A good
//                genome is above 95% complete and below 5% contaminated.
// Goes in      : sample name, kind of assembly, assembly.fasta, and the
//                CheckM2 database file
// Comes out    : a folder with quality_report.tsv
// Used next by : PLOTS (Figure 1 and Figure 8)
// Bash version : 05_genome_quality_assessment.sh

process CHECKM2 {
    tag "${sample} ${kind}"
    conda 'bioconda::checkm2=1.1.0'

    publishDir path: { "${params.outdir}/${sample}/quality/checkm2" }, mode: 'copy'

    input:
    tuple val(sample), val(kind), path(assembly)
    path db

    output:
    // The folder is named without the "01_" prefix (short_only, long_only,
    // hybrid), as in the bash pipeline, so the plot scripts find it.
    tuple val(sample), path("${kind.substring(3)}"), emit: dir

    script:
    def label = kind.substring(3)
    """
    checkm2 predict \\
        --threads ${task.cpus} \\
        --allmodels \\
        --force \\
        --database_path ${db} \\
        --input ${assembly} \\
        --output-directory ${label}
    """

    stub:
    def label = kind.substring(3)
    """
    mkdir ${label}
    touch ${label}/quality_report.tsv
    """
}
