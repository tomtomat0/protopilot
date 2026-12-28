#!/usr/bin/env python3
"""Run the simulator scenarios in parallel, each in its own fresh folder, and print one line per run with a verdict.
Usage: regress.py [fms.lua] [mcdu.lua] [name ...]"""
import shutil, os; os.nice(15)
import subprocess, sys, os, re, tempfile
from concurrent.futures import ThreadPoolExecutor
D = os.path.dirname(os.path.abspath(__file__)); R = os.path.join(D, "..", "..")
a = [x for x in sys.argv[1:] if x != '-v']; fms = a[0] if a else "src/fms.lua"; ui = a[1] if len(a) > 1 else "src/mcdu.lua"; only = a[2:]
W, PG = {"THRF": "0.9", "MASSF": "1.1", "GUST": "2"}, "END PROP GOOD"
J = [  # name, scenario, environment, text that must appear, text that must not
 ("mission", "scen_mission", {}, "END phase=PARKED", None), ("rwy1600", "scen_rwy", {"LEN": "1600"}, "overrun=false", None),
 ("perfslow", "scen_perfo", {"PLANE": "tools/sim/planes60/14.lua", "MEMFS": "1", "SV": "0.35"}, "ALL PASS", "FAIL"), ("perffast", "scen_perfo", {"PLANE": "tools/sim/planes60/31.lua", "MEMFS": "1", "SV": "1.4"}, "ALL PASS", "FAIL"), ("perf", "scen_perf", {}, "ALL PASS", "FAIL"), ("apt6", "scen_apt", {"GS": "6", "GUST": "4", "SEED": "2"}, "APTEND ga=0", "overrun=true"), ("aptslow", "scen_apt", {"DV": "-5", "GUST": "4", "SEED": "2", "LEN": "1600"}, "APTEND ga=0", "overrun=true"),
("ezall", "scen_ezall", {"MEMFS": "1"}, "ALL PASS", "FAIL"), ("aptlow", "scen_apt", {"APPS": "aim=0,tch=1", "GUST": "4"}, "APTEND ga=0", "overrun=true"), ("aptfar", "scen_apt", {"LEN": "900", "APPS": "aim=400,tch=15", "GUST": "4"}, "overrun=false", "phase=AIR"),
 ("ezhand", "scen_ezhand", {"MEMFS": "1"}, "ALL PASS", "FAIL"),
 ("hillq", "scen_hillq", {}, "ALL PASS", "FAIL"), ("curveq", "scen_curveq", {"CURVE": R + "/curves/high_air.json"}, "ALL PASS", "FAIL"), ("bendL60", "scen_bend", {"CV": "L"}, "CURVE PASS", "CURVE FAIL"), ("bendR90g", "scen_bend", {"CV": "R", "CA": "90", "GUST": "4"}, "CURVE PASS", "CURVE FAIL"), ("bendL90s", "scen_bend", {"CV": "L", "CA": "90", "GSX": "8"}, "CURVE PASS", "CURVE FAIL"), ("bendga", "scen_bend", {"CV": "R", "CA": "90", "GAD": "4000"}, "CURVE PASS", "CURVE FAIL"), ("bendga2", "scen_bend", {"CV": "L", "CA": "45", "GAD": "1500"}, "CURVE PASS", "CURVE FAIL"), ("rvhill", "scen_rv_hill", {"WHAT": "free"}, "ALL PASS", "FAIL"), ("rvto", "scen_rv_to", {}, "ALL PASS", "FAIL"), ("rvtyped", "scen_rv_cruise", {"WHAT": "typed"}, "ALL PASS", "FAIL"),
 ("rvdrill", "scen_rv_drill", {"RUD": "20"}, "ALL PASS", "FAIL"), ("rvfinal", "scen_rv_final", {"MODE": "abort"}, "ALL PASS", "FAIL"), ("rvga", "scen_rv_ga", {"WHAT": "final", "D": "21"}, "ALL PASS", "FAIL"),
 ("aptleft", "scen_apt", {"APPS": "via=L,patW=1500", "DUR": "1800"}, "APTEND ga=0", "phase=AIR"), ("aptma", "scen_apt", {"APPS": "maAlt=120,maHold=3", "GA": "1", "DUR": "3600"}, "laps 3", "phase=AIR"), ("aptvr", "scen_apt", {"FLYS": "Vr=10,V2=10", "GUST": "4", "LEN": "1600"}, "APTEND ga=0", "overrun=true"),
 *[("centre%d" % i, "scen_apt", dict(e, LEN="1600"), "CENTRED", "OFF THE LINE") for i, e in enumerate(({"REALGND": "0.7"}, {"REALGND": "-1"}, {"REALGND": "0.7", "GUST": "4", "GV": "1"}, {"REALGND": "0.7", "RLAG": "1", "RUDG": "10"}), 1)],      # the plane pulls to one side while it rolls
 ("aptshort", "scen_apt", {"LEN": "600", "GUST": "4"}, "overrun=false", "phase=AIR"), ("apthill", "scen_apt", {"LEN": "900", "OBSD": "600", "OBSH": "45"}, "APTEND ga=0", "overrun=true"), ("aptbank", "scen_apt", {"CMDS": "bank 15", "GUST": "4", "SEED": "3"}, "APTEND ga=0", "phase=AIR"),
("dive15", "scen_rwy", {"SD": "15", "CURVE": "curves/high_air.json", "DUR": "1300"}, "STEEP45 GOOD", None), ("dive25", "scen_rwy", {"SD": "30", "DIVE": "20", "CURVE": "curves/high_air.json", "DUR": "1300"}, "STEEP45 GOOD", None), ("dive20ga", "scen_rwy", {"SD": "20", "GAR": "180", "CURVE": "curves/high_air.json", "DUR": "1800"}, "STEEP45 GOOD", None),
  ("extui", "scen_ext", {"CURVE": "curves/high_air.json"}, "EXTUI GOOD", None), ("crzui", "scen_crzui", {"CURVE": "curves/high_air.json"}, "CRZUI GOOD", None), ("crzuimt", "scen_crzui", {"CURVE": "curves/high_air.json", "LAND": "mountains"}, "CRZUI GOOD", None), ("crztrip", "scen_crzfast", {"CURVE": "curves/high_air.json", "DIST": "40000", "CRZ": "fast"}, "crz fast 340 vmo 130: 37", None), ("bendx60", "scen_bend", {"EXT": "1", "CV": "L", "CA": "60", "GSX": "5.1", "LAND": "mountains", "CURVE": "curves/high_air.json", "FROMX": "-1730", "BZ": "9957"}, "CURVE PASS", None),
  ("hillside", "scen_real", {"SEED": "9", "KIND": "mountains", "TELL": "6", "CURVE": "curves/high_air.json", "LEN": "1600", "SC": "2", "CUT": "30"}, "IS TOO HIGH", None), ("hillsideL", "scen_real", {"SEED": "9", "KIND": "mountains", "TELL": "6", "CURVE": "curves/high_air.json", "LEN": "1600", "CUT": "30"}, "of 1600", "OFF THE RUNWAY"), ("diveHill", "scen_real", {"SEED": "2", "EXT": "1", "SC": "2.01", "KIND": "mountains", "TELL": "6", "CURVE": "curves/high_air.json", "LEN": "2400", "CUT": "30"}, "PARKED", None),
  ("steep9", "scen_rwy", {"LEN": "2000", "GSV": "9", "TDX": "800"}, "STEEP GOOD", None), ("steep9l", "scen_rwy", {"LEN": "2000", "GSV": "9", "FSV": "610"}, "STEEP GOOD", None), ("steep6l", "scen_rwy", {"LEN": "2000", "GSV": "6", "FSV": "540"}, "STEEP GOOD", None),
("rwy900", "scen_rwy", {"LEN": "900"}, "overrun=false", None), ("twice", "scen_twice", {"LEN": "1600"}, "landings=2 msgs | ARRIVED SIM/04 | ARRIVED", None),
 ("askew", "scen_askew", {"ASKEW": "12", "LEN": "1600"}, "END phase=PARKED", None), ("strike", "scen_strike", {}, "END phase=PARKED", "TAILSTRIKE"),
 ("terr1", "scen_terr", {}, "leg 1: lowest", None), ("terr1low", "scen_terr", {"ELEVERR": "-3"}, "leg 1: lowest", None), ("terr1high", "scen_terr", {"ELEVERR": "3"}, "leg 1: lowest", None),
 ("terr2", "scen_terr", {"LEG": "2"}, "end phase PARKED", None), ("terr2hill", "scen_terr", {"LEG": "2", "HILLD": "500", "HILLH": "60", "START2": "1400"}, "end phase PARKED", None),
 ("cruise", "scen_cruise", {}, "crashed=false", None), ("cruise200", "scen_cruise", {"CRZ": "200"}, "crashed=false", None), ("corner", "scen_cruise", {"CORNER": "2500"}, "crashed=false", None),
 ("airboot", "scen_airboot", {}, "started as AIR", "crashed=true"), ("airbootlow", "scen_airboot", {"AGL": "15"}, "started as AIR", "crashed=true"), ("airboothill", "scen_airboot", {"AGL": "40", "GH": "50"}, "started as AIR", "crashed=true"),
 ("curve300", "scen_curve", {"CURVE": R + "/curves/high_air.json", "CRZ": "300"}, "phase=PARKED crz=300", "ALPHA PROT"), ("curve600", "scen_curve", {"CURVE": R + "/curves/high_air.json", "CRZ": "600"}, "phase=PARKED crz=600", "ALPHA PROT"),
 ("turn600", "scen_curve", {"CURVE": R + "/curves/high_air.json", "CRZ": "600", "TURN": "1", "VMO": "85"}, "phase=PARKED crz=600", "SAGGED"),
 ("back", "scen_back", {}, "phase=PARKED", "crashed=true"),
 ("ga", "review2_ga", {}, "TAILSTRIKE ticks 0", None), ("wing", "review2_wing", {"TH": "7", "AIL": "4", "HOLD": "4", "H": "5"}, "exit 0", None),
 ("mtnbelly", "scen_mtn", {"RADAR": "down", "MH": "120"}, "PASS MTN", None), ("mtnboth", "scen_mtn", {"RADAR": "down,fwd", "MH": "80", "MW": "500"}, "PASS MTN", None),
 ("mtnhigh", "scen_mtn", {"RADAR": "down,fwd", "MH": "150", "MW": "700", "CRZ": "200"}, "PASS MTN", None), ("circle", "scen_circle", {}, "exit 0", None), ("ctlchk", "scen_ctlchk", {"SURFINV": "roll", "GNDSOFT": "1"}, "CORRECTED", None), ("air", "scen_air", {}, "PASS", "FAIL"), ("ui", "scen_ui", {}, "PASS", "FAIL"), ("ui2", "scen_ui2", {}, "PASS", "FAIL"),
 ("resume_wp", "scen_resume", {"KIND": "wp"}, "PASS", "FAIL"), ("destplain", "scen_dest", {"KIND": "plain"}, "PASS", "FAIL"), ("desthold", "scen_dest", {"KIND": "hold"}, "PASS", "FAIL"), ("destappr", "scen_dest", {"KIND": "appr"}, "PASS", "FAIL"), ('keyW', 'proofs/gen', {'TRIG': 'F.M.phase=="APPROACH" and F.S.ra<120', 'DO': 'SIM.keys[87]=true', 'TRIG2': 'ST.t1 and el>ST.t1+1.5', 'DO2': 'SIM.keys[87]=nil'}, 'YOU ARE FLYING', 'crashed=true'),
 ('keyD', 'proofs/gen', {'TRIG': 'F.M.phase=="APPROACH" and F.S.ra<75', 'DO': 'SIM.keys[68]=true', 'TRIG2': 'ST.t1 and el>ST.t1+1.0', 'DO2': 'SIM.keys[68]=nil'}, 'YOU ARE FLYING', 'crashed=true'),
 ('liftdir', 'proofs/curve_lift', {'CURVE': 'curves/high_air.json', 'CRZ': '600', 'TURN': '1', 'EARLY': 'dir 1'}, 'liftT still set in cruise=false', 'crashed=true'),
 ('destflare', 'proofs/gen', {'TRIG': 'F.M.phase=="FLARE"', 'CMD': 'dest C/09'}, 'ARRIVED B/36', 'crashed=true'),
 ('clock120', 'proofs/gen', {'START': 'gnd', 'TRIG': 'F.M.phase=="FLARE" and F.S.ra<18', 'DO': 'SIM.t=SIM.t+120'}, 'ARRIVED B/36', 'crashed=true'),
 ('clockrot', 'proofs/gen', {'START': 'gnd', 'TRIG': 'F.M.phase=="TAKEOFF" and F.M.rotate', 'DO': 'SIM.t=SIM.t+7'}, 'ARRIVED B/36', 'RTO'),
 ('rwyedit', 'proofs/gen', {'TRIG': 'F.M.phase=="APPROACH" and F.S.ra<60', 'CMD': 'rwy ends B 300 -26000 300 -27500 63'}, 'LANDING THERE NOW', 'crashed=true'),
 ('frozenW', 'scen_resume', {'KIND': 'wp', 'FREEZE': '8', 'NO_WOW': '1'}, 'PASS RESUME', 'crashed=true'),
 ('engcrz', 'scen_eng', {'WHEN': 'crz'}, 'ENGINE 1 OUT - LAND SOON', 'crashed=true'), ('engroll', 'scen_eng', {'WHEN': 'roll'}, 'RTO: ENGINE 1', 'LIFTOFF'),
 ('engrot', 'scen_eng', {'WHEN': 'rot', 'RLEN': '2000'}, 'RTO: ENGINE 1', 'LIFTOFF'), ('engback', 'scen_eng', {'WHEN': 'crz', 'BACK': '30'}, 'phase=PARKED', 'crashed=true'),
 ('fdslow', 'scen_power', {'WHEN': 'crz', 'KIND': 'slow0', 'DEAD': 'all', 'MEMFS': '1'}, 'LANDED IN THE FIELD: CHECK', 'crashed=true'), ('fdstep', 'scen_power', {'WHEN': 'crz', 'KIND': 'st70', 'DEAD': 'all', 'MEMFS': '1'}, 'ARRIVED SIM', 'FADING'),
 ('fdwob', 'scen_power', {'WHEN': 'crz', 'KIND': 'wob', 'DEAD': 'all', 'MEMFS': '1'}, 'ARRIVED SIM', 'FADING'), ('fddip', 'scen_power', {'WHEN': 'clb', 'KIND': 'dip10', 'DEAD': 'all', 'MEMFS': '1'}, 'ARRIVED SIM', 'FADING'),
 ('engga', 'scen_eng', {'WHEN': 'crz', 'BACK': '4'}, 'RUNNING AGAIN', 'crashed=true'),
 ('engall', 'scen_eng', {'WHEN': 'crz', 'DEAD': 'all', 'BACK': '8'}, 'ARRIVED SIM', 'crashed=true'), ('engnone', 'scen_eng', {'WHEN': 'none'}, 'ARRIVED SIM', 'ENGINE'),
 ('para', 'scen_para', {'MEMFS': '1'}, 'PASS several runways', None), ('paraland', 'scen_paraland', {'MEMFS': '1'}, 'ALL PASS', None), ('hmap', 'scen_hmap', {'MEMFS': '1'}, 'ALL PASS', None), ('zloop43', 'scen_zoneloop', {'MEMFS': '1', 'SEED': '43'}, 'PASS ZLOOP', 'FAIL ZLOOP'), ('zloop114', 'scen_zoneloop', {'MEMFS': '1', 'SEED': '114'}, 'PASS ZLOOP', 'FAIL ZLOOP'), ('find', 'scen_find', {'MEMFS': '1'}, 'ALL PASS', 'FAIL'), ('diskfull', 'scen_diskfull', {'MEMFS': '1'}, 'ALL PASS', 'FAIL'), ('zone', 'scen_zone', {'MEMFS': '1'}, 'ALL PASS', 'FAIL'), ('ezzone', 'scen_ezzone', {'MEMFS': '1'}, 'ALL PASS', ' FAIL'), ('zfly', 'scen_zfly', {'MEMFS': '1', 'SEED': '80'}, 'ARRIVED inside 0 s', 'ERR'), ('zflysmall', 'scen_zfly', {'MEMFS': '1', 'SEED': '9', 'SMALL': '1'}, 'ARRIVED inside 0 s', 'ERR'), ('zflypk', 'scen_zfly', {'MEMFS': '1', 'SEED': '21', 'PK': '1'}, 'ARRIVED inside 0 s', 'ERR'), ('mapctl', 'scen_mapctl', {'MEMFS': '1'}, 'ALL PASS', 'FAIL|ERR'), ('zflystale', 'scen_zfly', {'MEMFS': '1', 'FIX': '1', 'STALE': '1'}, 'FLOWN 1 30', 'ERR'), ('zflyin', 'scen_zfly', {'MEMFS': '1', 'SEED': '3', 'WHAT': 'in'}, 'ARRIVED inside', 'ERR'), ('hmapfly', 'scen_real', {'MEMFS': '1', 'HM': '64', 'SEED': '11', 'LEN': '1500', 'KIND': 'mountains'}, 'PARKED lowest', 'OFF THE'), ('turnround', 'scen_turn', {}, 'ALL PASS', None), ('turnrw', 'scen_turnrw', {}, 'ALL PASS', None), ('bootroll', 'scen_reboot', {'WHEN': 'roll60'}, 'crashed=false phase=PARKED', None),
 ('bootroll5', 'scen_reboot', {'WHEN': 'roll60', 'PLANE': 'tools/sim/planes40/5.lua', 'MEMFS': '1'}, 'crashed=false phase=PARKED', None), ('bootro', 'scen_reboot', {'WHEN': 'ro'}, 'crashed=false phase=PARKED', None),
 ('bootlift', 'scen_reboot', {'WHEN': 'lift'}, 'crashed=false phase=PARKED', None), ('bootfield', 'scen_wrap', {'WRAP': 'tools/sim/scen_eng.lua', 'OFFWHEN': 'F.PLAN.dest=="FIELD" and S.ra<60', 'WHEN': 'none', 'FUEL0': '1500', 'FAR': '1', 'DUR': '700'}, 'crashed=false phase=PARKED', None),
 ('easy2stops', 'scen_easy2', {'CASE': 'stops'}, 'ALL PASS', None), ('easy2abort', 'scen_easy2', {'CASE': 'abort'}, 'ALL PASS', None), ('easy2speed', 'scen_easy2', {'CASE': 'speed'}, 'ALL PASS', None), ('easy2dest', 'scen_easy2', {'CASE': 'dest'}, 'ALL PASS', None),
 ('ga40', 'scen_ga', {'AT': '40', 'SIDE': 'L'}, 'PASS', None), ('ga5', 'scen_ga', {'AT': '5', 'SIDE': 'R'}, 'PASS', None),
 ('scr_top', 'scen_screens', {'CASE': 'top'}, 'PASS', 'FAIL'), ('scr_cover', 'scen_screens', {'CASE': 'cover'}, 'PASS', 'FAIL'), ('scr_two', 'scen_screens', {'CASE': 'two'}, 'PASS', 'FAIL'), ('scr_cable', 'scen_screens', {'CASE': 'cable'}, 'PASS', 'FAIL'), ('scr_router', 'scen_screens', {'CASE': 'router'}, 'PASS', 'FAIL'), ('scr_grey', 'scen_screens', {'CASE': 'grey'}, 'PASS', 'FAIL'), ('scr_greymon', 'scen_screens', {'CASE': 'greymon'}, 'PASS', 'FAIL'), ('scr_small', 'scen_screens', {'CASE': 'small'}, 'PASS', 'FAIL'), ('scr_none', 'scen_screens', {'CASE': 'none'}, 'PASS', 'FAIL'), ('scr_inst', 'scen_screens', {'CASE': 'inst'}, 'PASS', 'FAIL'),
 ('short540', 'scen_shortto', {'LEN': '540'}, 'PASS | lift at 4', None), ('short440', 'scen_shortto', {'LEN': '440'}, 'T/O RWY SHORT', 'FAIL'), ('short850', 'scen_shortto', {'LEN': '850', 'Q': '0'}, 'PASS | lift at', None),
 ('eng2a', 'scen_eng2', {'SEED': '9012'}, ' OK', 'CRASH'), ('eng2b', 'scen_eng2', {'SEED': '9015'}, ' OK', 'CRASH'), ('eng2c', 'scen_eng2', {'SEED': '9025'}, ' OK', 'CRASH'), ('heavyto', 'scen_heavyto', {'LEN': '540', 'MK': '1.1'}, 'SHORTTO 540: PASS', None), ('boot2', 'scen_boot2', {'WHEN': "M.phase=='TAKEOFF' and S.V>74", 'OFF': '1.6'}, 'BOOT2 PASS', None), ('floatheal', 'scen_floatheal', {}, 'FLOATHEAL PASS', None), ('near1', 'scen_near', {'SEED': '3', 'GUST': '2'}, 'NEAR 3 OK', 'CRASH'),
 ('groundset', 'scen_groundset', {'MEMFS': '1'}, 'ALL PASS', 'FAIL'), ('logset', 'scen_logset', {'MEMFS': '1', 'DISK': '1'}, 'ALL PASS', 'FAIL'), ('fulldisk', 'scen_full', {}, 'restarted 0 times', 'crashed=true'), ('prolim', 'scen_prolim', {}, 'ALL PASS', 'FAIL'), ('prolimslow', 'scen_prolim', {'PLANE': 'tools/sim/planes60/14.lua', 'MEMFS': '1', 'SV': '0.35'}, 'ALL PASS', 'FAIL'), ('prolimfast', 'scen_prolim', {'PLANE': 'tools/sim/planes60/31.lua', 'MEMFS': '1', 'SV': '1.4'}, 'ALL PASS', 'FAIL'), ('words', 'scen_words', {}, 'ALL PASS', 'FAIL'), ('storage', 'scen_storage', {'MEMFS': '1', 'DISK': '900000'}, 'ALL PASS', 'FAIL'), ('torn', 'scen_torn', {'FILE': '/airports.txt'}, 'runways=4', None), ('newcomer', 'scen_new', {'PLANE': 'tools/sim/planes40/5.lua', 'MEMFS': '1'}, 'ALL PASS', None), ('fuelfield', 'scen_eng', {'WHEN': 'none', 'FUEL0': '2100', 'FAR': '1'}, 'LANDED IN THE FIELD: FILL', 'crashed=true'), ('fuellow', 'scen_eng', {'WHEN': 'none', 'FUEL0': '2100', 'FAR': '1', 'NEAR': '1'}, 'ARRIVED NEAR/18', 'crashed=true'), ('fuelok', 'scen_eng', {'WHEN': 'none', 'FUEL0': '20000'}, 'ARRIVED SIM', 'FUEL'),
 ('triesoth', 'scen_tries', {'OTHER': '1'}, 'dest=OTH/18 phase=PARKED', 'crashed=true'), ('triesall', 'scen_tries', {}, 'hold=true', 'crashed=true'),
 ('leftv', 'scen_left', {'ORDER': 'v'}, 'phase=PARKED', 'crashed=true'), ('leftl', 'scen_left', {'AX': 'lat', 'ORDER': 'lv'}, 'phase=PARKED', 'crashed=true'),
 ('map', 'scen_map', {}, 'ALL PASS', None), ('newrwy', 'scen_newrwy', {}, 'ALL PASS', None),
 ('stop', 'scen_stop', {}, 'landed at the destination          PASS', 'FAIL'),
 ('rtofly', 'scen_rtofly', {'HOW': 'fly', 'AT': '1.4'}, 'END phase=PARKED', 'crashed=true'),
 ('holddry', 'scen_holddry', {'AT': '100', 'FUEL0': '9000'}, 'PARKED', 'crashed=true'),
 ('slam', 'scen_slam', {'DLAG': '0.1', 'SEED': '3'}, 'alarms=0', 'attempt'), ('slam4', 'scen_slam', {'DLAG': '0.4', 'SEED': '2'}, 'alarms=0', 'attempt'),
 ('fuelscr', 'scen_fuelscr', {}, 'PASS FUELSCR', None),
 ('drill', 'scen_drill', {'RUD': '12'}, 'PASS DRILL', 'crashed=true'),
 ('engoff_keep', 'scen_engoff', {'MODE': 'keep'}, 'PASS ENGOFF', 'crashed=true'),
 ('engoff_false', 'scen_engoff', {'MODE': 'false'}, 'PASS ENGOFF', 'crashed=true'),
 ('engoff_em', 'scen_engoff', {'MODE': 'em'}, 'PASS ENGOFF', 'crashed=true'),
 ('engoff_roll', 'scen_engoff', {'MODE': 'roll'}, 'PASS ENGOFF', 'crashed=true'),
 ('boot3m', 'scen_resume', {'KIND': 'rwy', 'Z': '-21900', 'AGL': '3'}, 'RESTARTED: STILL LANDING', 'TAILSTRIKE'),
 ("handmanlnav", "scen_hand", {"KIND": "man", "BACK": "lnav"}, "PASS", "FAIL"), ("handoffvnav", "scen_hand", {"KIND": "off", "BACK": "vnav"}, "PASS", "FAIL"), ("handaltlnav", "scen_hand", {"KIND": "alt", "BACK": "lnav"}, "PASS", "FAIL"), ("frozen", "scen_resume", {"KIND": "wp", "FREEZE": "8"}, "PASS", "FAIL"), ("resume_rwy", "scen_resume", {"KIND": "rwy", "Z": "-20500", "AGL": "45"}, "PASS", "FAIL"), ("resume_hold", "scen_resume", {"KIND": "hold"}, "PASS", "FAIL"),
 ("circlow", "scen_circlow", {"LOW": "20"}, "PASS", "FAIL"), ("circ70", "scen_circlow", {"LOW": "70"}, "PASS", "FAIL"),
 ("levair", "scen_lever", {"MODE": "air"}, "SPEED AUTO: athr=SPD", "FAIL"), ("levrto", "scen_lever", {"MODE": "rto"}, "phase=PARKED", "FAIL"), ("levstuck", "scen_lever", {"MODE": "stuck"}, "readOnly=true", "FAIL"), ("fast", "scen_fast", {"LV": "9"}, "PASS FAST", "FAIL FAST"), ("holddir", "scen_hold", {"CRS": "109"}, "HOLD entry=DIRECT", "phase=AIR"), ("holdpar", "scen_hold", {"CRS": "250"}, "HOLD entry=PARALLEL", "phase=AIR"), ("holdtear", "scen_hold", {"CRS": "330"}, "HOLD entry=TEARDROP", "phase=AIR"), ("holdpro", "scen_holdmc", {}, "phase=PARKED", "phase=AIR"), ("loc", "scen_loc", {"OFF": "180", "DIST": "11800"}, "PARKED", "ga=true"),
 # the terrain line (MSA): never below it but for takeoff, approach, landing, go-around (scen_msa.lua); v126 fails msawp msaboth msaplan msagah msa500 msa500wp msa500ga msaclb msahills msapl8
 ("msabase", "scen_msa", {"CASE": "base", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msawp", "scen_msa", {"CASE": "lowwp", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msacrz", "scen_msa", {"CASE": "lowcrz", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msaboth", "scen_msa", {"CASE": "lowboth", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msacirc", "scen_msa", {"CASE": "circle", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msahold", "scen_msa", {"CASE": "holdalt", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msaplan", "scen_msa", {"CASE": "planhold", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msadiv", "scen_msa", {"CASE": "divert", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msaga", "scen_msa", {"CASE": "ga", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msamaalt", "scen_msa", {"CASE": "maalt", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msagah", "scen_msa", {"CASE": "gahand", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msalate", "scen_msa", {"CASE": "late", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msarer", "scen_msa", {"CASE": "reroute", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msacurve", "scen_msa", {"CASE": "curve", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msanear", "scen_msa", {"CASE": "near", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msaext", "scen_msa", {"CASE": "ext", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msaboot", "scen_msa", {"CASE": "boot", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msabootf", "scen_msa", {"CASE": "bootfin", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msanorth", "scen_msa", {"CASE": "north", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msafree", "scen_msa", {"CASE": "free", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msagone", "scen_msa", {"CASE": "destgone", "CURVE": "curves/high_air.json"}, "PASS MSA", "FAIL MSA"),
 ("msa500", "scen_msa", {"CASE": "base", "CURVE": "curves/high_air.json", "LINE": "500"}, "PASS MSA", "FAIL MSA"),
 ("msa500wp", "scen_msa", {"CASE": "lowwp", "CURVE": "curves/high_air.json", "LINE": "500"}, "PASS MSA", "FAIL MSA"),
 ("msa500ga", "scen_msa", {"CASE": "ga", "CURVE": "curves/high_air.json", "LINE": "500"}, "PASS MSA", "FAIL MSA"),
 ("msaclb", "scen_msa", {"CASE": "clbalt", "CURVE": "curves/high_air.json", "LINE": "500"}, "PASS MSA", "FAIL MSA"), ("msahills", "scen_msa", {"CASE": "ga", "CURVE": "curves/high_air.json", "LINE": "163"}, "PASS MSA", "FAIL MSA"),
 ("msapl8", "scen_msa", {"CASE": "lowboth", "CURVE": "curves/high_air.json", "PLANE": "tools/sim/planes40/8.lua", "MEMFS": "1", "DUR": "3500"}, "PASS MSA", "FAIL MSA"),
 ("msaui", "scen_msaui", {"CURVE": "curves/high_air.json"}, "MSAUI GOOD", None),
 # planes with propellers (tools/sim/mkprop.py): setup in the game, two flights with both landings. W: 10 % less thrust and 10 % more mass than the profile says, gusts
 *[(n, "scen_prop", dict(PLANE="tools/sim/planesprop/%s.lua" % p, MEMFS="1", **(W if n[-1] == "W" else {}), **x), t, no) for n, p, x, t, no in [
  ("propslow", "light5", {}, PG, "STOPPED"), ("proplight", "light1", {}, PG, "WEIGHED"), ("propjolt", "light1", {"JOLT": "1"}, PG, "STOPPED"), ("proplightW", "light1", {}, PG, "STOPPED"), ("proprevW", "light1b", {}, PG, "STOPPED"),
  ("proplight2", "light2", {}, PG, "STOPPED"), ("proptailW", "tail1", {}, PG, "STOPPED"), ("propmedW", "med1", {}, PG, "STOPPED"), ("propmed2W", "med2", {}, PG, "STOPPED"),
  ("propsharedW", "med2s", {}, PG, "STOPPED"), ("propbig2W", "big2", {}, PG, "STOPPED"), ("propbig4W", "big4", {}, PG, "STOPPED"), ("propweak", "weak1", {}, PG, "STOPPED"),
  ("propno", "tooweak", {}, "RTO: TOO LITTLE THRUST", "LIFTOFF"), ("prophalf", "med1", {"THRF": "0.5"}, "END PROP GOOD", "STOPPED"), ("propdouble", "med1", {"THRF": "2"}, "END PROP GOOD", "STOPPED"),
  # nothing to read at the propellers (no Create: Avionics): the setup asks for the size, a stopped one is noticed by the thrust that is missing
  ("propstop1", "med2", {"DEAD": "1", "DEADT": "4.5", "NOPROPREAD": "1"}, "RTO: A PROPELLER GIVES NO THRUST", "LIFTOFF"), ("propstop2", "big2", {"DEAD": "12", "DEADT": "4.5", "NOPROPREAD": "1"}, "RTO: A PROPELLER GIVES NO THRUST", "LIFTOFF"),
  ("propstop3", "med2", {"DEAD": "1", "DEADT": "0", "NOPROPREAD": "1"}, "RTO: ONLY", "LIFTOFF"),
  ("proplag", "real1", {"HOLE": "4"}, PG, "WEIGHED"), ("proplag2", "light2", {"HOLE": "7"}, PG, "WEIGHED"),      # the server stands still for 0.2 s on the roll
  ("propnoread", "med2", {"NOPROPREAD": "1"}, PG, "STOPPED"), ("propnoread2", "med2", {"NOPROPREAD": "1", "SETUPONLY": "1"}, "SETUP ASKS FOR THE SIZE", "NOT DONE"),
  ("propgoneread", "med2", {"NOPROPREAD": "1", "PRE": "tools/sim/planesprop/med2_out.txt", "SETUPARG": "check"}, PG, "STOPPED"),      # the file says where they are, but they cannot be read
  # they can be read: no question, a stopped one is seen within half a second and named, never one that runs (gusts of 4 m/s)
  ("propasks", "big4", {"SETUPONLY": "1"}, "SETUP: done", "SETUP ASKS"), ("propseen1", "four", {"PBAD": "1:1=stop", "WHEN": "cruise", "MAXN": "0.5"}, "END PROP GOOD", "TOO LATE"),
  ("propseen2", "big4", {"PBAD": "1:1=over", "WHEN": "climb", "MAXN": "0.5"}, "OVERSTRESSED - LAND SOON", "TOO LATE"), ("propseen3", "med2s", {"PBAD": "1:2=loose", "DEADV": "15", "MAXN": "0.5"}, "RTO: PROPELLER 1 (LEFT) NOT ASSEMBLED", "TOO LATE"),
  ("propseen4", "four", {"PBAD": "2:1=stop", "WHEN": "final", "MAXN": "0.5"}, "END PROP GOOD", "TOO LATE"), ("propseen5", "light5", {"PBAD": "1:3=stop", "WHEN": "cruise", "MAXN": "0.5"}, "END PROP GOOD", "TOO LATE"),
  ("propback", "four", {"PBAD": "1:1=stop", "WHEN": "cruise", "BACKT": "5"}, "RUNS AGAIN", "TOO LATE"),
  ("proprud", "med2", {"PBAD": "1:1=stop", "WHEN": "cruise", "RUD": "12"}, "END PROP GOOD", "TOO LATE"),      # with a strong rudder also a plane with two propellers comes down on one
  *[("propgust%d" % i, p, {"GUST": "4", "SEED": str(i)}, "END PROP", "FALSE ALARM") for i, p in ((1, "med2"), (2, "four"), (3, "light5"), (4, "big2"), (5, "med2s"), (6, "big4"))],
  ("propwarn", "med2", {"SETUPBAD": "1:1=over", "FIX": "1"}, "is OVERSTRESSED", "NOT GOOD"), ("propwarn2", "med2s", {"SETUPBAD": "1:2=stop", "FIX": "1"}, "ONE SIDE", "NOT GOOD"),
  ("propnose", "light5", {"MASSF": "0.95"}, PG, "STOPPED"),      # so slow that it sinks less on the glideslope than the flare asked for: it put the nose down and hit nose first
  # the file knows the plane but has the direction of the propeller the wrong way round: the check in the game puts it right
  ("propsign", "light1b", {"PRE": "tools/sim/planesprop/light1b_wrongsign.txt", "SETUPARG": "check"}, "END PROP GOOD", "STOPPED")]]]
AO = {"PPDIR": "tools/sim/pptest", "LEN": "1600", "MEMFS": "1"}      # the slot for add-ons: one that works, one that fails in everything, one that is no Lua at all
J += [("aoslot", "scen_apt", dict(AO, PP="link,voice,hud"), ("AO note LIFTOFF", "AO loop runs", "voice.loop", "hud: ", "END phase=PARKED", "overrun=false"), "CTRL"),
      ("aoveto", "scen_apt", dict(AO, PP="link", AOVETO="1"), ("AO veto", "RUNWAY IN USE", "END phase=PARKED"), "LIFTOFF")]
C = {"MEMFS": "1", "SETUP": "src/setup.lua"}      # a circuit fits the aircraft: a slow one does not fly 12 km out for it (before: 842, 1596 and 596 s for the first one)
J += [("levfar", "scen_lever", {"MODE": "air", "LEVAT": "9,9,9", "LEVFAR": "1"}, "SPEED AUTO: athr=SPD", "FAIL")]
J += [("fuelman", "scen_fuelman", {"MEMFS": "1", "EARS": "1"}, "FUELMAN PASS", "FAIL")]
J += [("fapi_" + n, "scen_fuelapi", dict({"MEMFS": "1", "EARS": "1"}, **e), "PASS FUELAPI", "FAIL FUELAPI") for n, e in (      # fuel told by another program; told nothing: it assumes that there is enough
      [(h, {"HOW": h}) for h in ("none", "radio", "bad", "crash", "gone", "event", "wire", "file", "prog")] + [("minutes", {"HOW": "event", "SAY": "minutes"}), ("burn", {"HOW": "file", "SAY": "burn"})]
      + [("low_" + h + y, {"HOW": h, "SAY": y, "TANK": "330", "WANT": "low"}) for h, y in (("event", "amount"), ("wire", "minutes"), ("file", "burn"), ("prog", "amount"))])]
J += [("feed" + n, "scen_feed", dict({"MEMFS": "1"}, **{k: str(v) for k, v in e.items()}), "PASS FEED", "FAIL FEED") for n, e in (      # tanks that fill up in flight, engines that cannot tell their fuel: no false warning, and the right one when the supply ends
      ("steady", dict(FUEL0=1000, BURN=60, FEED=60, LEARN=30)), ("gush", dict(FUEL0=1000, BURN=60, FEED=45, FEEDPER=9)), ("big", dict(FUEL0=6000, BURN=60, FEED=30, FEEDPER=35)), ("weak", dict(FUEL0=1000, BURN=60, FEED=16)),
      ("noread", dict(NOFUELREAD=1)), ("ends", dict(FUEL0=6000, BURN=60, FEED=60, FEEDEND=120, WANT="low", DUR=900)), ("endsl", dict(FUEL0=6000, BURN=60, FEED=60, FEEDEND=100, WANT="low", DUR=900, LEARN=60)),
      ("none", dict(FUEL0=6000, BURN=60, WANT="low", DUR=900, LEARN=60)))]
J += [("setnosable", "scen_flap", dict(C, PLANE="tools/sim/planes60/14.lua", SETUPONLY="1", NOSABLE="1", SHOTS="1"), "SETUP: done", "NOT DONE")]      # the mod CC: Sable is missing at first: setup says so and goes on when it is there
J += [("setmon", "scen_flap", dict(C, PLANE="tools/sim/planes60/14.lua", SETUPONLY="1", FARMON="3,1,0 3,2,0"), "SETUP MONITORS 1", "NOT DONE"),      # a monitor only the router reaches: two blocks of one screen = one entry
      ("setmon_n", "scen_flap", dict(C, PLANE="tools/sim/planes60/31.lua", SETUPONLY="1", FARMON="3,1,0 3,2,0", FARYES="n"), "SETUP MONITORS 0", "NOT DONE"), ("setmon_l", "scen_flap", dict(C, PLANE="tools/sim/planes60/14.lua", SETUPONLY="1", LATE="1"), "SETUP: done", "NOT DONE")]
J += [("circlight", "scen_circ", dict(C, PLANE="tools/sim/planesprop/light1.lua", FASTER="380"), "END CIRC GOOD", None), ("circslow", "scen_circ", dict(C, PLANE="tools/sim/planesprop/light5.lua", FASTER="620"), "END CIRC GOOD", None),
      ("circmed", "scen_circ", dict(C, PLANE="tools/sim/planesprop/med1.lua", FASTER="350", GUST="2", GV="1"), "END CIRC GOOD", None), ("circga", "scen_circ", dict(C, PLANE="tools/sim/planesprop/light2.lua", FASTER="700", GA="1"), "END CIRC GOOD", None),
      ("circjet", "scen_circ", dict(C, PLANE="tools/sim/planes60/24.lua", GUST="2"), "END CIRC GOOD", None),
      # the nose sinks into its wheel under full power: a good elevator was turned round (first real propeller plane, crashed)
      ("exact2", "scen_sfl", dict(C, PLANE="tools/sim/planes60/2.lua"), "END SFL FIRST TRY", None), ("exact5", "scen_sfl", dict(C, PLANE="tools/sim/planes60/5.lua"), "END SFL FIRST TRY", None),      # a runway of exactly the length it asks for
      ("exactto32", "scen_ton", dict(C, PLANE="tools/sim/planes60/32.lua"), "OK T1", "NOT UP"), ("exactto2", "scen_ton", dict(C, PLANE="tools/sim/planes60/2.lua"), "OK T1", "NOT UP"),      # a takeoff from a runway of exactly the stated length
      # FLEX: the least thrust the runway allows; full when it is short, a hill is ahead, or it turns out not to be enough; a stop when nothing helps
      ("flexlong", "scen_flex", {"MEMFS": "1", "RLEN": "1010", "WANT": "62", "LP": "to30=665"}, "END FLEX GOOD", None), ("flexmid", "scen_flex", {"MEMFS": "1", "RLEN": "900", "WANT": "80", "LP": "to30=665"}, "END FLEX GOOD", None),
      ("flexshort", "scen_flex", {"MEMFS": "1", "RLEN": "850", "WANT": "100", "LP": "to30=665"}, "END FLEX GOOD", None), ("flexhill", "scen_flex", {"MEMFS": "1", "RLEN": "1600", "HILL": "1", "WANT": "100", "LP": "to30=665"}, "END FLEX GOOD", None),
      ("flextoga", "scen_flex", {"MEMFS": "1", "RLEN": "1600", "SLOW": "0.75", "WANT": "TOGA", "LP": "to30=665"}, "END FLEX GOOD", None), ("flexstop", "scen_flex", {"MEMFS": "1", "RLEN": "1010", "SLOW": "0.6", "WANT": "STOP", "LP": "to30=665"}, "END FLEX GOOD", None),
      ("idle", "scen_idle", {"MEMFS": "1", "SLEEP": "1", "LEN": "1600"}, "IDLE PASS", "FAIL"), ("flexui", "scen_flexui", {"MEMFS": "1"}, "ALL PASS", "FAIL"), ("flapui", "scen_flapui", {"MEMFS": "1", "PLANE": "tools/sim/planesflap/50.lua", "SETUP": "src/setup.lua"}, "ALL PASS", "FAIL"),
      ("flapbad", "scen_flap", {"MEMFS": "1", "FLAPBAD": "1", "FLAPBADT": "1", "PLANE": "tools/sim/planesflap/31.lua", "SETUP": "src/setup.lua"}, "UNEVEN: UP, LANDING WITHOUT", "crashed true"), ("flapcirc", "scen_flapc", {"MEMFS": "1", "GA": "1", "RLEN": "2500", "FLK": "0.03 0.05 0.06 0.06 0.06 9", "PLANE": "tools/sim/planesflap/16.lua", "SETUP": "src/setup.lua"}, "FLAP GOOD", "BAD "), ("flexuitoga", "scen_flexui", {"MEMFS": "1", "TOGA": "1"}, "ALL PASS", "FAIL"),
      ("flexjet9", "scen_flex2", dict(C, PLANE="tools/sim/planes60/9.lua"), " OK T1", "NOT UP"), ("flexjet20", "scen_flex2", dict(C, PLANE="tools/sim/planes60/20.lua"), " OK T1", "NOT UP"),
      ("circsag", "scen_circ", dict(C, PLANE="tools/sim/planesprop/real1.lua", SAG="24,3,1.2"), "END CIRC GOOD", None), ("circsag2", "scen_circ", dict(C, PLANE="tools/sim/planesprop/light1.lua", SAG="24,3,1.2"), "END CIRC GOOD", None),
      ("logdisk", "scen_logdisk", dict(C, PLANE="tools/sim/planes60/24.lua", DISK="90000"), "LOGDISK OK", "LOGDISK WRONG"), ("logdisk2", "scen_logdisk", dict(C, PLANE="tools/sim/planesprop/light1.lua", DISK="600000"), "LOGDISK OK", "LOGDISK WRONG")]
# the terrain map (heights.dat): foreign aircraft back between hills, takeoffs between hills, a map with a gap
J += [("steep%s_%d" % (n, g), "scen_steep", dict(C, PLANE="tools/sim/planes60/%s.lua" % n, GS=str(g), GUST=str(gu), SEED=str(sd), NEED="1.06", STOP=str(st)), "STEEP OK", "STEEP BAD")      # a steep approach needs less runway: the firm round-out, on a runway of about the length it asks for
      for n, g, gu, sd, st in (("10", 8, 0, 3, 780), ("29", 8, 0, 3, 420), ("34", 8, 0, 3, 780), ("43", 8, 0, 3, 900), ("25", 8, 0, 3, 480), ("25", 15, 4, 3, 720), ("53", 8, 0, 3, 720), ("24", 15, 0, 3, 850))]
_P = lambda n, sd: {"MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/%s.lua" % n, "SEED": sd}
J += [("oppui", "scen_oppui", dict(_P("1", "1"), CELL="128", X0="-28000", Z0="-32000", NPK="0", WALL="7000 7000 170", RUDON="1"), "ALL PASS", "FAIL")]
J += [("eng4_%s" % n, "scen_eng4", {"MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/%s.lua" % n, "YAWGEO": "1", "RUDON": "1", "LIM": "1500", "ENG": "1", "WHEN": w}, "rw=on", "CRASH") for n, w in (("57", "climb"), ("11", "cruise"), ("31", "lift"))]      # a dead engine on other jets, yaw from their geometry
J += [("cvm", "scen_cvm", {"MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/5.lua"}, "CVM PASS", None)]
J += [(n, "scen_realland", dict({"MEMFS": "1", "SETUP": "src/setup.lua", "RUDON": "1", "TO": "TST", "PLANE": "tools/sim/" + pl + ".lua"}, **e), "REAL PASS", "REAL FAIL") for n, pl, e in (("real9", "planes60/9", {"END": "22", "NOHILL": "1"}), ("real14", "planes60/14", {"END": "22", "NOHILL": "1"}), ("real16", "planes60/16", {"END": "22", "NOHILL": "1"}), ("real34", "planes60/34", {"END": "22", "NOHILL": "1", "WANT": "alive"}), ("realp", "planesprop/light2", {"END": "04"}), ("realno", "planes60/20", {"END": "04", "WANT": "refused"}))]
J += [(n, "scen_realhold", {"MEMFS": "1", "SETUP": "src/setup.lua", "RUDON": "1", "TO": "TST", "END": "22", "PLANE": "tools/sim/" + pl + ".lua", "AT": at, "SIDE": "R"}, "HOLD PASS", "HOLD FAIL") for n, pl, at in (("rhold20", "planes60/20", "90"), ("rhold16", "planes60/16", "150"), ("rholdp", "planesprop/light2", "90"))]
J += [("hdgturn" + str(i), "scen_hdgturn", {"MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/" + pl + ".lua"}, "HDGT PASS", "HDGT FAIL") for i, pl in enumerate(("planes60/19", "planes60/57", "planesprop/light2", "planes60/16"), 1)]      # a heading selected by hand: slow rollers swung to and fro
J += [("rholdl2", "scen_realhold", {"MEMFS": "1", "SETUP": "src/setup.lua", "RUDON": "1", "TO": "TST", "END": "22", "PLANE": "tools/sim/planesprop/light2.lua", "AT": "150", "SIDE": "L"}, "HOLD PASS", "HOLD FAIL")]
J += [(n, "scen_realland", dict({"MEMFS": "1", "SETUP": "src/setup.lua", "RUDON": "1", "PLANE": "tools/sim/" + pl + ".lua"}, **e), "REAL PASS", "REAL FAIL") for n, pl, e in (("real19h", "planes60/19", {"FROM": "HOME", "TO": "TST", "END": "22"}), ("resc13", "planes60/13", {"HMAP": "tools/sim/data/peaks.dat", "FROM": "TEST", "TO": "TST", "END": "04", "SAYS": "PEAKS? [AI][HN]", "BY": "2400"}), ("rhome5", "planes60/5", {"HMAP": "tools/sim/data/peaks.dat", "FROM": "TEST", "TO": "TST", "END": "04", "SAYS": "NO ANSWER: GOING TO HOME", "BY": "2400"}), ("rhome25", "planes60/25", {"HMAP": "tools/sim/data/peaks.dat", "FROM": "TEST", "TO": "TST", "END": "04", "SAYS": "NO ANSWER: GOING TO HOME", "BY": "2400"}), ("rpeak59", "planes60/59", {"HMAP": "tools/sim/data/peaks.dat", "FROM": "TEST", "TO": "TST", "END": "04"}), ("rpeak60", "planes60/60", {"HMAP": "tools/sim/data/peaks.dat", "FROM": "TEST", "TO": "TST", "END": "04"}), ("rwhere", "planesprop/light1", {"FROM": "HOME", "TO": "TEST", "END": "36", "ASKED": "1", "AT": "90", "BACK": "TST/22"}), ("rback48", "planes60/48", {"FROM": "TST", "REV": "1", "TO": "TEST", "END": "18", "AT": "25", "BACK": "TST/04"}), ("rback16", "planes60/16", {"FROM": "TEST", "TO": "TST", "END": "22", "AT": "60", "BACK": "TEST/18"}), ("rshort31", "planes60/31", {"FROM": "TEST", "TO": "HOME", "END": "04", "SAYS": "^HOME/04 IS TOO SHORT: %d+ m, NEEDS"}), ("real39", "planes60/39", {"TO": "TST", "END": "22"}), ("real53", "planes60/53", {"FROM": "TST", "TO": "TEST", "END": "36"}), ("real57h", "planes60/57", {"FROM": "TST", "REV": "1", "TO": "HOME", "END": "04"}), ("reall2", "planesprop/light2", {"REV": "1", "TO": "TST", "END": "04"}))]      # crashes over the real land, 2026-12-24
J += [("mtn12", "scen_pmtn", _P("12", "2"), "ARRIVED A/22", "GO AROUND"), ("mtn31", "scen_pmtn", _P("31", "4"), "ARRIVED A/22", "GO AROUND"), ("mtn19", "scen_pmtn", _P("19", "3"), "ARRIVED A/22", "GO AROUND"),
      ("mtn14", "scen_pmtn", _P("14", "2"), "ARRIVED A/22", "GO AROUND"), ("faultown", "scen_fault", {"FAULT": "all", "FWHEN": "S.ra>45"}, "END FAULT all PASS", None), ("faultfl", "scen_fault", {"FAULT": "all", "FWHEN": "M.phase=='FLARE' and S.ra<8"}, "END FAULT all PASS", None), ("faultrt", "scen_fault", {"FAULT": "route", "FWHEN": "S.ra>45", "MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/6.lua"}, "END FAULT route PASS", None), ("faulttune", "scen_fault", {"FAULT": "all", "FWHEN": "F.api.FR.tune and S.ra>20 and math.abs(S.roll)>5", "MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/13.lua"}, "END FAULT all PASS", None), ("faultweak", "scen_fault", {"FAULT": "all", "FWHEN": "S.ra>45", "MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/20.lua"}, "END FAULT all PASS", None), ("mtn52", "scen_pmtn", _P("52", "1"), "ARRIVED A/22", "GO AROUND"), ("mtn31c", "scen_pmtn", _P("31", "1"), ("LANDED", "into A/22"), "GOING TO B"),
      ("mtndep", "scen_real", {"MEMFS": "1", "REV": "1", "SEED": "5", "KIND": "mountains", "HM": "64", "LEN": "1500"}, "A/36", "NOT FLOWN"), ("mtndep2", "scen_real", {"MEMFS": "1", "REV": "1", "SEED": "34", "KIND": "mountains", "HM": "64", "LEN": "1500"}, "touched", None),
      ("mtngap", "scen_real", {"MEMFS": "1", "SEED": "112", "KIND": "mountains", "HM": "64", "LEN": "1500"}, "touched", None)]
J += [("pat" + n, "scen_pat", dict({"MEMFS": "1"}, **e), "PASS PAT", "FAIL PAT") for n, e in (("orb", {"KIND": "orb", "GOAL": "500", "DUR": "2500"}), ("orbl", {"KIND": "orb", "RAD": "1000", "TURN": "L", "GOAL": "400", "DUR": "2500", "GUST": "3"}),
      ("orbd", {"KIND": "orb", "DEST": "1", "RAD": "6000", "GOAL": "400", "DUR": "2500"}), ("plain", {"KIND": "plain", "GOAL": "400", "DUR": "2500"}), ("area", {"KIND": "area", "AW": "3000", "DUR": "4500"}), ("aread", {"KIND": "area", "DEST": "1", "AW": "5000", "AS": "500", "CRS": "40", "GUST": "4"}),
      ("fuel", {"KIND": "orb", "FUEL0": "9000", "DUR": "3000"}), ("fuela", {"KIND": "area", "FUEL0": "9000", "AW": "12000", "DUR": "3000"}), ("zone", {"KIND": "orb", "ZONE": "GUN 4000 -8000 900", "GOAL": "300", "DUR": "2000"}), ("zonep", {"KIND": "plain", "ZONE": "GUN 6000 -14000 2000", "GOAL": "400", "DUR": "2000"}),
      ("zonea", {"KIND": "area", "ZONE": "GUN 6000 -14000 700", "DUR": "3800"}), ("light", {"KIND": "orb", "SETUP": "src/setup.lua", "RUDON": "1", "PLANE": "tools/sim/planesprop/light2.lua", "RAD": "800", "WX": "1500", "WZ": "-4000", "DUR": "2500", "GOAL": "500"}))]
J += [("patrv" + k, "scen_patrv", {"MEMFS": "1", "RV": k}, "PASS PATRV", "FAIL PATRV") for k in ("two", "leg", "clear", "grow", "edge", "zone", "gone", "laps", "stop", "else", "beside", "up", "upturn", "down", "downturn", "again", "low")]
J += [("prest" + k, "scen_patrest", {"MEMFS": "1", "KIND": k}, "PASS PATREST", "FAIL PATREST") for k in ("orb", "area", "plain")] + [("free", "scen_free", {"MEMFS": "1"}, "ALL PASS", "SOME FAIL")]
# default thrusters (x1.1): the nose has to come up early, or it never leaves its wheels (real flights 2026-12-25); weaker than remembered on a short runway: it stops at once
J += [("attack" + r, "scen_link_attack", {"MEMFS": "1", "HOOK": "1", "PP": "link,radio", "REM": r}, "ALL PASS", "FAIL") for r in "10"]      # a stranger with a modem tries to take the plane over
# TAXI on the landing page: off the runway without stopping first (typewriter: by hand; without: by taps), after a rejected takeoff, on a route, by the typed command
_F = {"SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/14.lua"}
J += [("learn_" + n, "scen_learn", dict({"MEMFS": "1", "MODE": m}, **e), "ALL PASS", " FAIL ") for n, m, e in (("off", "off", {}), ("on", "on", {}), ("long", "long", {}), ("forget", "forget", {}), ("forget14", "forget", _F), ("first", "first", _F),
      ("second", "second", _F), ("lift130", "lift", {}), ("lift75", "lift", {"OFF": "0.75"}), ("lift108", "lift", {"OFF": "1.08"}), ("lift112", "lift", {"OFF": "1.12"}), ("lift90", "lift", {"OFF": "0.9"}), ("lift130on", "lift", {"ON": "1"}))]
_W = {"SYNC": "1", "NO_THRFILE": "1", "ROUTER": "0", "RUD": "5", "PLANE": "tools/sim/plane_weakjet.lua", "SETUP": "importer/ppimport/lua/pp_setup.lua"}
J += [("dense_" + n, "scen_dense", dict({"MEMFS": "1"}, **e), "DENSE OK", "DENSE FAIL") for n, e in (("own", {}), ("own2", {"CURVE2": "1"}), ("wj", _W), ("wj2", dict(_W, CURVE2="1", RLEN="2000"))) + tuple((n, {"SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/%s.lua" % n, "RLEN": l}) for n, l in (("14", "1200"), ("31", "3000"), ("40", "2500")))]      # (a runway at Y -60)
_Q = lambda n, l, **e: dict({"SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/%s.lua" % n, "RLEN": l, "LEGS": "2", "DUR": "6000"}, **e)
J += [("fresh_" + n, "scen_fresh", dict({"MEMFS": "1"}, **e), "FRESH OK", "FRESH FAIL") for n, e in (("wj", dict(_W, TH="48000", CURVE2="1", RA="0.317", RP="2.39")), ("wjbad", dict(_W, TH="48000", CURVE2="1", BAD="0.36", LEGS="2")),
      ("14", _Q("14", "1200", CURVE2="1")), ("14bad", _Q("14", "2000", BAD="0.36")), ("31", _Q("31", "3000")), ("31bad", _Q("31", "3000", CURVE2="1", BAD="0.36")), ("40", _Q("40", "2500")), ("22", _Q("22", "2500", EL="63")))]      # (brand-new, circuits without any help; bad = it has learned a wrong roll damping)
J += [("pickrw", "scen_pickrw", {"MEMFS": "1"}, "ALL PASS", "FAIL")]      # DIVERT > RWY
J += [("faq", "scen_faq", {"MEMFS": "1"}, "ALL PASS", "FAIL")]
J += [("vsover" + n, "scen_vsover", dict({"MEMFS": "1", "CURVE": R + "/curves/high_air.json"}, **e), "ALL PASS", "FAIL") for n, e in (("", {}), *(("_" + n, {"SETUP": "src/setup.lua", "PLANE": "tools/sim/" + p}) for n, p in (("22", "planes60/22.lua"), ("32", "planes60/32.lua"), ("light", "planesprop/light1.lua"))))]
J += [("override2" + n, "scen_override2", dict(e, MEMFS="1"), "ALL PASS", "FAIL") for n, e in (("", {}), ("_6km", {"SIDE": "1", "LEG": "6000"}), ("_side", {"SIDE": "1"}),
      ("_14", {"SIDE": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/14.lua"}), ("_40", {"SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/40.lua"}))]
J += [("shortleg" + n, "scen_shortleg", dict(e, MEMFS="1"), "ALL PASS", "FAIL") for n, e in (("", {}), ("_side", {"SIDE": "1"}), ("_back", {"SIDE": "2"}), ("_3km", {"SIDE": "1", "LEG": "3000"}), ("_srv", {"SIDE": "1", "CURVE": R + "/curves/high_air.json"}),
      ("_srvback", {"SIDE": "2", "LEG": "2000", "GUST": "2", "CURVE": R + "/curves/high_air.json"}), *[("_" + str(i), dict({"SIDE": str(k), "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/%d.lua" % i}, **x)) for i, k, x in ((14, 1, {}), (18, 2, {}), (32, 1, {"MIN": "1100"}))],
      ("_light", {"SIDE": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planesprop/light1.lua"}),
      *[("_terr" + n, dict({"TERR": "350", "AGL": "80", "CURVE": R + "/curves/high_air.json", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/%d.lua" % i, "SIDE": str(k)}, **x)) for n, i, k, x in
        (("", 22, 0, {}), ("_side", 22, 1, {}), ("_back", 1, 2, {}), ("_5", 5, 1, {}), ("_risk", 22, 0, {"RISK": "1"}), ("_riskside", 1, 1, {"RISK": "1", "LEG": "2000"}))])]      # finals shorter than the usual way down, without OVERRIDE
J += [("ovmenu", "scen_ovmenu", {"MEMFS": "1"}, "ALL PASS", "FAIL")]      # the page OVERRIDE: every topic alone
J += [("override", "scen_override", {"MEMFS": "1"}, "ALL PASS", "FAIL")]      # MORE > EXTRAS > OVERRIDE
J += [("slow0", "scen_slow", {"MEMFS": "1"}, "ALL PASS", "FAIL"), ("slow_g", "scen_slow", {"MEMFS": "1", "GUST": "3"}, "ALL PASS", "FAIL")] + [("slow_" + n, "scen_slow", {"MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/%s.lua" % n}, "ALL PASS", "FAIL") for n in ("7", "14", "22")]
# an elevator that answers the wrong way round from the liftoff on: swapped in the air, then a normal landing (the flare was minutes long after it)
J += [("flip_wj", "scen_flip", dict(_W, MEMFS="1", TH="36000", CURVE2="1", RA="0.317", RP="2.39"), "FLIP PASS", "FLIP FAIL")] + [("flip_" + n, "scen_flip", {"MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/%s.lua" % n}, "FLIP PASS", "FLIP FAIL") for n in ("14", "22", "40")]
# the takeoff on a short runway: one that is just coming up goes on (600 m), one too weak to fly is stopped before the end
J += [("rto_40", "scen_rto", dict(_Q("40", "600"), DUR="150", MEMFS="1"), "flew at", "OFF THE END"), ("rto_22", "scen_rto", dict(_Q("22", "600"), DUR="150", MEMFS="1"), "RTO: RUNWAY END", "OFF THE END"),
      ("rto_14", "scen_rto", dict(_Q("14", "700"), DUR="150", MEMFS="1"), "RTO: NOSE STAYS", "OFF THE END")]
J += [("rotaxi" + n, "scen_rotaxi", dict({"MEMFS": "1"}, **e), "ALL PASS", " FAIL ") for n, e in (("", {}), ("rto", {"RTO": "1"}), ("leg", {"LEGS": "1"}), ("pro", {"PRO": "1"}), ("tap", {"SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/14.lua"}))]
# an aircraft from the desktop program, 1.4 x its weight in thrust: flies off only with the nose up early (the same airliner did so for real, 2026-12-25). It was called too weak
J += [("weakjet", "../../importer/ppimport/lua/pp_flight", {"MEMFS": "1", "SYNC": "1", "NO_THRFILE": "1", "ROUTER": "0", "RUD": "5", "PLANE": "tools/sim/plane_weakjet.lua", "SETUP": "importer/ppimport/lua/pp_setup.lua"}, ("ARRIVED", "run=1"), "NOSE STAYS DOWN")]      # (run: 1150 blocks, 2700 without the early nose)
J += [("nose_" + m, "scen_noseback", dict(_W, MEMFS="1", EL="63", HH="0", MODE=m, FIX=x), "PASS nose", "FAIL") for m, x in (("push", "on"), ("slope", "on"), ("wrong", "on"), ("quarter", "on"))] + [("noseoff_" + m, "scen_noseback", dict(_W, MEMFS="1", EL="63", HH="0", MODE=m, FIX="off"), "PASS nose", "FAIL") for m in ("push", "wrong", "quarter")]      # rolling backwards is no wrong nose direction
W = {"MEMFS": "1", "THRX": "1.1", "PP": "noseW=0.9", "GNDMU": "4", "Q": "0"}
J += [("weakto", "scen_shortto", dict(W, LEN="1600"), "SHORTTO 1600: PASS", "lift at -"), ("weakto3", "scen_shortto", dict(W, LEN="1600", THRFILE="3"), "SHORTTO 1600: PASS", "lift at -"),
      ("weakrwy", "scen_shortto", dict(W, LEN="600", THRFILE="3"), ("SHORTTO 600: PASS", "ENGINES WEAKER, RUNWAY"), "SHORTTO 600: FAIL"), ("weakno", "scen_shortto", dict(W, LEN="600"), "T/O RWY SHORT", "FAIL")]
# another fuel in the tanks during the flight, nobody tells the program
J += [(n, "scen_fuelkind", dict({"MEMFS": "1"}, **e), ("FUELKIND", "PASS", "crashed=false"), "noticed after never") for n, e in (("fuel04", {"K": "0.4"}), ("fuel16", {"K": "1.6"}), ("fuel3", {"K": "3", "THRX": "1.1", "GNDDRAG": "0.05"}), ("fuel25", {"K": "2.5", "THRX": "1.1", "GNDDRAG": "0.05", "AT": "250"}), ("fuel06", {"K": "0.6", "AT": "200"}), ("fuel2", {"K": "2", "THRX": "1.1", "GNDDRAG": "0.05", "AT": "300"}))]
# flying by hand: landings, going round and handing back, protections alone and with random keys, takeoffs, the pages, the joystick
_P = lambda f: dict({"MEMFS": "1"}, **({"SETUP": "src/setup.lua", "PLANE": "tools/sim/%s.lua" % f} if f else {}))
J += [("hand_" + n, "scen_byhand", dict(_P(f), **e), "PASS BYHAND", "FAIL BYHAND") for n, f, e in (("a", "", {}), ("a_gust", "", {"GUST": "2"}), ("a_off", "", {"OFFS": "40"}), ("a_thr", "", {"THR": "1"}), ("14", "planes60/14", {"GUST": "2"}), ("39_late", "planes60/39", {"LAG": "0.6"}),
      ("2_stick", "planes60/2", {"STICK": "1", "GUST": "2"}), ("light", "planesprop/light1", {"GUST": "2"}), ("a_tg", "", {"TG": "1"}), ("light_tg", "planesprop/light1", {"TG": "1"}), ("a_ga", "", {"GA": "1"}), ("14_ga", "planes60/14", {"GA": "1"}),
      ("a_ap15", "", {"HO": "15"}), ("31_ap30", "planes60/31", {"HO": "30"}), ("light_ap15", "planesprop/light1", {"HO": "15"}), ("a_10", "", {"TPS": "10"}), ("14_wild", "planes60/14", {"TPS": "8-20", "GUST": "2"}))]
J += [("handto_" + n, "scen_tohand", dict(_P(f), **e), "PASS TOHAND", "FAIL TOHAND") for n, f, e in (("a", "", {}), ("a_crook", "", {"CROOK": "3"}), ("14_crook", "planes60/14", {"CROOK": "5"}), ("a_early", "", {"EARLY": "1"}), ("a_stop", "", {"STOP": "30"}), ("24", "planes60/24", {"LAG": "0.6"}), ("light_stick", "planesprop/light1", {"STICK": "1"}), ("a_10", "", {"TPS": "10"}))]
J += [("protect_" + k, "scen_protect", dict(_P(""), OFF=k), "PASS PROTECT", "FAIL PROTECT") for k in ("bank", "nose", "slow", "fast", "g", "gnd")] + [("protect_r" + n, "scen_protect", dict(_P(f), SEED=n, MIN="6"), "PASS PROTECT", "FAIL PROTECT") for n, f in (("1", ""), ("2", "planes60/2"), ("3", "planesprop/light1"), ("4", "planes60/24"))]
J += [("apbank", "scen_apbank", _P(""), "PASS APBANK", "FAIL APBANK"), ("apbank2", "scen_apbank", dict(_P("planes60/2"), BANK="80"), "PASS APBANK", "FAIL APBANK"), ("handui", "scen_handui", _P(""), "ALL PASS", "FAIL"), ("stick", "scen_stick", _P(""), "ALL PASS", "FAIL"),
      ("hudhand", "scen_hud", dict(_P(""), PP="voice,hud", BASE="tools/sim/scen_byhand.lua", HOUT="/tmp", GUST="2"), ("PASS BYHAND", "HUD errs=0"), "wrong calls 1")]
# by hand away from any runway: takeoff on open ground and LAND HERE, close to hills (only words, no steering), random keys with PULL UP on, the nose at rest
J += [("wild_" + n, "scen_wildland", dict(_P(f), **e), "PASS WILDLAND", "FAIL WILDLAND") for n, f, e in (("a", "", {"STEEP": "5"}), ("a_steep", "", {"STEEP": "12"}), ("a_wrong", "", {"STEEP": "8", "GH": "20", "ERR": "15"}), ("a_radar", "", {"STEEP": "8", "GH": "20", "RADAR": "down"}), ("14_under", "planes60/14", {"STEEP": "8", "GH": "20", "ERR": "-4"}),
      ("31", "planes60/31", {"STEEP": "8", "GH": "20", "ERR": "4"}), ("light", "planesprop/light1", {"STEEP": "5"}), ("med_wrong", "planesprop/med1", {"STEEP": "8", "GH": "20", "ERR": "10"}), ("a_10", "", {"STEEP": "5", "TPS": "10"}))]
J += [("hills_" + n, "scen_hills", dict(_P(f), **e), "PASS HILLS", "FAIL HILLS") for n, f, e in (("dive", "", {"WHAT": "dive"}), ("dive_up", "", {"WHAT": "dive", "UP": "1"}), ("slope", "", {"WHAT": "hill", "RADAR": "down,fwd"}), ("slope_up", "", {"WHAT": "hill", "RADAR": "down,fwd", "UP": "1"}), ("valley", "", {"WHAT": "valley"}), ("low", "", {"WHAT": "low", "RADAR": "down,fwd"}),
      ("valley14", "planes60/14", {"WHAT": "valley"}), ("light", "planesprop/light1", {"WHAT": "dive"}))]
J += [("keys_" + n, "scen_wild", dict(_P(f), SEED=n), "PASS WILD", "FAIL WILD") for n, f in (("1", ""), ("2", "planes60/14"), ("3", "planesprop/med1"), ("4", "planes60/31"))]
J += [("calm_" + n, "scen_calm", _P(f), "PASS CALM", "FAIL CALM") for n, f in (("a", ""), ("14", "planes60/14"), ("light", "planesprop/light1"), ("24", "planes60/24"))] + [("landhere", "scen_landhere", _P(""), "ALL PASS", "FAIL")]
def run(j):
    n, sc, env, must, mustnot = j
    box = tempfile.mkdtemp(prefix="pp_%s_" % n)
    e = dict(os.environ, SIMDIR=D, MCDU=os.path.abspath(os.path.join(R, ui)), **env)
    e["SCENNAME"] = n      # (for a look at one case from inside the program)
    try: o = subprocess.run(["lua5.4", D + "/harness.lua", os.path.join(R, fms), "%s/%s.lua" % (D, sc), box], capture_output=True, text=True, encoding="latin-1", timeout=560, env=e, cwd=R)
    except subprocess.TimeoutExpired: return n, False, "TIMEOUT", ""
    t = o.stdout + o.stderr + "\nexit %d" % o.returncode
    open(os.path.join(box, "out.txt"), "w").write(t)
    t = t.replace("IT CAN CRASH", "IT CAN GO WRONG")      # (the warning of OVERRIDE, not an accident)
    if sc == "scen_hills" and "UP" not in env and env["WHAT"] in ("dive", "hill"): t = re.sub(r"CRASH( INTO TERRAIN)?", "HIT IT", t)      # (he flies into the hill: it has to let him)
    bad = [w for w in ("CRASH", "CTRL RESTART", "UI RESTART", "SEQ RESTART") + (() if sc == "scen_fault" else ("CTRL ERR",)) if w in t] + ([mustnot] if mustnot and mustnot in t else [])
    ok = all(w in t for w in ([must] if isinstance(must, str) else must)) and not bad      # (several texts: all of them)
    L = [l for l in t.splitlines() if re.search(r"END|AIRBOOT|TWICE|askew|lowest|leg 1:|ground at|CRUISE|CONTROLS|CRASH|RESTART|RTO|GO AROUND|HILL|FAIL", l)]
    if ok and "-v" not in sys.argv: shutil.rmtree(box, ignore_errors=True)
    return n, ok, (" !" + ",".join(bad) if bad else "") + " | ".join(x[:230] for x in L[-3:]), box
# reversed controls: setup check forgets old corrections, the page CONTROLS, and auto-fix off (the default) and on
_C = {"MEMFS": "1", "SETUP": "src/setup.lua", "PRE": D + "/ctl14.txt", "SETUPARG": "check", "PLANE": "tools/sim/planes60/14.lua"}
J += [("ctlset", "scen_ctlset", _C, "CTLSET PASS", "CTLSET FAIL"), ("ctlset_sign", "scen_ctlset", dict(_C, STALE="fms_cfg={sign={pitch=-1,roll=1,yaw=1}}"), "CTLSET PASS", "CTLSET FAIL"),
      ("ctlset_inv", "scen_ctlset", dict(_C, STALE="frame={k=0,inv={roll=true,yaw=true}}"), "CTLSET PASS", "CTLSET FAIL"), ("ctlpage", "scen_ctlpage", _C, "ALL PASS", "SOME FAIL"),
      ("ctlchk_off", "scen_ctlchk", {"SURFINV": "roll", "GNDSOFT": "1", "FIX": "off"}, "ROLL IS REVERSED", "CORRECTED"),
      ("flip_off", "scen_flip", {"MEMFS": "1", "SETUP": "src/setup.lua", "PLANE": "tools/sim/planes60/14.lua", "FIX": "off"}, "NOFIX PASS", "NOFIX FAIL")]
# the times on the screens are real time: compared with the landing as it really came
J += [("times" + n, "scen_times", dict(e, MEMFS="1"), "ALL PASS", "FAIL") for n, e in (("", {"WANT": "1"}), ("_10", {"TPS": "10", "WANT": "2"}), ("_5", {"TPS": "5", "WANT": "4"}), ("_wild", {"TPS": "8-20"}))]
# a slow server: 10 ticks a second, 5, and one that changes all the time (all of J at 10: TPS=10 python3 tools/sim/regress.py ...)
J += [(n + "_tps" + t.replace("-", "to"), sc, dict(e, TPS=t), a, b) for n, sc, e, a, b in J for t in ("10", "5", "8-20") if n in ("mission", "aptslow", "apt6", "askew", "terr1", "mtnbelly", "ga5", "rwy900", "flip_14")]
PUBLIC = not os.path.isdir(os.path.join(D, "proofs"))      # the copy on GitHub: without the real landscapes and the data of other people's aircraft
def gone(box):      # -> the file a test needs and that is not in this copy
    m = PUBLIC and box and re.search(r"cannot open (?:file )?'?([^\s'()]+)|([^\s:'()]+): No such file", open(os.path.join(box, "out.txt"), encoding="utf8", errors="replace").read())
    return os.path.basename(m[1] or m[2]).strip(":") if m else None
J += [("switch_" + n, "scen_switch", dict(_P(f), **e), "PASS SWITCH", "FAIL SWITCH") for n, f, e in (("a", "", {"KNOWN": "1"}), ("a_lever", "", {"KNOWN": "1", "LEVER": "1"}), ("a_field", "", {"FIELD": "1"}), ("a_10tps", "", {"KNOWN": "1", "TPS": "10"}), ("14", "planes60/14", {"KNOWN": "1"}), ("14_new", "planes60/14", {}), ("24", "planes60/24", {"KNOWN": "1"}),
  ("31", "planes60/31", {"KNOWN": "1"}), ("light", "planesprop/light1", {"KNOWN": "1"}), ("light_lever", "planesprop/light1", {"KNOWN": "1", "LEVER": "1"}), ("med", "planesprop/med1", {"KNOWN": "1"}))]
J += [("takesnd", "scen_takesnd", {}, "TAKESND short ap=true tones=0 | held ap=false tones=3 | given back ap=true tones=0 | switch ap=false tones=3", None),
  ("takesndv", "scen_voice", {"PP": "voice", "MEMFS": "1", "BASE": "tools/sim/scen_takesnd.lua"}, ("said: v1 rotate positive apoff apoff", "held ap=false tones=0"), "rror:")]
# a Harrier-like VTOL: the plane program with the hover core in it (whole trips, an order on the way, the computer off, an engine dead, wind; the same by taps; several landings in a row)
_V = {"MEMFS": "1", "PLANE": D + "/planes_vtol/harrier.lua"}
J += [("vtol_" + n, "scen_vtol", dict(_V, DUR="700", **e), "PASS VTOL", "FAIL VTOL") for n, e in (("base", {}), ("gust", {"GUST": "3"}), ("side", {"WX": "8"}), ("rwy", {"RWY": "1"}), ("ga", {"AT": "ga:215"}),
      ("hover", {"AT": "hover:80,auto:130", "OFF": "100", "ANY": "1"}), ("land", {"AT": "hover:80,land:110", "ANY": "1"}), ("off_up", {"OFF": "8", "ANY": "1"}), ("off_down", {"OFF": "212", "ANY": "1"}),
      ("dead10", {"DEAD": "fl:10", "ANY": "1"}), ("dead20", {"DEAD": "br:20", "ANY": "1"}), ("dead33", {"DEAD": "fl:33", "ANY": "1"}), ("dead212", {"DEAD": "fl:212", "ANY": "1"}), ("high", {"PADAT": "0 -9000 103"}))]
J += [("here" + k, "scen_here", dict(_V if k == "pad" else {"MEMFS": "1"}, KIND=k), "ALL PASS", "FAIL") for k in ("along", "across", "pad")]
J += [("vtolui", "scen_vtolui", _V, "ALL PASS", "FAIL"), ("vtollegs", "scen_vtollegs", _V, "PASS VTOLLEGS", "FAIL VTOLLEGS"), ("vtollegsmix", "scen_vtollegs", dict(_V, KIND="mix"), "PASS VTOLLEGS", "FAIL VTOLLEGS")]
js = [j for j in J if not only or j[0] in only]
with ThreadPoolExecutor(int(os.environ.get("J") or max(4, (os.cpu_count() or 8) // 2))) as ex: res = list(ex.map(run, js))
V = "-v" in sys.argv
skip = {r[0]: gone(r[3]) for r in res if not r[1] and r[3]}; skip = {n: f for n, f in skip.items() if f}
for r in res:
    if r[0] in skip: shutil.rmtree(r[3], ignore_errors=True)
res = [r for r in res if r[0] not in skip]
if skip: print("skipped, they need files that are not in this copy (%s): %s" % (", ".join(sorted(set(skip.values()))), " ".join(skip)))
print("ok: " + " ".join(r[0] for r in res if r[1]))
for n, ok, info, box in res:
    if not ok or V: print("%-5s %-10s %s%s" % ("ok" if ok else "FAIL", n, info[:430], "  [" + box + "/out.txt]"))
print("%d of %d passed" % (sum(r[1] for r in res), len(res)))
sys.exit(not all(r[1] for r in res))
