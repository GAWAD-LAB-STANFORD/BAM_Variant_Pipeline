#!/bin/bash
#
#SBATCH --job-name=1_index_bam
#SBATCH --mem=32GB
#SBATCH --cpus-per-task=2
#SBATCH --time=23:00:00
#SBATCH --partition=cgawad

START_TIME=$(date +%s)
BAM_DIR=$1
SAMPLE_ARRAY=( $(echo $2 | sed 's/:/ /g') )
SAMPLE=${SAMPLE_ARRAY[$(( $SLURM_ARRAY_TASK_ID - 1))]}

echo -e "START: $(date)\nBAM Variant Pipeline\nSlurm ID: $SLURM_ARRAY_TASK_ID\nSample: $SAMPLE"

ml biology samtools

if [ ! -f ${BAM_DIR}/${SAMPLE}.bam.bai ]; then
    echo "${SAMPLE}.bam.bai doesn't exist. Will index now"
    samtools index ${BAM_DIR}/${SAMPLE}.bam
else
    echo "${SAMPLE}.bam.bai found, no indexing needed"
fi
echo -e "END: $(date)\nRuntime: $(($(date +%s)-$START_TIME)) seconds"