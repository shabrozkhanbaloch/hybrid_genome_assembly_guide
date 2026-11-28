// STEP 5a - Find and name the genes (Prokka)
//
// What it does : Predicts genes, rRNAs and tRNAs in the assembly and gives
//                them names and functions.
// Why          : Turns a raw DNA sequence into a list of genes that can be
//                studied. Prokka is fast and widely used.
// Goes in      : sample name, kind of assembly, assembly.fasta
// Comes out    : a folder with GFF, GenBank, protein and nucleotide files
// Used next by : nothing in the pipeline - these are final results
// Bash version : 06_genome_annotation.sh

process PROKKA {
    tag "${sample} ${kind}"
    conda 'bioconda::prokka=1.15.6'

    publishDir path: { "${params.outdir}/${sample}/annotation/prokka" }, mode: 'copy'

    input:
    tuple val(sample), val(kind), path(assembly)

    output:
    tuple val(sample), path("${kind}"), emit: dir

    script:
    """
    prokka \\
        --outdir ${kind} \\
        --prefix ${kind} \\
        --kingdom Bacteria \\
        --addgenes \\
        --cpus ${task.cpus} \\
        --force \\
        ${assembly}
    """

    stub:
    """
    mkdir ${kind}
    touch ${kind}/${kind}.gff
    """
}
