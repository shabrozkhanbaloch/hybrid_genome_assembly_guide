// STEP 9 - Draw the figures (Python scripts in 11_plots/scripts)
//
// What it does : Runs the eight plotting scripts on the results of one
//                sample and saves Figure1 ... Figure8 as PNG.
// Why          : The figures summarise the whole run: quality, contiguity,
//                GC content, read depth, resistance genes, mobile elements.
// Goes in      : sample name and the result folders of that sample from
//                UNICYCLER, CHECKM2, QUAST, BUSCO, COVERAGE, ABRICATE and
//                GENOMAD; and the folder with the plotting scripts
// Comes out    : a "figures" folder
// Used next by : nothing - these are final results
// Bash version : run_plots.sh
//
// The plotting scripts were written for the bash pipeline and look for
// files in its folder layout (results/quality/checkm2/hybrid/...). "stageAs"
// places each input at the path the scripts expect, so the scripts are used
// unchanged.

process PLOTS {
    tag "${sample}"
    conda 'conda-forge::matplotlib=3.10.8 conda-forge::pandas=2.3.3 conda-forge::seaborn=0.13.2 conda-forge::scipy=1.15.2 conda-forge::biopython=1.86'

    publishDir path: { "${params.outdir}/${sample}" }, mode: 'copy'

    input:
    tuple val(sample),
        path(assemblies, stageAs: 'results/assembly/*'),
        path(checkm2,    stageAs: 'results/quality/checkm2/*'),
        path(quast,      stageAs: 'results/quality/quast/*'),
        path(busco,      stageAs: 'results/quality/busco/*'),
        path(coverage,   stageAs: 'coverage_in/*'),
        path(amr,        stageAs: 'results/amr/*'),
        path(prophage,   stageAs: 'results/prophage/*')
    path scripts

    output:
    tuple val(sample), path("figures"), emit: figures

    script:
    """
    # Coverage folders go under short_reads/ or long_reads/, by their name.
    mkdir -p results/quality/coverage/short_reads results/quality/coverage/long_reads figures
    for d in coverage_in/*; do
        case \$(basename \$d) in
            short_*) group=short_reads ;;
            *)       group=long_reads ;;
        esac
        ln -s \$(realpath \$d) results/quality/coverage/\$group/
    done

    for script in ${scripts}/0*.py; do
        python \$script --results results --figures figures
    done
    """

    stub:
    """
    mkdir figures
    touch figures/stub.png
    """
}
