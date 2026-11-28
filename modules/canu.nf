// STEP 2d - Correct errors in the long reads (Canu)
//
// What it does : Compares the long reads with each other, fixes sequencing
//                errors, and trims unsupported read ends. It stops there; it
//                does not assemble.
// Why          : The paper found Canu-corrected reads + Unicycler gave the
//                best and most consistent hybrid assemblies.
// Goes in      : sample name, filtered long reads, expected genome size
//                (for example 5.4m - from the samplesheet)
// Comes out    : <sample>_long_corrected.fasta.gz
// Used next by : UNICYCLER only
// Bash version : 03_process_reads.sh
// Settings     : maxInputCoverage=100 stopAfter=trimming, as in Tufail et al. 2026
//
// Canu writes FASTA (no quality scores). Tools that need quality scores
// (COVERAGE, PLASSEMBLER) therefore use the Filtlong FASTQ instead.
//
// This is the slowest step before assembly (about 35 minutes for a 5 Mb
// genome on 14 cores).

process CANU {
    tag "${sample}"
    conda 'bioconda::canu=2.2'

    publishDir path: { "${params.outdir}/${sample}/processed_reads/long_reads" }, mode: 'copy'

    input:
    tuple val(sample), path(long_reads), val(genome_size)

    output:
    tuple val(sample), path("${sample}_long_corrected.fasta.gz"), emit: reads

    script:
    """
    canu \\
        -p ${sample} \\
        -d canu_out \\
        genomeSize=${genome_size} \\
        maxInputCoverage=100 \\
        stopAfter=trimming \\
        useGrid=false \\
        maxThreads=${task.cpus} \\
        -nanopore ${long_reads}

    cp canu_out/${sample}.trimmedReads.fasta.gz ${sample}_long_corrected.fasta.gz
    """

    stub:
    """
    touch ${sample}_long_corrected.fasta.gz
    """
}
