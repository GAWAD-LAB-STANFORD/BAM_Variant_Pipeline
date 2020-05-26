#!/bin/bash
#
#SBATCH --job-name=pipeline_control
#SBATCH --mem=15GB
#SBATCH --cpus-per-task=1
#SBATCH --time=6-00:00:00
#SBATCH --partition=cgawad

START_TIME=$(date +%s)
PIPELINE_DIR="$( cd "$( dirname "$0" )" && pwd )"
HELP="\
Purpose: \n\t\
    This pipeline is built to call Indels and SNPs from Whole Genome or Exome Sequencing BAM files for hg38, hg19, or b37  \n\n\
Get detailed help from the submit_all.sh script: \n\t\
    sh ${PIPELINE_DIR}/submit_all.sh --help \n\n\
For more information, read the README.md"
PIPELINE_DIR=


# Reads in command line option arguments and assigns them to variables
GENOME_VERSION="hg38"
BAM_REGEX=".*.bam"
SAMPLE_SET=0
EXOME=0
while [ "$1" != "" ]; do
    case $1 in
        -h | --help )           echo -e $HELP
                                exit 0
                                ;;
        --bam_regex )           shift
                                BAM_REGEX=$1
                                ;;
        --err_out_dir )         shift
                                STD_ERR_OUT_DIR=$1
                                ;;
        -b | --bam_dir )        shift
                                BAM_DIR=$1
                                ;;
        -r | --results_dir )    shift
                                RESULTS_DIR=$1
                                ;;
        -p | --project )        shift
                                PROJECT=$1
                                ;;
        -d | --pipeline_dir )   shift
                                PIPELINE_DIR=$1
                                ;;
        -v | --genome_version ) shift
                                GENOME_VERSION=$1
                                ;;
        --sample_set )          SAMPLE_SET=1
                                ;;
        --exome )               EXOME=1
                                ;;
    esac
    shift
done
SCRIPT_DIR="${PIPELINE_DIR}/scripts"
ANNOVAR_DIR="/oak/stanford/groups/cgawad/Reference_Files/ANNOVAR"
REFERENCE_DIR="/oak/stanford/groups/cgawad/Reference_Files/GATK_Resource_Bundle_${GENOME_VERSION}"
if [ $GENOME_VERSION = "hg19" ]; then
    INTERVALS_STRING="chr1_chr2_chr3_chr4_chr5_chr6_chr7_chr8_chr9_chr10_chr11_chr12_chr13_chr14_chr15_chr16_chr17_chr18_chr19_chr20_chr21_chr22_chrX_chrY_chrM"
    REF_FASTA="${REFERENCE_DIR}/ucsc.hg19.fasta"
    DBSNP_VCF="${REFERENCE_DIR}/dbsnp_138.hg19.vcf.gz"
    EXOME_TARGETS_INTERVAL_LIST="not_made"
elif [ $GENOME_VERSION = "b37" ]; then
    INTERVALS_STRING="1_2_3_4_5_6_7_8_9_10_11_12_13_14_15_16_17_18_19_20_21_22_X_Y_MT"
    REF_FASTA="${REFERENCE_DIR}/human_g1k_v37.fasta"
    DBSNP_VCF="${REFERENCE_DIR}/dbsnp_138.b37.vcf.gz"
    EXOME_TARGETS_INTERVAL_LIST="not_made"
elif [ $GENOME_VERSION = "hg38" ]; then
    INTERVALS_STRING="chr1_chr2_chr3_chr4_chr5_chr6_chr7_chr8_chr9_chr10_chr11_chr12_chr13_chr14_chr15_chr16_chr17_chr18_chr19_chr20_chr21_chr22_chrX_chrY_chrM"
    REF_FASTA="${REFERENCE_DIR}/Homo_sapiens_assembly38.fasta"
    DBSNP_VCF="${REFERENCE_DIR}/Homo_sapiens_assembly38.dbsnp138.vcf.gz"
    EXOME_TARGETS_INTERVAL_LIST="${REFERENCE_DIR}/xgen-exome-research-panel-targets_grch38_5col.interval_list"
else
    echo "That genome version is not supported. Use -h/--help options for assistance. Exiting with code 1"
    exit 1
fi


# Ensure variables are set, set undefined variables, and enter results directory
if [ -z $BAM_DIR ] || [ -z $RESULTS_DIR ] || [ -z $PROJECT ] || [ -z $PIPELINE_DIR ]; then
    echo "Variables not supplied correctly. Use -h/--help options for assistance. Exiting with code 1"
    exit 1
fi
echo -e "START: $(date)\nBAM Variant Pipeline\nErr out dir: $STD_ERR_OUT_DIR\nBam dir: $BAM_DIR\n\
Bam regex: $BAM_REGEX\nResults dir: $RESULTS_DIR\nProject: $PROJECT\nGenome version: $GENOME_VERSION"
cd $RESULTS_DIR
if [ $SAMPLE_SET -eq 1 ]; then
    echo "Running in Sample set mode - will not delete intermediate files"
fi
if [ $EXOME -eq 1 ]; then
    INTERVAL_LIST=$EXOME_TARGETS_INTERVAL_LIST
    echo "Running in Exome mode"
else
    INTERVAL_LIST=
    echo "Running in Whole Genome mode"
fi


ml biology samtools


SAMPLE_ARRAY=( $(find ${BAM_DIR}/ -maxdepth 1 -regextype sed -regex ".*/${BAM_REGEX}" -exec basename {} \; | sed "s/.bam//") )
if [ ${#SAMPLE_ARRAY[@]} -eq 0 ]; then
    echo "No BAM files found in the sample directory. Exiting with code 1"
    exit 1
else
    echo -e "Number of samples: ${#SAMPLE_ARRAY[@]}\nSamples: ${SAMPLE_ARRAY[@]}"
fi


echo "### Indexing BAMs ### - START: $(date)"
SAMPLES_STRING=$( IFS=$':'; echo "${SAMPLE_ARRAY[*]}" )
JOB_COUNT=${#SAMPLE_ARRAY[@]}
echo "Call variant jobs to run: $JOB_COUNT"
INDEX_JOB=$(sbatch --parsable --wait -e $STD_ERR_OUT_DIR/%A_%a_%x.err -o $STD_ERR_OUT_DIR/%A_%a_%x.out \
    --array=1-$JOB_COUNT ${SCRIPT_DIR}/1_index_bam.sh $BAM_DIR $SAMPLES_STRING)
echo "Submitted batch job $INDEX_JOB"
for SAMPLE in ${SAMPLE_ARRAY[@]}; do
    if [ ! -f ${BAM_DIR}/${SAMPLE}.bam.bai ]; then
        echo "${SAMPLE}.bam.bai not found. Indexing failed. Exiting with code 1"
        exit 1
    fi
done
rm ${STD_ERR_OUT_DIR}/${INDEX_JOB}*1_index_bam.out ${STD_ERR_OUT_DIR}/${INDEX_JOB}*1_index_bam.err
echo "### Indexing BAMs ### - END: $(date)"


echo "### Calling variants ### - START: $(date)"
INTERVAL_ARRAY=( $(echo $INTERVALS_STRING | sed 's/_/ /g') )
JOB_COUNT=$(echo ${#SAMPLE_ARRAY[@]} ${#INTERVAL_ARRAY[@]} | awk '{ print $1 * $2 }')
echo "Call variant jobs to run: $JOB_COUNT"
CALLER_JOB=$(sbatch --dependency=afterok:$INDEX_JOB --parsable --wait -e $STD_ERR_OUT_DIR/%A_%a_%x.err -o $STD_ERR_OUT_DIR/%A_%a_%x.out \
    --array=1-$JOB_COUNT ${SCRIPT_DIR}/2_call_variants.sh $RESULTS_DIR $BAM_DIR $SAMPLES_STRING $INTERVALS_STRING $REF_FASTA $INTERVAL_LIST)
echo "Submitted batch job $CALLER_JOB"
for SAMPLE in ${SAMPLE_ARRAY[@]}; do
    if [ $(ls ${SAMPLE}*.g.vcf.gz | wc -l) -lt $((${#INTERVAL_ARRAY[@]} - 1)) ]; then
        echo "$(ls ${SAMPLE}*.g.vcf.gz | wc -l) gVCFs found for $SAMPLE but expected at least $((${#INTERVAL_ARRAY[@]} - 1))"
        echo "Exiting with code 1"
        exit 1
    elif [ $(samtools view -c ${SAMPLE}.${INTERVAL_ARRAY[0]}.bam) -eq 0 ]; then
        echo "${SAMPLE}.${INTERVAL_ARRAY[0]}.bam is empty, indicating samtools may have run out of memory"
        echo "Exiting with code 1"
        exit 1
    fi
    for INTERVAL in ${INTERVAL_ARRAY[@]}; do
        rm ${SAMPLE}.${INTERVAL}.bam ${SAMPLE}.${INTERVAL}.bam.bai
    done
done
rm ${STD_ERR_OUT_DIR}/${CALLER_JOB}*2_call_variants.out ${STD_ERR_OUT_DIR}/${CALLER_JOB}*2_call_variants.err
echo "### Calling variants ### - END: $(date)"


echo "### Combining sample gVCFs by genomic interval and genotyping ### - START: $(date)"
INTERVAL_ARRAY=( $(echo $INTERVALS_STRING | sed 's/_/ /g') )
SAMPLE_ARRAY=( $(ls *.${INTERVAL_ARRAY[0]}.g.vcf.gz | sed "s/.${INTERVAL_ARRAY[0]}.g.vcf//") )
JOB_COUNT=${#INTERVAL_ARRAY[@]}
echo -e "Genotyper jobs to run: $JOB_COUNT\nIntervals: ${INTERVAL_ARRAY[@]}\nAll samples to process: ${SAMPLE_ARRAY[@]}"
GENO_JOB=$(sbatch --dependency=afterok:$CALLER_JOB --parsable --wait -e $STD_ERR_OUT_DIR/%A_%a_%x.err \
    -o $STD_ERR_OUT_DIR/%A_%a_%x.out --array=1-$JOB_COUNT ${SCRIPT_DIR}/3_compare_variants.sh \
    $PROJECT $REF_FASTA $RESULTS_DIR $DBSNP_VCF $INTERVALS_STRING)
echo "Submitted batch job $GENO_JOB"
if [ $(ls *.merged.vcf.gz | wc -l) -ge $(($JOB_COUNT - 1)) ]; then
    rm ${STD_ERR_OUT_DIR}/${GENO_JOB}*3_compare_variants.out ${STD_ERR_OUT_DIR}/${GENO_JOB}*3_compare_variants.err
else
    echo "$(ls *.merged.vcf.gz | wc -l) merged VCF files found but expected at least $(($JOB_COUNT - 1)). Exiting with code 1"
    exit 1
fi
echo "### Combining sample gVCFs by genomic interval and genotyping ### - END: $(date)"


echo "### Processing variants ### - START: $(date)"
sbatch --dependency=afterok:$GENO_JOB --wait -e $STD_ERR_OUT_DIR/%A_%x.err -o $STD_ERR_OUT_DIR/%A_%x.out \
    ${SCRIPT_DIR}/4_process_variants.sh $RESULTS_DIR $PROJECT $PIPELINE_DIR $INTERVALS_STRING \
    $GENOME_VERSION $REFERENCE_DIR $ANNOVAR_DIR $EXOME
echo "### Processing variants ### - END: $(date)"


if [ ! -f ${PROJECT}.merged.vcf.gz ]; then
    echo "${PROJECT}.merged.vcf.gz file not found. Exiting with code 1"
    exit 1
elif [ $SAMPLE_SET -eq 0 ]; then
    for INTERVAL in ${INTERVAL_ARRAY[@]}; do
        rm *.${INTERVAL}.g.vcf.gz*
    done
fi


echo -e "END: $(date)\nRuntime: $(($(date +%s)-$START_TIME)) seconds"