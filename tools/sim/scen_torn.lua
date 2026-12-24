-- FILE= is damaged while the computer is off (HOW=half | empty | gone (power cut between delete and move) ), parked. What does it start with?
local E = os.getenv
local T = dofile("tools/sim/lib_reboot.lua")
local S = { t0 = 1000, duration = 30, events = {} }
function S.init(SIM) if not SPEC then SIM.y = 68.86 end; SIM.psi = 36; SIM.x, SIM.z = 0, 0; SIM.onGround = true end
local FILE, HOW = E("FILE"), E("HOW") or "half"
local function rd(p) local f = io.open(p, "r"); if not f then return end; local s = f:read("a"); f:close(); return s end
local function wr(p, s) local f = assert(io.open(p, "w")); f:write(s); f:close() end
S.events[1] = { t = 1, fn = function(F)
  F.cmd("rwy ends A 0 0 1763 -2427 63"); F.cmd("rwy ends B 9000 -9000 9000 -12000 63"); F.cmd("wp clr"); F.cmd("dest B/36"); F.cmd("land hills")
end }
S.events[2] = { t = 5, fn = function(F, SIM)
  F.api.saveApts(); F.api.savePlan(); if F.api.FR.saveCfg then F.api.FR.saveCfg() end
  SIM.torn = function(box) local p = box .. FILE; local s = rd(p) or "";
    if HOW == "half" then wr(p, s:sub(1, #s // 2)) elseif HOW == "empty" then wr(p, "") else os.remove(p); wr(p .. ".tmp", s) end
    print(("cut %s (%s), it had %d bytes"):format(FILE, HOW, #s)) end
  SIM.offS = 2 end }
local say
function S.every(F, SIM, P, el) if SIM.boots and F then local ok, s = pcall(F.api.FR.say); if ok and s and s ~= say then say = s; print(("%.1f SCREEN: %s"):format(el, s)) end end end
function S.stopped(SIM, e) return "TORN " .. FILE .. " " .. HOW .. " -> STOPPED WITH: " .. tostring(e) end
function S.report(F, SIM) local n = 0; for _ in pairs(F.AIRPORTS) do n = n + 1 end; local l = 0; for _ in pairs(F.api.LEARN or {}) do l = l + 1 end
  if E("SHOT") then T.shot("parked") end
  return ("TORN %s %s -> profile=%s runways=%d dest=%s land=%s frameK=%s learned=%d"):format(FILE, HOW, tostring(F.CFG.profile ~= nil), n, tostring(F.PLAN.dest), tostring(F.api.FR.terr.kind), tostring(F.CFG.frameK), l) end
return S
