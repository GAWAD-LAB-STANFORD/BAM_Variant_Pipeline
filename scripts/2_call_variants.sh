#!/bin/bash
#
#SBATCH --job-name=2_call_variants
#SBATCH --mem=15GB
#SBATCH --cpus-per-task=1
#SBATCH --time=23:00:00
#SBATCH --partition=cgawad

START_TIME=$(date +%s)
RESULTS_DIR=$1
BAM_DIR=$2
SAMPLE_ARRAY=( $(echo $3 | sed 's/:/ /g') )
INTERVAL_ARRAY=( $(echo $4 | sed 's/_/ /g') )
REF_FASTA=$5
INTERVAL_LIST=$6

SAMPLE_NUMBER=1
INTERVAL_NUMBER=${SLURM_ARRAY_TASK_ID}
while [ $INTERVAL_NUMBER -gt ${#INTERVAL_ARRAY[@]} ]; do
    SAMPLE_NUMBER=$(($SAMPLE_NUMBER + 1))
    INTERVAL_NUMBER=$(($INTERVAL_NUMBER - ${#INTERVAL_ARRAY[@]}))
done
SAMPLE=${SAMPLE_ARRAY[$(( $SAMPLE_NUMBER - 1 ))]}
INTERVAL=${INTERVAL_ARRAY[$(( $INTERVAL_NUMBER - 1 ))]}

echo -e "START: $(date)\nBAM Variant Pipeline\nSlurm ID: $SLURM_ARRAY_TASK_ID\nSample: $SAMPLE\nInterval: $INTERVAL"
cd $RESULTS_DIR
ml java biology samtools gatk

samtools view -b ${BAM_DIR}/${SAMPLE}.bam $INTERVAL > ${SAMPLE}.${INTERVAL}.bam
samtools index ${SAMPLE}.${INTERVAL}.bam ${SAMPLE}.${INTERVAL}.bam.bai

if [ ! -z $INTERVAL_LIST ]; then
    echo -e "Exome mode\nIntervals: $INTERVAL_LIST"
    gatk --java-options -Xmx15g HaplotypeCaller \
        -I ${SAMPLE}.${INTERVAL}.bam -O ${SAMPLE}.${INTERVAL}.g.vcf.gz \
        -R $REF_FASTA -L $INTERVAL -ERC GVCF --native-pair-hmm-threads 1
else
    echo "Whole genome sequence mode"
    gatk --java-options -Xmx15g HaplotypeCaller \
        -I ${SAMPLE}.${INTERVAL}.bam -O ${SAMPLE}.${INTERVAL}.g.vcf.gz \
        -R $REF_FASTA -L $INTERVAL -ERC GVCF --native-pair-hmm-threads 1
fi
echo -e "END: $(date)\nRuntime: $(($(date +%s)-$START_TIME)) seconds"