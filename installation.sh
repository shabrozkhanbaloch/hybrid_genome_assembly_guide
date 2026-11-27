############## Short reads quality checking tools 
echo "Setting up conda environments for short read quality control and multiqc"
# initialize conda for this script
eval "$(conda shell.bash hook)"

# remove previous conda environment if exists
# conda env remove -n 01_short_read_qc -y
# conda env remove -n 02_multiqc -y

# 01_fastqc and fastp
conda create -n 01_short_read_qc -y
conda activate 01_short_read_qc
# for quality check
conda install bioconda::fastqc -y
# for quality check and trimming
conda install bioconda::fastp -y

echo "--------------------------------------------"

echo "Setting up conda environment for multiqc"
# multiqc
conda create -n 02_multiqc -y
conda activate 02_multiqc
conda install bioconda::multiqc -y


################ Long reads quality checking tools
# NanoPlot
# conda env remove -n 03_long_read_qc -y
conda create -n 03a_long_read_nanoplot -y
conda activate 03a_long_read_nanoplot
conda install bioconda::nanoplot -y
pip install 'kaleido>=1.0.0'

conda create -n 03b_long_read_nanofilt -y
conda activate 03b_long_read_nanofilt
conda install -c bioconda nanofilt -y

conda create -n 03c_long_read_filtlong -y
conda activate 03c_long_read_filtlong
conda install bioconda::filtlong -y

# Canu — ONT error correction / trimming before hybrid assembly.
# Required to reproduce Tufail et al. 2026 (10.1128/aem.01306-26);
# the paper's conclusion was that Canu + Unicycler was the best and
# most consistent combination for Bacteroidota.
# NOTE: pin the version. An unpinned "conda install canu" resolves to
# Canu v1.5 (2017) on many channel setups, which does NOT support
# maxInputCoverage and expects -nanopore-raw instead of -nanopore.
# 03_process_reads.sh would then fail.
conda create -n 03d_long_read_canu -c conda-forge -c bioconda "canu=2.2" -y
conda activate 03d_long_read_canu
canu -version   # must report 2.2


### Unicycler
conda create -n 04_unicycler -y
conda activate 04_unicycler
conda install bioconda::unicycler -y
conda install -c bioconda minimap2 samtools -y


# install checkm2 for genome quality assessment
echo "--------------------------------------------"
echo "Setting up conda environment for genome quality assessment using CheckM2"
conda create -n 04a_checkm2 -c bioconda -c conda-forge checkm2 -y
conda activate 04a_checkm2
# check installation
checkm2 -h
# download databases if the commands work use following
# checkm2 database --download
# checkm2 database --download --path /data/databases_important/checkm2_db

#manuall database download
# mkdir -p /data/databases_important/checkm2_db
wget https://zenodo.org/api/records/14897628/files/checkm2_database.tar.gz/content \
    -O /data/databases_important/checkm2_db/checkm2_database.tar.gz
tar -xzvf /data/databases_important/checkm2_db/checkm2_database.tar.gz -C /data/databases_important/checkm2_db/
export CHECKM2DB="/data/databases_important/checkm2_db/CheckM2_database/uniref100.KO.1.dmnd"
# test run
checkm2 testrun

# install QUAST for genome quality assessment
echo "--------------------------------------------"
echo "Setting up conda environment for genome quality assessment using QUAST"
conda env remove -n 04b_quast -y
conda create -n 04b_quast -c bioconda quast -y
# activate environment
conda activate 04b_quast
# check installation
quast --version
# Databases download
# GRIDSS (needed for structural variants detection)
quast-download-gridss
# SILVA 16S rRNA database (needed for reference genome detection in metagenomic datasets)
quast-download-silva
# BUSCO tools and databases (needed for searching BUSCO genes) -- works in Linux only!
quast-download-busco
# download manually but not working
# link https://busco-data.ezlab.org/v5/data/lineages/


# install busco separately for busco analysis
echo "--------------------------------------------"
echo "Setting up conda environment for BUSCO analysis"
conda env remove -n 04c_busco -y
conda create -n 04c_busco -y
conda activate 04c_busco
conda install -c conda-forge -c bioconda busco sepp -y

# check installation
busco --version
busco --list-datasets
# download lineage datasets as per requirement, example for bacteria
# busco --download bacteria_odb12 
# downloaded datasets will be stored in conda env path under /busco_downloads/
echo "--------------------------------------------"
############################################
# Genome QC plotting (CheckM2 + BUSCO + QUAST)
############################################

echo "Setting up conda environment for genome quality plotting (Plotly)"


# create environment
conda create -n 05a_qc_plot python=3.10 -y
conda activate 05a_qc_plot

# core scientific stack
conda install -c conda-forge pandas numpy -y

# plotly for interactive dashboards
conda install -c conda-forge plotly -y


#################################
# Dotplot (MUMmer)

conda create -n dotplot -c bioconda mummer -y
conda activate 05b_dotplot
conda install -y python=3.10 pandas plotly numpy
conda install -c bioconda minimap2 -y


conda activate dotplot

##############################
# GC bias analysis
echo "Setting up conda environment for GC bias analysis"
conda create -n 05c_gc_bias \
  -c bioconda -c conda-forge \
  python=3.10 \
  minimap2 \
  samtools \
  biopython \
  pandas \
  plotly \
  -y



conda activate 05c_gc_bias

conda activate 04_unicycler

minimap2 -ax map-ont \
  05_genome_assembly/03_hybrid/assembly.fasta \
  08_plassembler/plassembler_plasmids.fasta \
| samtools sort -o 06_genome_quality_assessment/coverage/plasmid_vs_hybrid.bam

samtools depth \
  06_genome_quality_assessment/coverage/plasmid_vs_hybrid.bam \
> 06_genome_quality_assessment/coverage/plasmid_vs_hybrid.depth







# genome annotation
echo "Setting up conda environment for genome annotation using Prokka and Bakta"
conda env remove -n 05_genome_annotation -y
conda create -n 05_genome_annotation -c bioconda -c conda-forge prokka bakta -y
conda activate 05_genome_annotation
# check installation
prokka --version
# check prokka databases
prokka --listdb
bakta --version
echo "--------------------------------------------"
## bakta databse download
# bakta_db download --output /data/databases_important/bakta_db --type light
## manual way will end with 4GB
mkdir -p /data/databases_important/bakta_db
wget https://zenodo.org/records/14916843/files/db-light.tar.xz \
    -O /data/databases_important/bakta_db-light.tar.xz
tar -xJvf /data/databases_important/bakta_db-light.tar.xz \
    -C /data/databases_important/bakta_db
rm /data/databases_important/bakta_db-light.tar.xz
# set BAKTA_DB_PATH environment variable
export BAKTA_DB="/data/databases_important/bakta_db/db-light"
# update amrfinderplus database if needed
amrfinder_update --force_update --database /data/databases_important/bakta_db/db-light/amrfinderplus-db
plassembler download --database /data/databases_important/plassembler_db --force

#################################
# 06 Plassembler
#################################
conda create -n 06_plassembler -c bioconda plassembler -y
conda activate 06_plassembler

mkdir -p $BASE_DB/plassembler_db
plassembler download --database $BASE_DB/plassembler_db --force

#################################
# 07 Abricate
#################################
conda create -n 07_abricate -c bioconda abricate -y
conda activate 07_abricate
abricate --setupdb

#################################
# 08 geNomad
#################################
conda create -n 08_genomad -c bioconda genomad -y
conda activate 08_genomad
genomad download-database $BASE_DB/genomad_db

#################################

# create ploting environment
echo "--------------------------------------------"
echo "Setting up conda environment for plotting assembly statistics"

conda create -n 09_plots -y \
  -c conda-forge \
  -c bioconda \
  python=3.10 \
  matplotlib \
  pandas \
  numpy \
  seaborn \
  biopython
conda activate 09_plots



echo "All environments and databases installed successfully."
echo "Hybrid genome assembly pipeline is ready to run."


## Genome classification with GTDB-Tk
conda create -n gtdbtk-2.6.1 -c conda-forge -c bioconda gtdbtk=2.6.1 -y
conda activate gtdbtk-2.6.1

# download GTDB database (approx 140GB)
# making folder for database
mkdir -p /data/databases_important/ext_ssd/gtdbtk_r226_data
# downloading database ~100GB
wget https://data.gtdb.aau.ecogenomic.org/releases/release226/226.0/auxillary_files/gtdbtk_package/full_package/gtdbtk_r226_data.tar.gz \
  -O /data/databases_important/ext_ssd/gtdbtk_r226_data/gtdbtk_r226_data.tar.gz
# extracting database
tar xvzf /data/databases_important/ext_ssd/gtdbtk_r226_data/gtdbtk_r226_data.tar.gz \
    -C /data/databases_important/ext_ssd/gtdbtk_r226_data/gtdbtk_r226_data \
    --strip 1 | tqdm --unit=file \
    --total=307538 \
    --smoothing=0.1 >/dev/null

# setting GTDBTK_DATA_PATH environment variable using conda env config vars
export GTDBTK_DATA_PATH=/data/databases_important/ext_ssd/gtdbtk_r226_data/release226
sed -i 's|GTDBTK_DATA_PATH=.*|GTDBTK_DATA_PATH=/data/databases_important/ext_ssd/gtdbtk_r226_data/release226|' ~/.bashrc
source ~/.bashrc


#conda env config vars set GTDBTK_DATA_PATH="/data/databases_important/ext_ssd/gtdbtk_r226_data/gtdbtk_r226_data"
#conda deactivate
conda activate gtdbtk-2.6.1
# test run
gtdbtk --help
gtdbtk check_install