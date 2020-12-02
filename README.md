# This pipeline is deprecated, not used, and not updated 

# Guide to BAM_Variant_Pipeline

- [Purpose](#purpose)
- [How To Run](#how-to-run)
- [What It Does Exactly](#what-it-does-exactly)
- [TODO and Notes](#todo-and-notes)

## Purpose
- This pipeline is built to call Indels and SNPs from Whole Genome or Exome Sequencing BAM files for hg38, hg19, or b37

## How To Run
- All scripts are controlled by the master script, pipeline_control.sh
- To make job submission easier, use the submit_all.sh script to submit the master script
    - For help, use the *-h* or *--help* option like:

    ```bash
    sh submit_all.sh --help
    ```

- You can use ~ if your file or folder is in your home directory, and you can exclude a path if your file or folder is in the results directory, but otherwise use absolute paths
- You can have '/' or nothing at the end of a directory path, either is fine:
    - -r /home/groups/cgawad/results/
    - -r /home/groups/cgawad/results

### submit_all.sh
- **Run this script in order to run the entire pipeline**
- Required arguments: -p/--project and either -b/--bam_dir or -r/--results_dir
    - Specify where your fastq.gz files are located (or will be put after you opt for the auto-demultiplexing) using *-b* or *--bam_dir* and/or specify where to output the results using *-r* or *--results_dir*
        - If you do not specify a fastq directory, the program will assume the fastq.gz files are in the results directory you specified, and will end the program if no fastq.gz files are found
        - If you do not specify a results directory, the program will make a new folder with the current date in the name within the fastq directory 
    - Specify the project name for the final resulting VCF that will be made using *-p* or *--project*
- Optional arguments: --bam_regex, --err_out_dir, -v/--genome_version, --sample_set, --exome, --slurm
    - You can specify a regular expression pattern to use when finding the BAM files to use with the *--bam_regex* option
    - You can specify a directory to output the standard error and out print statements of all jobs to using *--err_out_dir*
    - You can change the genome version using the *-v/--genome_version* option. The default is hg38
    - If you only have some samples and you expect more in the future, use *--sample_set*. This will fully process your current samples without deleting intermediate files required to perform joint genotyping with more samples that will come in the future
    - The pipeline will assume the data is from Whole Genome Sequencing unless you specify Exome using *--exome*. Exome only works for hg38 currently
    - Besides the already implemented job name and standard error and output print statements, you can specify additional slurm commands for the pipeline job following the use of the *--slurm* option. If you use this option, **make sure it is the last one you use**
        - A useful example would be setting a future time to run the job and asking for email notifications like so:

        ```
        ... --slurm --begin=now+12hours --mail-type=ALL 
        ```

- Get some example submissions by using *-h* or *--help* options like:

    ```bash
    sh submit_all.sh --help
    ```

## What It Does Exactly

![Pipeline Graphic](pipeline_graphic.png)

### submit_all.sh
Will submit the pipeline_control.sh master script to run the entire pipeline. Why have an additional script instead of just submitting pipeline_control.sh directly? It makes it just a little easier for a novice Slurm user

### pipeline_control.sh
- **1_index_bams.sh** - For each sample, a job will be run to index a BAM if not already indexed
- **2_call_variants.sh** - For each sample and each chromosome, a job will be run to call SNPs and Indels with GATK
- **3_compare_variants.sh** - For each chromosome, a job will be run to compare and genotype the called SNPs and Indels across all samples
- **4_process_variants.sh** - A single job will be submitted for final processing of the variants
    - Combining all genotyped chromosome files by GATK
    - Variant quality score recalibration by GATK
    - Separation of SNPs and Indels into separate files by GATK
    - Annotation of SNPs by ANNOVAR for hg19 and hg38

## TODO and Notes
