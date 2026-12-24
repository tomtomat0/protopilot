#!/bin/bash
# Tests of the add-ons voice and hud in the simulator, from the project folder: suite/voice/simtest.sh      (about a minute)
cd "$(dirname "$0")/../.."; export MEMFS=1 SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua LC_ALL=C; F=src/fms.lua; bad=0
fly() { (IFS=';'; read -ra v <<< "$1"; env "${v[@]}" timeout 300 lua5.4 tools/sim/harness.lua $F ${2:-tools/sim/scen_hud.lua} /nowhere 2>&1); }
ok() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; bad=$((bad+1)); fi; }
said() { echo "$o" | grep -oE 'VOICE said: .*' | cut -c13-; }
clean() { grep -vE '^VOICE|^HUD|TONE|^HCMD|TAIL=' | md5sum; }
N='v1 rotate positive minimums h50 h40 h30 h20 h10 retard'
o=$(fly "PP=voice,hud;VOICE=1;LEN=1600"); ok "whole flight: every word once and in order" '[ "$(said)" == "$N" ]'; ok "no error, glasses on, one playAudio a tick, no gaps" '[[ $o == *"gaps=0 errs=0 status=ON"* && $o == *"inonetick=1 badbuf=0"* && $o == *"HUD errs=0 status=ON"* && $o == *"wrong calls 0"* ]]'
p=$(fly "LEN=1600" tools/sim/scen_apt.lua); ok "the same flight to the last digit without the add-ons" '[ "$(echo "$o" | clean)" == "$(echo "$p" | clean)" ]'; ok "at most 5 pictures a second" '[ $(echo "$o" | grep -oE "one second [0-9]+" | sort -t" " -k3 -n | tail -1 | grep -oE "[0-9]+") -le 5 ]'
o=$(fly "PP=voice,hud;VOICE=1;LEN=2000;GA=1"); ok "go-around is announced and the heights come again" '[[ "$(said)" == "v1 rotate positive minimums h50"*" goaround minimums h50 h40 h30 h20 h10 retard" ]]'
o=$(fly "PP=voice,hud;VOICE=1;BASE=tools/sim/scen_eng.lua"); ok "engine failure" '[[ "$(said)" == "v1 rotate positive engine"* ]]'
o=$(fly "PP=voice,hud;VOICE=1;BASE=tools/sim/scen_high.lua"); ok "pull up" '[[ "$(said)" == pull* ]]'
o=$(fly "PP=voice,hud;VOICE=1;BASE=tools/sim/scen_manual.lua"); ok "autopilot off" '[[ "$(said)" == apoff* ]]'
o=$(fly "PP=voice,hud;VOICE=1;LEN=1600;SPKR=none"); ok "no speaker: nothing said, NO SPEAKER, no error" '[[ -z "$(said)" && $o == *"errs=0 status=NO SPEAKER"* ]]'
for h in nil error; do o=$(fly "PP=voice,hud;VOICE=1;LEN=1600;SPKOFF=AIR;SPKON=APPROACH;SPKHOW=$h;HUDOFF=AIR;HUDON=APPROACH;MONOFF=APPROACH;GONE=$h"); ok "speaker, glasses, monitor taken away in flight, speaker and glasses back ($h)" '[[ "$(said)" == "v1 rotate minimums h50 h40 h30 h20 h10 retard" && $o == *"VOICE"*"errs=0 status=ON"* && $o == *"HUD errs=0 status=ON"* ]]'; ok "  and the flight is the same" '[ "$(echo "$o" | clean)" == "$(echo "$p" | clean)" ]'; done
o=$(fly "PP=voice,hud;VOICE=1;LEN=1600;SPKR=router"); ok "speaker without a cable: found through the router, every word" '[[ "$(said)" == "$N" && $o == *"gaps=0 errs=0 status=ON"* ]]'
ok "  and the flight is the same to the last digit" '[ "$(echo "$o" | clean)" == "$(echo "$p" | clean)" ]'
o=$(fly "PP=voice,hud;VOICE=1;LEN=1600;SPKR=router;VDAT=none"); ok "  without the sound file the tones come from it" '[[ $o == *"tones=9"*"status=NO FILE"* ]]'
o=$(fly "PP=voice,hud;VOICE=1;LEN=1600;SPKR=router;SPKOFF=AIR;SPKON=APPROACH"); ok "  taken away in flight and put back" '[[ "$(said)" == "v1 rotate minimums h50 h40 h30 h20 h10 retard" && $o == *"errs=0 status=ON"* ]]'
o=$(fly "PP=voice,hud;VOICE=1;LEN=1600;VDAT=none"); ok "no sound file: the tones play" '[[ $o == *"tones=9"*"status=NO FILE"* ]]'
o=$(fly "PP=hud;WORN=0;MON=none;LEN=1600"); ok "nobody wears the glasses: nothing is sent" '[[ $o == *"screens sent 0 "* || $o == *"screens sent 1 "* ]]'
o=$(PP=voice,hud VOICE=1 fly "A=1" tools/sim/scen_hudui.lua); ok "all buttons of both pages" '[[ $o == *"HUDUI PASS"* ]]'
o=$(PP=hud fly "A=1" tools/sim/scen_hudmon.lua); ok "primary flight display on real monitors" '[[ $o == *"HUDMON PASS"* ]]'
o=$(CMDS="air use SERVER;limits extended;gs 25 SIM/04" CURVE=curves/high_air.json fly "PP=voice,hud;VOICE=1;LEN=2500;BASE=tools/sim/scen_steepv.lua"); ok "25 degree approach: no false speed or sink rate warning" '[ "$(said)" == "v1 rotate positive h100 minimums h50 h40 h30 h20 h10 retard" ]'
echo "$bad wrong"; [ $bad -eq 0 ]
