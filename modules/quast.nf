// STEP 4b - Assembly statistics (QUAST)
//
// What it does : Counts contigs and measures total length, largest contig,
//                N50 and GC content.
// Why          : Shows how contiguous the assembly is. Fewer contigs and a
//                larger N50 mean a more complete reconstruction.
// Goes in      : sample name, kind of assembly, assembly.fasta
// Comes out    : a folder with report.tsv, transposed_report.tsv and HTML
// Used next by : PLOTS (Figure 3 and Figure 8)
// Bash version : 05_genome_quality_assessment.sh
//
// No reference genome is given, so QUAST cannot report misassemblies.
// A "-" in that column means "not measured", not "zero".

process QUAST {
    tag "${sample} ${kind}"
    // QUAST 5.3.0 still imports distutils, which newer Python no longer has;
    // setuptools below version 81 supplies it.
    conda 'bioconda::quast=5.3.0 conda-forge::python=3.13 conda-forge::setuptools=80.9.0'

    publishDir path: { "${params.outdir}/${sample}/quality/quast" }, mode: 'copy'

    input:
    tuple val(sample), val(kind), path(assembly)

    output:
    tuple val(sample), path("${kind}"), emit: dir

    script:
    """
    quast ${assembly} \\
        -o ${kind} \\
        -t ${task.cpus} \\
        --circos --glimmer --rna-finding \\
        --conserved-genes-finding \\
        --use-all-alignments
    """

    stub:
    """
    mkdir ${kind}
    touch ${kind}/transposed_report.tsv
    """
}
