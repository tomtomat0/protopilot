#!/bin/bash
# flips.sh A B : first flights of planes40 A..B; counts crashes and controls that were turned round (WRONG=, LAZY=, FMS= as in pf.sh)
cd "$(dirname "$0")/../.."; export SIMDIR=$PWD/tools/sim MCDU=${MCDU:-$PWD/src/mcdu.lua}; O=$(mktemp -d); export O F=${FMS:-src/fms.lua}
seq $1 $2 | xargs -P 9 -I{} sh -c 'mkdir $O/{}; PLANE=$SIMDIR/planes40/{}.lua timeout 80 nice -n 15 lua5.4 $SIMDIR/harness.lua $F $SIMDIR/scen_prof.lua $O/{} > $O/{}.txt 2>&1'
for n in $(seq $1 $2); do R=$(grep -a "END PROF" $O/$n.txt); case "$R" in *crashed=true*) c="$c $n";; esac; case "$R" in *FLIPPED*) f="$f $n";; esac; done
echo "${T:-run}: crashed [$c ] flipped [$f ]"; rm -rf $O
