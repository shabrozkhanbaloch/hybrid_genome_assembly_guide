// STEP 4c - Expected genes present? (BUSCO)
//
// What it does : Searches the assembly for a set of genes that nearly every
//                bacterium has exactly once.
// Why          : A second, independent completeness check. Missing or
//                fragmented genes point to gaps or errors in the assembly.
// Goes in      : sample name, kind of assembly, assembly.fasta, and the
//                folder holding the BUSCO lineage data
// Comes out    : a folder with short_summary*.txt
// Used next by : PLOTS (Figure 2)
// Bash version : 05_genome_quality_assessment.sh
//
// --offline makes BUSCO use the lineage data already on disk instead of
// downloading it again for every task.

process BUSCO {
    tag "${sample} ${kind}"
    conda 'bioconda::busco=5.6.1'

    publishDir path: { "${params.outdir}/${sample}/quality/busco" }, mode: 'copy'

    input:
    tuple val(sample), val(kind), path(assembly)
    path busco_downloads

    output:
    tuple val(sample), path("${kind.substring(3)}"), emit: dir

    script:
    def label = kind.substring(3)
    """
    busco \\
        -i ${assembly} \\
        -l ${params.busco_lineage} \\
        -m genome \\
        -c ${task.cpus} \\
        --out_path . \\
        -o ${label} \\
        --download_path ${busco_downloads} \\
        --offline \\
        --force
    """

    stub:
    def label = kind.substring(3)
    """
    mkdir ${label}
    touch ${label}/short_summary.stub.txt
    """
}
