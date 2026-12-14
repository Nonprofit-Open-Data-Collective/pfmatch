#!/bin/sh
# Re-match + build the three labelled sets with the D3-address pass. From the project root.
R="C:/Program Files/R/R-4.4.2/bin/Rscript.exe"; F=data-dev/model-lab/00-foundation; O=data-dev/model-lab/13-address
set -e
LAB_ADDR=1 LAB_OUT=$O/gold "$R" $F/01-match.R > $O/gold-match.txt 2>&1
LAB_OUT=$O/gold "$R" $F/build.R > $O/gold-build.txt 2>&1
LAB_ADDR=1 LAB_SET=holdout LAB_DIR=data-dev/model-lab/06-holdout LAB_OUT=$O/h1 "$R" $F/01-match.R > $O/h1-match.txt 2>&1
LAB_SET=holdout LAB_DIR=data-dev/model-lab/06-holdout LAB_OUT=$O/h1 "$R" $F/build.R > $O/h1-build.txt 2>&1
LAB_ADDR=1 LAB_SET=holdout LAB_DIR=data-dev/model-lab/07-holdout2 LAB_OUT=$O/h2 "$R" $F/01-match.R > $O/h2-match.txt 2>&1
LAB_SET=holdout LAB_DIR=data-dev/model-lab/07-holdout2 LAB_OUT=$O/h2 "$R" $F/build.R > $O/h2-build.txt 2>&1
echo ALL DONE
