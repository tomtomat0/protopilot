#!/bin/bash
# two60.sh DIR FIRST LAST : every aircraft of DIR flies twice; prints those that did not (FMS=)
cd "$(dirname "$0")/../.."; export FMS=${FMS:-$PWD/src/fms.lua}; O=$(mktemp -d); g=0
seq $2 $3 | xargs -P 8 -I{} sh -c "PLANE=$1/{}.lua work/selftest/run.sh flights > $O/{}.txt 2>&1"
for n in $(seq $2 $3); do R=$(grep -a 'END FLIGHTS' $O/$n.txt | cut -c1-170); case "$R" in *n=2*crashed=false*" 0 FAILED"*) g=$((g+1));; *) echo "$n $R $(head -1 $1/$n.lua | cut -c4-100)";; esac; done; echo "$g of $(($3-$2+1)) flew twice"
