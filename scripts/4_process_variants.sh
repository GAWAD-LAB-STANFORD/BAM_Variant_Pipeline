#!/bin/bash
#
#SBATCH --job-name=4_process_variants
#SBATCH --mem=64GB
#SBATCH --cpus-per-task=4
#SBATCH --time=24:00:00
#SBATCH --partition=cgawad

START_TIME=$(date +%s)
RESULTS_DIR=$1
PROJECT=$2
PIPELINE_DIR=$3
INTERVALS_STRING=$4
GENOME_VERSION=$5
REFERENCE_DIR=$6
ANNOVAR_DIR=$7
EXOME=$8

echo -e "START: $(date)\nBAM Variant Pipeline\nResults dir: $RESULTS_DIR\nProject: $PROJECT"
cd $RESULTS_DIR

ml R/3.6.1 java
ml biology gatk

if [ $GENOME_VERSION = "hg19" ]; then
    REF_FASTA="${REFERENCE_DIR}/ucsc.hg19.fasta"
    DBSNP_VCF="${REFERENCE_DIR}/dbsnp_138.hg19.vcf.gz"
    HAPMAP_VCF="${REFERENCE_DIR}/hapmap_3.3.hg19.sites.vcf.gz"
    MILLS_VCF="${REFERENCE_DIR}/Mills_and_1000G_gold_standard.indels.hg19.sites.vcf.gz"
    ONEKG_VCF="${REFERENCE_DIR}/1000G_phase1.snps.high_confidence.hg19.sites.vcf.gz"
    OMNI_VCF="${REFERENCE_DIR}/1000G_omni2.5.hg19.sites.vcf.gz"
elif [ $GENOME_VERSION = "b37" ]; then
    REF_FASTA="${REFERENCE_DIR}/human_g1k_v37.fasta"
    DBSNP_VCF="${REFERENCE_DIR}/dbsnp_138.b37.vcf.gz"
    HAPMAP_VCF="${REFERENCE_DIR}/hapmap_3.3.b37.vcf.gz"
    MILLS_VCF="${REFERENCE_DIR}/Mills_and_1000G_gold_standard.indels.b37.vcf.gz"
    ONEKG_VCF="${REFERENCE_DIR}/1000G_phase1.snps.high_confidence.b37.vcf.gz"
    OMNI_VCF="${REFERENCE_DIR}/1000G_omni2.5.b37.vcf.gz"
elif [ $GENOME_VERSION = "hg38" ]; then
    REF_FASTA="${REFERENCE_DIR}/Homo_sapiens_assembly38.fasta"
    DBSNP_VCF="${REFERENCE_DIR}/Homo_sapiens_assembly38.dbsnp138.vcf.gz"
    HAPMAP_VCF="${REFERENCE_DIR}/hapmap_3.3.hg38.vcf.gz"
    MILLS_VCF="${REFERENCE_DIR}/Mills_and_1000G_gold_standard.indels.hg38.vcf.gz"
    ONEKG_VCF="${REFERENCE_DIR}/1000G_phase1.snps.high_confidence.hg38.vcf.gz"
    OMNI_VCF="${REFERENCE_DIR}/1000G_omni2.5.hg38.vcf.gz"
fi


echo "START: $(date)"
echo "### Gathering genomic interval VCFs ### - START: $(date)"
INTERVALS_ARRAY=( $(echo $INTERVALS_STRING | sed 's/_/ /g') )
INTERVAL_VCFS_ARRAY=()
for INTERVAL in ${INTERVALS_ARRAY[@]}; do # GatherVcfs requires genomic interval inputs in order
    if [ -f "${PROJECT}.${INTERVAL}.merged.vcf.gz" ]; then
        INTERVAL_VCFS_ARRAY+=( "${PROJECT}.${INTERVAL}.merged.vcf.gz" )
    else
        echo "Missing ${PROJECT}.${INTERVAL}.merged.vcf.gz"
    fi
done
echo -e "Number of intervals: ${#INTERVALS_ARRAY[@]}\nIntervals: ${INTERVALS_ARRAY[@]}\nNumber of VCFs: ${#INTERVALS_ARRAY[@]}\nVCFs to gather: ${INTERVAL_VCFS_ARRAY[@]}"
gatk --java-options "-XX:+UseParallelGC -XX:ParallelGCThreads=4 -Xmx64g" GatherVcfs \
    -I $(echo ${INTERVAL_VCFS_ARRAY[@]} | sed 's/ / -I /g') -O ${PROJECT}.merged.vcf.gz
gatk IndexFeatureFile -I ${PROJECT}.merged.vcf.gz 
echo "### Gathering genomic interval VCFs ### - END: $(date)"

echo "### Running VQSR on SNPs and Indels ### - START: $(date)"
gatk --java-options "-XX:+UseParallelGC -XX:ParallelGCThreads=4 -Xmx64g" VariantRecalibrator \
    -V ${PROJECT}.merged.vcf.gz -O ${PROJECT}.merged.snp.recal \
    --tranches-file ${PROJECT}.merged.snp.recal.tranches \
    --resource:hapmap,known=false,training=true,truth=true,prior=15.0 $HAPMAP_VCF \
    --resource:omni,known=false,training=true,truth=true,prior=12.0 $OMNI_VCF \
    --resource:1000G,known=false,training=true,truth=false,prior=10.0 $ONEKG_VCF \
    --resource:dbsnp,known=true,training=false,truth=false,prior=2.0 $DBSNP_VCF \
    -an DP -an QD -an FS -an SOR -an MQ -an MQRankSum -an ReadPosRankSum \
    --mode SNP -R $REF_FASTA -tranche 100.0 -tranche 99.9 -tranche 99.0 -tranche 90.0 \
    --max-gaussians 4 --rscript-file ${PROJECT}.merged.snp.recal_plots.R
gatk --java-options "-XX:+UseParallelGC -XX:ParallelGCThreads=4 -Xmx64g" VariantRecalibrator \
    -V ${PROJECT}.merged.vcf.gz -O ${PROJECT}.merged.indel.recal \
    --tranches-file ${PROJECT}.merged.indel.recal.tranches \
    --resource:dbsnp,known=true,training=false,truth=false,prior=2.0 $DBSNP_VCF \
    --resource:mills,known=false,training=true,truth=true,prior=12.0 $MILLS_VCF \
    -an QD -an DP -an FS -an SOR -an ReadPosRankSum -an MQRankSum --mode INDEL \
    -R $REF_FASTA -tranche 100.0 -tranche 99.9 -tranche 99.0 -tranche 90.0 \
    --max-gaussians 4 --rscript-file ${PROJECT}.merged.indel.recal_plots.R
echo "### Running VQSR on SNPs and Indels ### - END: $(date)"

echo "### Running ApplyVqsr on SNPs and indels ### - START: $(date)"
gatk --java-options "-XX:+UseParallelGC -XX:ParallelGCThreads=4 -Xmx64g" ApplyVQSR \
    -R $REF_FASTA -V ${PROJECT}.merged.vcf.gz -O ${PROJECT}.merged.snp_vqsr.vcf.gz \
    --ts-filter-level 99.9 --tranches-file ${PROJECT}.merged.snp.recal.tranches \
    --recal-file ${PROJECT}.merged.snp.recal -mode SNP
gatk --java-options "-XX:+UseParallelGC -XX:ParallelGCThreads=4 -Xmx64g" ApplyVQSR \
    -R $REF_FASTA -V ${PROJECT}.merged.vcf.gz -O ${PROJECT}.merged.indel_vqsr.vcf.gz \
    --ts-filter-level 99.9 --tranches-file ${PROJECT}.merged.indel.recal.tranches \
    --recal-file ${PROJECT}.merged.indel.recal -mode INDEL
echo "### Running ApplyVqsr on SNPs and indels ### - END: $(date)"

echo "### Extracting SNPs and Indels ### - START: $(date)"
gatk --java-options "-XX:+UseParallelGC -XX:ParallelGCThreads=4 -Xmx64g" SelectVariants \
    -R $REF_FASTA -V ${PROJECT}.merged.snp_vqsr.vcf.gz \
    -O ${PROJECT}.merged.snp_vqsr.snp_only.vcf.gz -select-type SNP
gatk --java-options "-XX:+UseParallelGC -XX:ParallelGCThreads=4 -Xmx64g" SelectVariants \
    -R $REF_FASTA -V ${PROJECT}.merged.indel_vqsr.vcf.gz \
    -O ${PROJECT}.merged.indel_vqsr.indel_only.vcf.gz -select-type INDEL
echo "### Extracting SNPs and Indels ### - END: $(date)"

if [ $GENOME_VERSION = "hg19" ]; then
    echo "### Annotated SNPs and Indels ### - START: $(date)"
    perl ${ANNOVAR_DIR}/table_annovar.pl ${PROJECT}.merged.snp_vqsr.snp_only.vcf.gz -vcfinput  -operation g,f,f,f,f \
        ${ANNOVAR_DIR}/humandb -buildver hg19 -out ${PROJECT}.merged.snp_vqsr.snp_only -nastring . -remove \
        -protocol refGene,dbnsfp35c,clinvar_20190305,cosmic90_coding,cosmic90_noncoding
    perl ${ANNOVAR_DIR}/table_annovar.pl ${PROJECT}.merged.indel_vqsr.indel_only.vcf.gz -vcfinput -operation g,f,f,f,f \
        ${ANNOVAR_DIR}/humandb -buildver hg19 -out ${PROJECT}.merged.indel_vqsr.indel_only -nastring . -remove \
        -protocol refGene,dbnsfp35c,clinvar_20190305,cosmic90_coding,cosmic90_noncoding
    echo "### Annotated SNPs and Indels ### - END: $(date)"
elif [ $GENOME_VERSION = "hg38" ]; then
    echo "### Annotated SNPs and Indels ### - START: $(date)"
    if [ $EXOME -eq 1 ]; then
        perl ${ANNOVAR_DIR}/table_annovar.pl ${PROJECT}.merged.snp_vqsr.snp_only.vcf.gz -vcfinput -operation g,f,f,f,f,f \
            ${ANNOVAR_DIR}/humandb -buildver hg38 -out ${PROJECT}.merged.snp_vqsr.snp_only -nastring . -remove \
            -protocol refGene,dbnsfp35c,clinvar_20190305,cosmic90_coding,cosmic90_noncoding,gnomad211_exome
        perl ${ANNOVAR_DIR}/table_annovar.pl ${PROJECT}.merged.indel_vqsr.indel_only.vcf.gz -vcfinput -operation g,f,f,f,f,f \
            ${ANNOVAR_DIR}/humandb -buildver hg38 -out ${PROJECT}.merged.indel_vqsr.indel_only -nastring . -remove \
            -protocol refGene,dbnsfp35c,clinvar_20190305,cosmic90_coding,cosmic90_noncoding,gnomad211_exome
    else
        perl ${ANNOVAR_DIR}/table_annovar.pl ${PROJECT}.merged.snp_vqsr.snp_only.vcf.gz -vcfinput -operation g,f,f,f,f,f \
            ${ANNOVAR_DIR}/humandb -buildver hg38 -out ${PROJECT}.merged.snp_vqsr.snp_only -nastring . -remove \
            -protocol refGene,dbnsfp35c,clinvar_20190305,cosmic90_coding,cosmic90_noncoding,gnomad30_genome
        perl ${ANNOVAR_DIR}/table_annovar.pl ${PROJECT}.merged.indel_vqsr.indel_only.vcf.gz -vcfinput -operation g,f,f,f,f,f \
            ${ANNOVAR_DIR}/humandb -buildver hg38 -out ${PROJECT}.merged.indel_vqsr.indel_only -nastring . -remove \
            -protocol refGene,dbnsfp35c,clinvar_20190305,cosmic90_coding,cosmic90_noncoding,gnomad30_genome
    fi
    echo "### Annotated SNPs and Indels ### - END: $(date)"
fi

if [ -f ${PROJECT}.merged.vcf.gz ]; then
    echo -e "END: $(date)\nRuntime: $(($(date +%s)-$START_TIME)) seconds"
    rm ${INTERVAL_VCFS_ARRAY[@]}
    rm ${PROJECT}.*.merged.vcf.gz* ${PROJECT}.*.g.vcf.gz* 
    rm ${PROJECT}.merged.snp.recal ${PROJECT}.merged.snp.recal.idx 
    rm ${PROJECT}.merged.indel.recal ${PROJECT}.merged.indel.recal.idx
    if [ $GENOME_VERSION = "hg19" ] || [ $GENOME_VERSION = "hg38" ]; then
        rm ${PROJECT}.merged.snp_vqsr.snp_only.avinput ${PROJECT}.merged.indel_vqsr.indel_only.avinput
    fi
    exit 0
else
    echo "Final file ${PROJECT}.merged.vcf.gz not found. Exiting with code 1"
    exit 1
fi