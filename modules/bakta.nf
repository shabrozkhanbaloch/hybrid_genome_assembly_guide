// STEP 5b - Find and name the genes (Bakta)
//
// What it does : Same job as Prokka, with a newer and larger database, so
//                more genes get a specific name.
// Why          : Running both gives two annotations to compare; Bakta's is
//                usually the one to report.
// Goes in      : sample name, kind of assembly, assembly.fasta, and the
//                Bakta database folder
// Comes out    : a folder with GFF3, GenBank, protein files and a summary
// Used next by : nothing in the pipeline - these are final results
// Bash version : 06_genome_annotation.sh
//
// AMRFinderPlus is pinned because Bakta's database only works with the
// AMRFinderPlus version it was built for.
// pyhmmer is pinned because Bakta 1.11.4 crashes with pyhmmer 0.12.

process BAKTA {
    tag "${sample} ${kind}"
    conda 'bioconda::bakta=1.11.4 bioconda::ncbi-amrfinderplus=4.2.5 bioconda::pyhmmer=0.11.4'

    publishDir path: { "${params.outdir}/${sample}/annotation/bakta" }, mode: 'copy'

    input:
    tuple val(sample), val(kind), path(assembly)
    path db

    output:
    tuple val(sample), path("${kind}"), emit: dir

    script:
    """
    bakta \\
        ${assembly} \\
        --db ${db} \\
        --threads ${task.cpus} \\
        --verbose \\
        --output ${kind} \\
        --prefix ${kind} \\
        --complete \\
        --force
    """

    stub:
    """
    mkdir ${kind}
    touch ${kind}/${kind}.gff3
    """
}
