// STEP 4d - Read depth along the assembly (minimap2 + samtools)
//
// What it does : Maps reads back onto an assembly and counts how many reads
//                cover each position.
// Why          : Even depth means the assembly is supported by the reads
//                everywhere. Contigs with much higher depth than the
//                chromosome are often plasmids; dips can mark weak regions.
// Goes in      : sample name, a group (short_reads or long_reads), a name
//                for the comparison, the minimap2 preset, an assembly, reads
// Comes out    : a folder named after the comparison with aln.bam (the
//                alignments) and depth.txt (depth at every position)
// Used next by : PLOTS (Figure 5)
// Bash version : 05a_coverage_analysis.sh
//
// main.nf runs this three times per sample:
//   short_vs_short   short reads on the short-only assembly
//   short_vs_hybrid  short reads on the hybrid assembly
//   long_vs_hybrid   long reads on the hybrid assembly

process COVERAGE {
    tag "${sample} ${name}"
    conda 'bioconda::minimap2=2.30 bioconda::samtools=1.23'

    publishDir path: { "${params.outdir}/${sample}/quality/coverage/${group}" }, mode: 'copy'

    input:
    tuple val(sample), val(group), val(name), val(preset), path(assembly), path(reads)

    output:
    tuple val(sample), path("${name}"), emit: dir

    script:
    """
    mkdir ${name}
    minimap2 -ax ${preset} -t ${task.cpus} ${assembly} ${reads} \\
        | samtools sort -o ${name}/aln.bam
    samtools index ${name}/aln.bam
    samtools depth ${name}/aln.bam > ${name}/depth.txt
    """

    stub:
    """
    mkdir ${name}
    touch ${name}/aln.bam ${name}/depth.txt
    """
}
