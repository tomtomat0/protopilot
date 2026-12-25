-- pictures for the manual: any place, circle, area, trips, an engine that stops. SHOTDIR=dir MEMFS=1
local T = dofile("tools/sim/lib_taps.lua"); local tap, shot, click = T.tap, T.shot, T.click
local S = { t0 = 1000, duration = 700, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.x, SIM.z = 0, 0; SIM.onGround = true end
local st, L = 0, 0
local function b() print("   [" .. table.concat(T.mc().easyButtons(), "|") .. "]") end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("land flat"); F.cmd("rwy ends HOME 0 0 0 -2100 63"); F.cmd("rwy ends LAKE 5000 -14000 5000 -16200 63"); F.cmd("rwy ends FAR 16000 -20000 18400 -20000 63"); T.mc().setEasy(true) end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; F.FUEL.total = 96000 - el * 14; F.FUEL.burner = 4000; F.FUEL.e = { 16000, 16000 }; F.FUEL.tanks = { 1 }; F.FUEL.scanned = 1; local M, S1, FR = F.M, F.S, F.api.FR
  if M.phase ~= S.ph then S.ph = M.phase; print(("%.0f %s %s %s"):format(el, M.phase, tostring(M.msg), T.toast())) end
  if st == 0 and el > 40 then st = 1; click(5, 5); tap("FPLN"); shot("plan"); b(); tap("+ THEN FLY ON TO"); shot("then"); b(); tap("+ ADD LANDING"); shot("then pick"); b(); click(5, 5); shot("then list"); T.mc().ezReset(); tap("FPLN"); shot("plan then"); T.mc().ezReset(); F.cmd("dest none")
    T.mc().ezReset(); tap("FLY"); shot("fly1"); b(); if T.has("CHANGE") then tap("CHANGE") end; shot("fly2"); b(); tap("ANY PLACE"); shot("any place"); b(); tap("RIGHT HERE"); shot("do what"); b(); tap("AREA"); shot("area"); b(); tap("ROUND IT"); shot("round"); b(); tap("AREA")
    for _, q in ipairs({ "OK, NEXT: TAKE OFF" }) do tap(q) end; shot("area ready"); b(); tap("MAP"); shot("area map"); T.mc().ezReset(); tap("\16 TAKE OFF"); tap("TAP AGAIN")
  elseif st == 1 and M.phase == "AIR" and S1.y > 104 and el > 75 then st = 2; L = el; T.mc().ezReset(); shot("area air"); tap("MORE"); shot("more air"); b(); tap("SYSTEMS"); shot("systems air"); T.mc().ezReset()
  elseif st == 2 and el > L + 60 then st = 3; L = el; tap("MAP"); shot("area flown"); T.mc().ezReset(); tap("DIVERT"); click(5, 5); shot("divert"); SIM.engFail = 1
  elseif st == 3 and el > L + 2 then st = 4; L = el; F.cmd("dest FAR/09"); F.cmd("wp add PEAK 9000 -9000"); tap("FPLN"); shot("plan wp"); b(); click(5, 5); shot("wp"); b(); tap("HOLD PATTERN"); shot("hold"); T.mc().ezReset(); F.cmd("hold"); L = el
  elseif st == 4 and el > L + 90 then st = 5; T.mc().ezReset(); shot("holding"); S.duration = el + 1 end
end
function S.report(F, SIM) return T.report(F, SIM) end
return S
