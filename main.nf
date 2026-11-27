// Hybrid genome assembly pipeline — Nextflow port of the bash scripts.
// Usage: nextflow run main.nf --samplesheet samplesheet.csv

include { FASTP } from './modules/fastp'

workflow {
    if( !params.samplesheet ) {
        error "Please give a samplesheet: --samplesheet samplesheet.csv"
    }

    // One row of the samplesheet = one sample.
    samples_ch = channel
        .fromPath(params.samplesheet, checkIfExists: true)
        .splitCsv(header: true)

    short_reads_ch = samples_ch.map { row ->
        tuple(
            row.sample,
            file(row.short_1, checkIfExists: true),
            file(row.short_2, checkIfExists: true)
        )
    }

    FASTP(short_reads_ch)
}
