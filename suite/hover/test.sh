#!/bin/bash
# all scenarios of the hover core, J processes side by side (5; J=3 test.sh: fewer).   test.sh [core file|-] [only]     V=1 also lists the good ones
# test.sh link [only] : the radio (testlink.lua)
# test.sh linkproof : breaks the radio on purpose, test by test
# test.sh wide : wide random search (test_wide.lua), a fixed choice of cases; counts them and fails if more go wrong than the limits below
# test.sh proof : breaks the core on purpose in several ways; every broken core must be caught
cd "$(dirname "$0")"; J=${J:-5}
if [ "$1" = link ]; then F=testlink.lua; shift; set -- - "$1"; fi
run() { local T t0 i; T=$(mktemp -d); t0=$(date +%s)
  for ((i = 0; i < J; i++)); do nice -n 19 luajit ${F:-test.lua} $i $J "$1" "$2" > $T/$i 2>&1 & done; wait
  [ -n "$Q" ] || cat $T/* | grep -v "^ok" | cut -c1-260; [ -n "$V" ] && cat $T/* | grep "^ok" | cut -c1-200 | sort
  ok=$(cat $T/* | grep -c "^ok"); bad=$(cat $T/* | grep -vc "^ok"); crash=$(cat $T/* | grep "^FAIL" | grep -c "CRASH"); echo "$ok good, $bad bad ($crash crashed), $(( $(date +%s) - t0 )) s"; rm -r $T; }
if [ "$1" = proof ]; then Q=1; fail=0; W=$(mktemp -d)
  echo "good core: $(md5sum hover.lua)"; run - ; good=$bad
  mutant() { sed "$2" hover.lua > $W/core.lua; if cmp -s hover.lua $W/core.lua; then echo "MUTANT NOT APPLIED: $1"; fail=1; return; fi
    printf '%-46s ' "$1:"; run $W/core.lua "$3"; [ "$bad" -gt "${4:-$((good + 10))}" ] || { echo "  NOT CAUGHT"; fail=1; }; }
  mutant "yaw sign flipped" 's/or G.kry \* (clamp(yaw + yawF, -wy, wy) - wp\[3\])/or -G.kry * (clamp(yaw + yawF, -wy, wy) - wp[3])/'
  mutant "roll sign flipped" 's/want\[1\] = clamp(G.kr \*/want[1] = -clamp(G.kr */'
  mutant "no damping of the turning" 's/- wp\[1\]), -4/), -4/; s/- wp\[2\]), -4/), -4/'
  mutant "height speed feedback missing" 's/clamp(G.kvz \* (T.vy - vp\[2\])/clamp(G.kvz * (T.vy)/'
  mutant "dead engines never noticed" 's/^function H.failWatch()/function H.failWatch() if true then return end/' 'engine out' 0
  rm -r $W; [ $fail = 0 ] && echo "every broken core was caught"; exit $fail; fi
if [ "$1" = wide ]; then C="${2:--}"; fail=0; t0=$(date +%s)      # [core file] ; V=1 lists the bad ones
  wide() { local T; T=$(mktemp -d); for ((i = 0; i < J; i++)); do nice -n 19 luajit test_wide.lua $i $J "$C" "$1" "$2" "$3" > $T/$i 2>&1 & done; wait; cat $T/* > $T/all
    n=$(wc -l < $T/all); good=$(grep -c "|ok" $T/all); crash=$(grep -c "|CRASH\||ERROR" $T/all); printf '%-6s %3d flights: %3d good (at least %d), %2d crashed (at most %d), %d long, %d beside the pad, %d other\n' "$1" $n $good "$4" $crash "$5" "$(grep -c "|ENDLESS" $T/all)" "$(grep -c "|OFF" $T/all)" "$(grep -c "|REFUSED\||HARD\||TILTED\||FLICKER\||SHAKES" $T/all)"
    [ -n "$V" ] && grep -v "|ok" $T/all | cut -c1-240; [ "$good" -ge "$4" ] && [ "$crash" -le "$5" ] && [ "$n" = $(($3 - $2 + 1)) ] || { fail=1; echo "  WORSE THAN IT WAS"; }; rm -r $T; }
  wide named 181 390 165 9; wide wild 361 540 130 12; wide old 181 300 97 9; echo "$(( $(date +%s) - t0 )) s"; exit $fail; fi
if [ "$1" = linkproof ]; then Q=1; F=testlink.lua; fail=0; W=$(mktemp -d)      # breaks the radio program (or the core, or the screen) on purpose: each time the named tests must notice it
  mutant() { local f="${4:-hoverlink.lua}"; sed "$2" $f > $W/$f; if cmp -s $f $W/$f; then echo "MUTANT NOT APPLIED: $1"; fail=1; return; fi; printf '%-46s ' "$1:"; local core=-
    case $f in hoverlink.lua) export HOVERLINK=$W/$f;; hover.lua) core=$W/$f;; hoverui.lua) bad=$(NOMONKEY=1 nice -n 19 luajit uitest.lua - $W/$f "$3" | grep -c ^FAIL); echo "$bad bad"; [ "$bad" -gt 0 ] || { echo "  NOT CAUGHT"; fail=1; }; return;; esac
    run "$core" "$3"; unset HOVERLINK; [ "$bad" -gt 0 ] || { echo "  NOT CAUGHT"; fail=1; }; }
  mutant "orders without permission" 's/if not C.rem then ok, txt/if false then ok, txt/' 'not allowed'
  mutant "remote allowed from the start" 's/rem = false, rules = true/rem = true, rules = true/' 'off until'
  mutant "radio on from the start" 's/C = { on = false/C = { on = true/' 'off until'
  mutant "short codes are taken" 's/if #s < radio.MIN then/if #s < 1 then/' 'off until'
  mutant "somebody at the controls does not count" 's/elseif hands() then/elseif false then/' 'whoever sits'
  mutant "lands on the player" 's/local r = size() + 7;/local r = 0.1;/' 'comes to the player: quad'
  mutant "the same order is done twice" 's/if not old then      --/if true then      --/' 'same order twice'
  mutant "sends it on its first flight" 's/M.phase == "PARKED" and not K.tuned/false/' 'reasons'
  mutant "goes without a terrain line" 's/if H.lineY() or mapped(x, z) then return true end;/if true then return true end;/' 'reasons'
  mutant "goes without enough fuel" 's/+ 90 > f.endur/+ 90 > 1e9/' 'reasons'
  mutant "obeys what is meant for others" 's/if t.to ~= R.id or/if/' 'rubbish'
  mutant "no look before the takeoff" 's/H.gate, H.avoid = L.gate, L.avoid/H.avoid = L.avoid/' 'takeoff'
  mutant "the remote uses the second try" 's/if not Q.order and Q.gt and/if Q.gt and/' 'no takeoff beside'
  mutant "keeping apart does nothing" 's/^function L.plan()/function L.plan() if true then return end/' 'apart'
  mutant "no height layers" 's/if yields and cy > lo - SEP + k/if false and cy > lo - SEP + k/' 'a plane comes across'
  mutant "always gives way" 's/local yields = not p.ap or q.id < R.id/local yields = true/' 'higher number'
  mutant "never gives way" 's/local yields = not p.ap or q.id < R.id/local yields = false/' 'lower number'
  mutant "does not look where it is about to go" 's/and gs < 5 and e < r + 40 then/and false then/' 'side by side'
  mutant "low over one that stands" 's/cy < p.y + 25 then/cy < p.y - 99 then/' 'not low over'
  mutant "lands where somebody rolls or stands" 's/if w and not (M.leg == "DESCEND"/if false and not (M.leg == "DESCEND"/' 'on the pad|on the spot|same place'
  mutant "changes the height although rules are off" 's/if not (C.rules and M.phase == "AIR"/if not (M.phase == "AIR"/; s/or M.mode ~= "GOTO" or not C.rules then return/or M.mode ~= "GOTO" then return/' 'rules off'
  mutant "sends too rarely" 's/(still and 5 or 1)/5/' 'position every'
  mutant "a wrong height is sent" 's/y = r1(S.y - X.gear), z/y = r1(S.y + 9), z/' 'position every'
  mutant "forgets the trip at HOLD" 's/Q.trip = ok and q or nil; return ok, w/Q.trip = nil; return ok, w/' 'hold, fly on'
  mutant "core: comes back over the pad while it waits" 's/ and not X.wait then / then /' 'onto the pad' hover.lua
  mutant "core: the log fills the disk" 's/^local FREE = 40000/local FREE = -1000000/' 'log' hover.lua
  mutant "core: no places in the log" 's/if go and n == 0 then line(t, "") end/if false then end/' 'log' hover.lua
  mutant "page: one tap allows the remote" 's/elseif arm("rem") then/elseif true then/' 'radio' hoverui.lua
  mutant "page: one tap throws the code away" 's/important("nc", "NEW CODE", colors.brown, newCode)/{ "NEW CODE", colors.brown, newCode }/' 'radio' hoverui.lua
  mutant "page: touches do not count as hands" 's/if HANDS\[ev\] then/if false then/' 'radio' hoverui.lua
  rm -r $W; [ $fail = 0 ] && echo "every broken program was caught"; exit $fail; fi
C="${1:--}"; [ -n "$F" ] && echo "radio: $(md5sum hoverlink.lua)"; echo "core: $(md5sum "$([ "$C" = - ] && echo hover.lua || echo "$C")")"; run "$C" "$2"; [ "$bad" = 0 ]
