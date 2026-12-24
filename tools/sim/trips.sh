#!/bin/bash
# random trips of the owner's plane: trips.sh FIRST LAST [fms.lua]
cd "$(dirname "$0")/../.."; export SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua; F=${3:-src/fms.lua}; O=$(mktemp -d); echo "$O"
renice -n 15 $$ >/dev/null 2>&1; find /tmp -maxdepth 5 -xdev -type f -user "$USER" -path '/tmp/tmp.*' \( -name log.csv -o -name sim_out.txt \) -mmin +45 -delete 2>/dev/null      # /tmp is memory: old simulator logs starve the game
for n in $(seq $1 $2); do ( mkdir -p $O/$n; SEED=$n timeout 60 lua5.4 tools/sim/harness.lua $F tools/sim/scen_trip.lua $O/$n > $O/$n.txt 2>&1; [ $? = 124 ] && echo "FAIL TRIP $n TIMEOUT" >> $O/$n.txt ) & [ $(jobs -r | wc -l) -ge 16 ] && wait -n; done; wait
for n in $(seq $1 $2); do grep -hE " TRIP |CTRL|rror" $O/$n.txt | cut -c1-620; done
