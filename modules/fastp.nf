// STEP 2a - Trim and de-duplicate the short reads (fastp)
//
// What it does : Removes low-quality bases and adapters from the Illumina
//                reads, and removes duplicate read pairs.
// Why          : The short reads decide the final base accuracy of the
//                assembly, so only good bases should reach the assembler.
// Goes in      : sample name, R1 file, R2 file (raw short reads)
// Comes out    : trimmed R1 and R2, plus a JSON and an HTML report
// Used next by : UNICYCLER (assembly), COVERAGE (read depth), PLASSEMBLER
//                (plasmids)
// Bash version : 03_process_reads.sh
// Settings     : -q 30 --dedup, as in Tufail et al. 2026
//
// THIS FILE IS THE ANNOTATED EXAMPLE. Every other module has the same parts
// in the same order, so the parts are explained once, here.

// A "process" is one job: it takes inputs, runs a command, gives outputs.
// Nextflow runs it once for every item that arrives - here, once per sample.
process FASTP {
    // tag: the label shown in the log, e.g. "FASTP (SRR8893090)".
    tag "${sample}"

    // conda: the software this job needs, with a fixed version so that
    // everyone gets the same result. Nextflow installs it once and reuses it.
    conda 'bioconda::fastp=1.0.1'

    // publishDir: every job runs in its own hidden folder under work/.
    // publishDir copies the files worth keeping to the results folder.
    // "pattern" chooses which files go to which folder. The { } means
    // "work this path out when the job runs", when the sample name is known.
    publishDir path: { "${params.outdir}/${sample}/processed_reads/short_reads" }, mode: 'copy', pattern: '*.fastq.gz'
    publishDir path: { "${params.outdir}/${sample}/qc_after/short_reads" }, mode: 'copy', pattern: '*.fastp.*'

    // input: what one job receives. Here three things travel together (a
    // "tuple"): the sample name (val = a plain value) and two files (path =
    // a file, which Nextflow links into the job's folder).
    input:
    tuple val(sample), path(r1), path(r2)

    // output: the files this job promises to create. If one is missing the
    // job fails, so a broken step can never pass unnoticed. "emit" names an
    // output so the next step can ask for it: FASTP.out.reads.
    // The sample name is passed on with the files, so later steps can match
    // short and long reads of the same sample.
    output:
    tuple val(sample), path("${sample}_trimmed_1.fastq.gz"), path("${sample}_trimmed_2.fastq.gz"), emit: reads
    path "${sample}.fastp.json", emit: json
    path "${sample}.fastp.html", emit: html

    // script: the command itself - the same fastp call as in the bash
    // pipeline. ${...} is filled in by Nextflow; task.cpus is the number of
    // CPUs set for this process in nextflow.config.
    script:
    """
    fastp \\
        -i ${r1} \\
        -I ${r2} \\
        -o ${sample}_trimmed_1.fastq.gz \\
        -O ${sample}_trimmed_2.fastq.gz \\
        -q 30 \\
        --dedup \\
        -w ${task.cpus} \\
        -j ${sample}.fastp.json \\
        -h ${sample}.fastp.html
    """

    // stub: a fake version that only creates empty files. Running the
    // pipeline with -stub tests that all steps connect, in seconds, without
    // running any real tool.
    stub:
    """
    touch ${sample}_trimmed_1.fastq.gz ${sample}_trimmed_2.fastq.gz
    touch ${sample}.fastp.json ${sample}.fastp.html
    """
}
