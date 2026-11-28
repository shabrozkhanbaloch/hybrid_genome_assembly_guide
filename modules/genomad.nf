// STEP 8 - Find viruses, prophages and plasmid sequences (geNomad)
//
// What it does : Classifies each sequence as chromosome, plasmid or virus,
//                and finds prophages (viruses integrated in the chromosome).
// Why          : Prophages and plasmids are the mobile parts of a genome;
//                this is an independent check on the Plassembler result.
// Goes in      : sample name, a level ("assembly_level" or "plasmid_level",
//                as in ABRICATE), a FASTA file, and the geNomad database
// Comes out    : a folder named after the level, with summary tables for
//                viruses and plasmids
// Used next by : PLOTS (Figure 7)
// Bash version : 09_genomad.sh

process GENOMAD {
    tag "${sample} ${level}"
    conda 'bioconda::genomad=1.8.1'

    publishDir path: { "${params.outdir}/${sample}/prophage" }, mode: 'copy'

    input:
    tuple val(sample), val(level), path(fasta)
    path db

    output:
    tuple val(sample), path("${level}"), emit: dir

    script:
    // Same folder layout as 09_genomad.sh.
    def out = level == 'assembly_level' ? 'assembly_level' : "plasmid_level/${fasta.baseName}"
    """
    mkdir -p ${level}

    genomad end-to-end \\
        --cleanup \\
        --splits 8 \\
        ${fasta} \\
        ${out} \\
        ${db} \\
        --threads ${task.cpus}
    """

    stub:
    def out = level == 'assembly_level' ? 'assembly_level' : "plasmid_level/${fasta.baseName}"
    """
    mkdir -p ${out}/${fasta.baseName}_summary
    touch ${out}/${fasta.baseName}_summary/${fasta.baseName}_virus_summary.tsv
    """
}
