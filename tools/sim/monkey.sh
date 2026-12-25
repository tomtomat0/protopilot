#!/bin/bash
# random taps during a flight: monkey.sh FIRST LAST [fms] [mcdu]   (PRO=1: the PRO pages)
cd "$(dirname "$0")/../.."; export SIMDIR=$PWD/tools/sim MCDU=${4:-$PWD/src/mcdu.lua}; F=${3:-src/fms.lua}; O=$(mktemp -d); echo "$O"
renice -n 15 $$ >/dev/null 2>&1; find /tmp -maxdepth 5 -xdev -type f -user "$USER" -path '/tmp/tmp.*' \( -name log.csv -o -name sim_out.txt \) -mmin +45 -delete 2>/dev/null      # /tmp is memory: old simulator logs starve the game
for n in $(seq $1 $2); do ( mkdir -p $O/$n; SEED=$n timeout 80 lua5.4 tools/sim/harness.lua $F tools/sim/scen_monkey.lua $O/$n > $O/$n.txt 2>&1; [ $? = 124 ] && echo "FAIL MONKEY $n TIMEOUT" >> $O/$n.txt ) & [ $(jobs -r | wc -l) -ge ${J:-3} ] && wait -n; done; wait
for n in $(seq $1 $2); do grep -aA13 -E "^(PASS|FAIL) MONKEY" $O/$n.txt || { echo "FAIL MONKEY $n no report"; tail -2 $O/$n.txt | cut -c1-200; }; grep -aE "CTRL ERR|CTRL:" $O/$n.txt | head -1 | cut -c1-200; done
