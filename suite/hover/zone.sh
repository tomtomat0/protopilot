#!/bin/bash
# the tests of the no-fly zones, J processes side by side.   zone.sh [core|-] [only]
cd "$(dirname "$0")"; J=${J:-3}; T=$(mktemp -d); for ((i = 0; i < J; i++)); do nice -n 19 luajit testzone.lua "${1:--}" "$2" $i $J > $T/$i 2>&1 & done; wait
cat $T/? | grep -v "^ok\|^zones:" | cut -c1-300; [ -n "$V" ] && cat $T/? | grep "^ok" | cut -c1-200 | sort; echo "$(cat $T/? | grep -c "^ok") good, $(cat $T/? | grep -c "^FAIL") bad, $(cat $T/? | grep -c "^zones:") of $J ended"; ok=1; grep -q "^FAIL" $T/? && ok=0; [ "$(cat $T/? | grep -c "^zones:")" = "$J" ] || ok=0; rm -r "$T"; [ $ok = 1 ]
