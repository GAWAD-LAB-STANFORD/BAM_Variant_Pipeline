#!/bin/bash

PIPELINE_DIR="$( cd "$( dirname "$0" )" && pwd )"
HELP="\
Purpose: \n\t\
    This pipeline is built to call Indels and SNPs from Whole Genome or Exome Sequencing BAM files for hg38, hg19, or b37 \n\n\
Required arguments: -p/--project <arg> and either -b/--bam_dir <arg> or -r/--results_dir <arg> \n\
Optional arguments: --bam_regex <arg>, --err_out_dir <arg>, -v/--genome_version <arg>, --sample_set, --exome, --slurm \n\
Defaults: \n\t\
    If no bam_dir specified, uses results_dir \n\t\
    If no results_dir specified, makes new directory in bam_dir \n\t\
    bam_regex: .*.bam \n\t\
    genome_version: hg38 \n\t\
    Runs WGS unless --exome specified \n\n\
Run for BAMs with specific pattern: \n\t\
    sh ${PIPELINE_DIR}/submit_all.sh --bam_dir /oak/stanford/groups/cgawad/MRD_project/ --project MRD_project --bam_regex Yikon.*.bqsr.marked.bam \n\n\
Run with email notification when analysis begins and ends: \n\t\
    sh ${PIPELINE_DIR}/submit_all.sh --bam_dir /oak/stanford/groups/cgawad/MRD_project/ --project MRD_project --slurm --mail-type=ALL \n\n\
For more information, read the README.md"

# Reads in command line option arguments and assigns them to variables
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
        -v | --genome_version ) shift
                                GENOME_VERSION=$1
                                ;;
        --sample_set )          SAMPLE_SET=1
                                ;;
        --exome )               EXOME=1
                                ;;
        --slurm )               shift
                                SLURM_OPTIONS=${@:1}
                                ;;
    esac
    shift
done

# Ensure we have the requires variables set and set other variables
if ([ -z $BAM_DIR ] && [ -z $RESULTS_DIR ]) || [ -z $PROJECT ] || [ -z $PIPELINE_DIR ]; then
    echo "Variables not supplied correctly. Use -h/--help options for assistance. Exiting with code 1"
    exit 1
fi
if [ -z $BAM_DIR ]; then
    BAM_DIR="$RESULTS_DIR"
elif [ -z $RESULTS_DIR ]; then
    RESULTS_DIR="${BAM_DIR}/$(date '+%Y-%m-%d')_${PROJECT}_Results"
fi
if [ -z $STD_ERR_OUT_DIR ]; then
    STD_ERR_OUT_DIR="${RESULTS_DIR}/std_err_out_files"
fi
# Make results and std error output directories if they don't exist
if [ ! -d $RESULTS_DIR ]; then
    mkdir $RESULTS_DIR
fi
if [ ! -d $STD_ERR_OUT_DIR ]; then
    mkdir $STD_ERR_OUT_DIR
fi
OPTIONS=()
if [ ! -z $BAM_REGEX ]; then
    OPTIONS+=( "--bam_regex $BAM_REGEX" )
fi
if [ ! -z $GENOME_VERSION ]; then
    OPTIONS+=( "--genome_version $GENOME_VERSION" )
fi
if [ $SAMPLE_SET -eq 1 ]; then
    OPTIONS+=( "--sample_set" )
fi
if [ $EXOME -eq 1 ]; then
    OPTIONS+=( "--exome" )
fi

sbatch ${SLURM_OPTIONS[@]} -J $PROJECT -e $STD_ERR_OUT_DIR/%A_%x.err -o $STD_ERR_OUT_DIR/%A_%x.out ${PIPELINE_DIR}/pipeline_control.sh --err_out_dir $STD_ERR_OUT_DIR -b $BAM_DIR -r $RESULTS_DIR -p $PROJECT -d $PIPELINE_DIR ${OPTIONS[@]}