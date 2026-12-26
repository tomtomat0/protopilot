-- The page CONTROLS by taps only: look at a group, turn it round, one flap, the nose, back to setup, a number, auto-fix. PRE=ctl14.txt SETUPARG=check
local T = dofile(os.getenv("SIMDIR") .. "/lib_taps.lua"); local tap, chk, shot, has = T.tap, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 60, events = {} }; local st, t0 = 0, 0
function S.init(SIM) SIM.psi = 180; SIM.x, SIM.z = 0, 40; SIM.onGround = true end
local function rd(p) local f = fs.open(p, "r"); if not f then return {} end; local t = textutils.unserialize(f.readAll()); f.close(); return t or {} end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local FR, d = F.api.FR, SPEC.deflect()
  if el < t0 then return end
  local function nx(s) st = st + 1; t0 = el + (s or 2) end
  if st == 0 then if el < 3 then return end; T.mc().setEasy(true); T.mc().dump(); tap("PERF"); tap("SYSTEMS"); shot("systems"); tap("CONTROLS"); shot("controls"); chk("as in setup", has(" as in setup")); tap("NOSE UP"); nx()
  elseif st == 1 then chk("nose up", d.pitch > 0.9, d.pitch); tap("ROLL RIGHT"); nx()
  elseif st == 2 then chk("roll right", d.roll > 0.9 and math.abs(d.pitch) < 0.1, d.roll); tap("NOSE RIGHT"); nx()
  elseif st == 3 then chk("nose right", d.yaw > 0.9 and math.abs(d.roll) < 0.1, d.yaw); nx(6)
  elseif st == 4 then chk("neutral again", math.abs(d.yaw) < 0.1, d.yaw); tap("TURN ROLL RIGHT"); chk("asks first", not FR.ctRev("roll")); tap("TURN ROLL RIGHT"); chk("turned", FR.ctRev("roll"), T.toast()); shot("roll turned"); nx()
  elseif st == 5 then chk("rolls the other way", d.roll < -0.9, d.roll); chk("saved", (rd("/frame.txt").inv or {}).roll); chk("says so", has("not as in setup"))
    tap("NEXT FLAP"); nx()
  elseif st == 6 then chk("only one flap moves", math.abs(d.roll) + math.abs(d.pitch) + math.abs(d.yaw) > 0.05 and math.abs(d.roll) < 0.9, d.pitch .. " " .. d.roll .. " " .. d.yaw); S.d = d
    tap("TURN FLAP"); tap("TURN FLAP"); nx()
  elseif st == 7 then local a, b = S.d.pitch + S.d.roll + S.d.yaw, d.pitch + d.roll + d.yaw; chk("that flap the other way", a * b < 0, a .. " " .. b); shot("one flap")
    tap("AS IN SETUP"); tap("TAP AGAIN"); chk("back", not FR.ctAny(), T.toast()); tap("NOSE UP"); nx()
  elseif st == 8 then chk("nose up right", d.pitch > 0.9, d.pitch); tap("ROLL RIGHT"); nx()
  elseif st == 9 then chk("roll right again", d.roll > 0.9, d.roll); local k = F.CFG.frameK; tap("TURN NOSE"); tap("TURN NOSE"); chk("nose turned", F.CFG.frameK == (k - 1) % 4, T.toast()); shot("nose"); tap("AS IN SETUP"); tap("TAP AGAIN"); chk("nose back", F.CFG.frameK == k)
    chk("auto-fix is off", not FR.set.fix); tap("AUTO-FIX"); chk("on", FR.set.fix and rd("/apset.txt").fix, T.toast()); tap("AUTO-FIX"); chk("off", not FR.set.fix, T.toast())
    tap("NUMBERS"); shot("numbers"); S.sp = rd("/aircraft.txt").halfSpan; S.sw = rd("/aircraft.txt").steerSign or 1; local L = T.mc().easyButtons(); print(table.concat(L, "|"))
    chk("no SAVE yet", not table.concat(L, "|"):find("SAVE")); tap("To wing tip +"); tap("TURN WHEEL"); shot("numbers changed"); tap("SAVE"); chk("asks", not FR.ctBoot); tap("TAP AGAIN"); chk("saved", FR.ctBoot, T.toast())
    local A = rd("/aircraft.txt"); chk("span", A.halfSpan == S.sp + 1, A.halfSpan); chk("wheel", A.steerSign == -S.sw, A.steerSign); chk("old one kept", rd("/aircraft.old").halfSpan == S.sp); chk("rest kept", #A.surfaces.pitch > 0 and A.checked); FR.ctBoot = nil
    F.cmd("controls"); chk("command", F.M.msg == "CONTROLS: AS IN SETUP", F.M.msg); F.cmd("controls turn roll"); F.cmd("controls"); chk("command says it", F.M.msg:find("ROLL RIGHT"), F.M.msg); F.cmd("controls setup"); S.done = true; nx(99); S.duration = el + 1 end
end
S.report = function(F, SIM) chk("all steps", S.done, st); return T.report(F, SIM) end
return S
