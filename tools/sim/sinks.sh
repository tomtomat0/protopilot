#!/bin/bash
# sinks.sh DIR A B : first landing of every aircraft: touchdown sink (FMS=); prints crashes, the mean and the hardest five
cd "$(dirname "$0")/../.."; export SIMDIR=$PWD/tools/sim MCDU=${MCDU:-$PWD/src/mcdu.lua}; O=$(mktemp -d); export O F=${FMS:-src/fms.lua} D=$1
seq $2 $3 | xargs -P 9 -I{} sh -c 'mkdir $O/{}; PLANE=$D/{}.lua timeout 80 nice -n 15 lua5.4 $SIMDIR/harness.lua $F $SIMDIR/scen_prof.lua $O/{} > $O/{}.txt 2>&1'
for n in $(seq $2 $3); do grep -a "END PROF" $O/$n.txt | sed -E "s/.*phase=([A-Z]*).* sink ([0-9.]+) crashed=([a-z]*).*(GO AROUND)?.*/$n \1 \2 \3/"; done | awk '{if($4=="true")c=c" "$1; else if($3>0){n++; s+=$3; if($3>2.5)h=h" "$1":"$3} if($2!="PARKED")o=o" "$1} END{printf "crashed [%s ] landed %d mean %.2f harder than 2.5 [%s ] not parked [%s ]\n",c,n,s/n,h,o}'
