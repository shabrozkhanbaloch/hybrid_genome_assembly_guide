// STEP 7 - Search for resistance and virulence genes (Abricate)
//
// What it does : Compares a sequence with four gene databases: NCBI,
//                ResFinder and CARD (antibiotic resistance) and VFDB
//                (virulence factors).
// Why          : To list which resistance genes the isolate carries, and
//                whether they sit on the chromosome or on a plasmid.
// Goes in      : sample name, a level, a FASTA file. The level is
//                "assembly_level" (the hybrid assembly) or "plasmid_level"
//                (the plasmids from Plassembler).
// Comes out    : a folder named after the level with one table per
//                database and one summary table
// Used next by : PLOTS (Figure 6)
// Bash version : 08_abricate.sh

process ABRICATE {
    tag "${sample} ${level}"
    conda 'bioconda::abricate=1.2.0'

    publishDir path: { "${params.outdir}/${sample}/amr" }, mode: 'copy'

    input:
    tuple val(sample), val(level), path(fasta)

    output:
    tuple val(sample), path("${level}"), emit: dir

    script:
    def summary = level == 'assembly_level' ? 'abricate_assembly_summary.tsv' : 'abricate_plasmid_summary.tsv'
    """
    mkdir ${level}
    for db in ncbi resfinder card vfdb; do
        abricate --db \$db ${fasta} > ${level}/abricate_\${db}_${fasta.baseName}.tsv
    done
    abricate --summary ${level}/abricate_*_${fasta.baseName}.tsv > ${level}/${summary}
    """

    stub:
    """
    mkdir ${level}
    touch ${level}/abricate_ncbi_${fasta.baseName}.tsv
    """
}
