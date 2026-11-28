// STEP 6 - Reconstruct plasmids (Plassembler)
//
// What it does : Assembles plasmids from the short and long reads, including
//                small plasmids that a normal assembly can miss.
// Why          : Plasmids often carry resistance genes and move between
//                bacteria, so they are reported separately from the
//                chromosome.
// Goes in      : sample name, trimmed R1 and R2, the Filtlong-filtered long
//                reads (FASTQ - not Canu's FASTA), and the Plassembler database
// Comes out    : a "plasmids" folder; inside it plassembler_plasmids.fasta
//                and plassembler_summary.tsv
// Used next by : ABRICATE and GENOMAD (plasmid level)
// Bash version : 07_plassembler.sh
//
// NOTE ON --no_chromosome: that option tells Plassembler the reads hold no
// chromosome, so it writes the whole genome - chromosome included - into the
// plasmid file. It is not used (here or in 07_plassembler.sh), so the plasmid
// file holds plasmids only, and the "plasmid_level" results of ABRICATE and
// GENOMAD really are about plasmids.
//
// A sample without plasmids gives an empty plasmid FASTA. main.nf drops empty
// files before ABRICATE and GENOMAD; the output is also marked "optional", so
// the pipeline carries on if the file is missing altogether.

process PLASSEMBLER {
    tag "${sample}"
    conda 'bioconda::plassembler=1.8.1'

    publishDir path: { "${params.outdir}/${sample}" }, mode: 'copy'

    input:
    tuple val(sample), path(r1), path(r2), path(long_reads)
    path db

    output:
    tuple val(sample), path("plasmids/plassembler_plasmids.fasta"), optional: true, emit: fasta
    tuple val(sample), path("plasmids"), emit: dir

    // Plassembler checks that Unicycler is installed by reading its version
    // output. Without a TERM setting (cluster jobs, background runs) Unicycler
    // prints warnings there and the check fails, so TERM is given a value.
    script:
    """
    export TERM=\${TERM:-xterm}

    plassembler run \\
        --short_one ${r1} \\
        --short_two ${r2} \\
        --longreads ${long_reads} \\
        --database ${db} \\
        --min_length 1000 \\
        --min_quality 9 \\
        --outdir plasmids \\
        --threads ${task.cpus} \\
        --force
    """

    stub:
    """
    mkdir plasmids
    echo ">stub_plasmid" > plasmids/plassembler_plasmids.fasta
    echo "ACGT" >> plasmids/plassembler_plasmids.fasta
    touch plasmids/plassembler_summary.tsv
    """
}
