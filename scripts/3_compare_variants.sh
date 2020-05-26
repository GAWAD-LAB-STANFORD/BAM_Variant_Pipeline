#!/bin/bash
#
#SBATCH --job-name=3_compare_variants
#SBATCH --mem=15GB
#SBATCH --cpus-per-task=1
#SBATCH --time=2-00:00:00
#SBATCH --partition=cgawad

START_TIME=$(date +%s)
PROJECT=$1
REF_FASTA=$2
RESULTS_DIR=$3
DBSNP_VCF=$4
INTERVAL_ARRAY=( $(echo $5 | sed 's/_/ /g') )
INTERVAL=${INTERVAL_ARRAY[$(( $SLURM_ARRAY_TASK_ID - 1))]}
INTERVAL_GVCFS_ARRAY=( $(ls *.${INTERVAL}.g.vcf.gz) )

echo -e "START: $(date)\nBAM Variant Pipeline\nSlurm ID: $SLURM_ARRAY_TASK_ID\nProject: $PROJECT\nInterval: $INTERVAL\nSamples: ${INTERVAL_GVCFS_ARRAY[@]}"
cd $RESULTS_DIR

ml java biology gatk

gatk --java-options -Xmx15g CombineGVCFs \
    -R $REF_FASTA -D $DBSNP_VCF -V $(echo ${INTERVAL_GVCFS_ARRAY[@]} | sed 's/ / -V /g' ) \
    -O ${PROJECT}.${INTERVAL}.merged.g.vcf.gz -L $INTERVAL
echo "Combined sample gVCFs by genomic interval"
gatk --java-options -Xmx15g GenotypeGVCFs \
    -R $REF_FASTA -D $DBSNP_VCF -V ${PROJECT}.${INTERVAL}.merged.g.vcf.gz \
    -O ${PROJECT}.${INTERVAL}.merged.vcf.gz -L $INTERVAL
# "-XX:+UseParallelGC -XX:ParallelGCThreads=4 -Xmx64g"
echo "Genotyped genomic interval gVCF"
echo -e "END: $(date)\nRuntime: $(($(date +%s)-$START_TIME)) seconds"