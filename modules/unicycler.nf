// STEP 3 - Assemble the genome (Unicycler)
//
// What it does : Builds the genome sequence from the reads.
// Why          : This is the main result of the pipeline. Three assemblies
//                are made per sample so they can be compared:
//                  01_short_only  short reads only   (accurate, many pieces)
//                  02_long_only   long reads only    (few pieces, more errors)
//                  03_hybrid      both together      (THE ASSEMBLY TO USE)
// Goes in      : sample name, the kind of assembly, short reads, long reads.
//                An empty list [] means "no reads of this type", which is
//                how one process covers all three kinds.
// Comes out    : a folder named after the kind, holding assembly.fasta (the
//                contigs), assembly.gfa (the assembly graph, viewable in
//                Bandage to check circular contigs) and unicycler.log
// Used next by : CHECKM2, QUAST, BUSCO, PROKKA, BAKTA (all three kinds),
//                COVERAGE, ABRICATE, GENOMAD (hybrid), PLOTS
// Bash version : 04_genome_assembly.sh
// Settings     : --mode normal --min_fasta_length 1000, as in Tufail et al.
//                2026. Racon polishing is NOT used: the paper found it
//                lowered completeness to 60-80%.
//
// The helper versions (SPAdes, Racon, minimap2 ...) are pinned as well,
// because the assembly depends on them, not only on Unicycler itself.

process UNICYCLER {
    tag "${sample} ${kind}"
    conda 'bioconda::unicycler=0.5.1 bioconda::spades=4.2.0 bioconda::racon=1.5.0 bioconda::minimap2=2.30 bioconda::miniasm=0.3 bioconda::blast=2.17.0 bioconda::samtools=1.23'

    publishDir path: { "${params.outdir}/${sample}/assembly" }, mode: 'copy'

    input:
    tuple val(sample), val(kind), path(short_reads), path(long_reads)

    output:
    tuple val(sample), val(kind), path("${kind}/assembly.fasta"), emit: assembly
    tuple val(sample), path("${kind}"), emit: dir

    script:
    def short_args = short_reads ? "-1 ${short_reads[0]} -2 ${short_reads[1]}" : ''
    def long_args  = long_reads ? "-l ${long_reads}" : ''
    """
    unicycler \\
        ${short_args} \\
        ${long_args} \\
        -o ${kind} \\
        -t ${task.cpus} \\
        --mode normal \\
        --min_fasta_length 1000
    """

    stub:
    """
    mkdir ${kind}
    touch ${kind}/assembly.fasta ${kind}/assembly.gfa
    """
}
