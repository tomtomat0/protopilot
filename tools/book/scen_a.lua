-- pictures for the manual: a newcomer's first runway and a flight from HOME to LAKE. SHOTDIR=dir MEMFS=1
local T = dofile("tools/sim/lib_taps.lua"); local tap, shot, has = T.tap, T.shot, T.has
local S = { t0 = 1000, duration = 1500, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.x, SIM.z = 0, 0; SIM.onGround = true end
local st, nx, n, L = 0, 0, 0, nil
local function b() print("   [" .. table.concat(T.mc().easyButtons(), "|") .. "]") end
local function film(el, gap) if el >= nx then nx = el + gap; n = n + 1; T.mc().dump(); T.pix(("f%03d"):format(n)) end end
local function other(tabs) for _, q in ipairs(tabs) do tap(q); shot("air " .. q); b() end; tap("FLY") end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; F.FUEL.total = 96000 - el * 14; F.FUEL.burner = 4000; F.FUEL.e = { 16000, 16000 }; F.FUEL.tanks = { 1 }; F.FUEL.scanned = 1; local M, S1, FR = F.M, F.S, F.api.FR
  if M.phase ~= S.ph then S.ph = M.phase; print(("%.0f %s %s %s"):format(el, M.phase, tostring(M.msg), T.toast())) end
  if st == 0 and el > 40 then st = 1; T.mc().setEasy(true); shot("start new"); b(); tap("SAVE RUNWAY"); shot("form"); b(); for _ = 1, 4 do if T.has("+500") then tap("+500") end end; shot("form long"); b(); tap("SAVE"); shot("runway saved"); b()
    F.cmd("rwy ends LAKE 5000 -14000 5000 -16200 63"); F.cmd("rwy ends FAR 16000 -20000 18400 -20000 63"); F.cmd("rwy ends MILL -9000 -7000 -9000 -7600 63"); T.mc().ezReset(); shot("where to"); b(); L = el
  elseif st == 1 and el > L + 2 then st = 2; T.click(5, 8); shot("how high"); b(); tap("FLAT"); shot("ready"); b()
    for _, q in ipairs({ "MAP", "FPLN", "AIRPORTS", "PERF", "PLANE", "MORE" }) do tap(q); shot("ground " .. q); b() end; tap("FLY"); L = el
  elseif st == 2 and el > L + 3 then st = 3; tap("\16 TAKE OFF"); shot("ready again"); b(); tap("TAP AGAIN"); shot("roll"); b()
  elseif st == 3 then film(el, M.phase == "TAKEOFF" and 1 or 6)
    if M.phase == "TAKEOFF" and S1.V > 40 and not S.r then S.r = true; shot("rolling"); b() end
    if M.phase == "AIR" and S1.y > 150 and math.abs(S1.vs) < 1 and not S.c then S.c = true; shot("cruise"); b(); other({ "MAP", "FPLN", "AIRPORTS", "PERF" }); tap("ALT"); shot("alt page"); tap("BACK"); tap("HDG"); shot("hdg page"); tap("BACK"); tap("DIVERT"); shot("divert"); b(); tap("BACK"); tap("LAND NEAREST"); shot("nearest asks"); S.w = el end
    if S.w and el > S.w + 12 and not S.h then S.h = true; tap("MANUAL"); shot("ap off asks") end
    if M.phase == "APPROACH" and S1.ra < 200 and not S.a then S.a = true; shot("final"); b() end
    if M.phase == "FLARE" and not S.fl then S.fl = true; shot("flare") end
    if S.a and M.phase == "PARKED" then st = 4; L = el; print("landed " .. tostring(M.msg)) end
  elseif st == 4 and el > L + 2 then st = 5; shot("landed"); b(); tap("MORE"); tap("LOGBOOK"); shot("logbook"); S.duration = el + 1 end
end
function S.report(F, SIM) return T.report(F, SIM) end
return S
