-- shared by scen_airline_*: three airports HOME, TEST, FAR (runways in different directions), the redstone sides of the computer, and a log that does not
-- ask the add-on: takeoffs, landings, orders given ("auto"), hands on the controls, the door signal. Run with PP=airline
local T = dofile("tools/sim/lib_reboot.lua")
local E = os.getenv
local L = { T = T, rs = { on = {}, out = {} }, to = {}, ld = {}, log = {}, autos = {}, bad = 0, res = {}, saves = 0, outs = {}, viol = {} }
redstone = { getInput = function(s) return L.rs.on[s] or false end, getSides = function() return { "left" } end,
  setOutput = function(s, v) L.rs.out[s] = v; L.outs[#L.outs + 1] = { L.el or 0, s, v } end, getOutput = function(s) return L.rs.out[s] or false end }
rs = redstone
local fo = fs.open; fs.open = function(p, mo) if tostring(p):find("^/airline.txt") and mo == "w" then L.saves = L.saves + 1 end; return fo(p, mo) end
function L.chk(n, ok, x) if not ok then L.bad = L.bad + 1 end; L.res[#L.res + 1] = ("%-46s %s %s"):format(n, ok and "PASS" or "FAIL", tostring(x == nil and "" or x)) end
function L.add(s) L.log[#L.log + 1] = ("%6.0f %s"):format(L.el or 0, s) end
function L.run() return L.file().run end
function L.file() local t = SIM.disk["/airline.txt"] or SIM.disk["airline.txt"]; return t and textutils.unserialize(t) or { stops = {} } end
-- LEN of each runway: LEN, or LENT / LENF for TEST and FAR. The aircraft stands at the start of HOME, heading north
function L.init(SIM, P, along) if not SPEC then SIM.y = 68.86; SIM.th = 0.5 end; SIM.psi, SIM.x, SIM.z, SIM.onGround = 0, 0, -(along or 0), true end
function L.world(F)
  local len = tonumber(E("LEN") or (SPEC and 2500 or 1600)); local D = 12000 + (SPEC and 260 * (P.mass * 11 / (0.97 * 0.592 * P.K0)) or 6000); L.D = D
  F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd(("rwy ends HOME 0 0 0 %d 63"):format(-len))
  local function put(n, x, z, c, l) local a = math.rad(c); x, z = math.floor(x), math.floor(z); F.cmd(("rwy ends %s %d %d %d %d 63"):format(n, x, z, math.floor(x + math.sin(a) * l), math.floor(z - math.cos(a) * l))) end
  put("TEST", D * 0.3, -D, 60, tonumber(E("LENT") or len)); put("FAR", D, -D * 0.2, 140, tonumber(E("LENF") or len))
end
function L.setup(F, w1, w2, w3, rounds) F.cmd("airline clr"); for i, q in ipairs({ { "HOME", w1 or 30 }, { "TEST", w2 or 30 }, { "FAR", w3 or 30 } }) do F.cmd("airline add " .. q[1]); F.cmd("airline wait " .. i .. " " .. q[2]) end; F.cmd("airline rounds " .. (rounds or 0)) end
local seen = {}
function L.at(F, x, z) for id, r in pairs(F.AIRPORTS) do if r.len and not r.tmp then local c = math.rad(r.crs); local al, lt = (x - r.x) * math.sin(c) - (z - r.z) * math.cos(c), (x - r.x) * math.cos(c) + (z - r.z) * math.sin(c)
  if al > -10 and al < r.len + 10 and math.abs(lt) < 60 and math.abs((SIM.psi - r.crs + 180) % 360 - 180) <= 90 then return id:match("^[^/]+"), al, r.len, lt end end end end
function L.tick(F, SIM, el)
  if L.F ~= F then L.F = F; local c = F.cmd; F.cmd = function(l) if l == "auto" or l:find("force") then L.autos[#L.autos + 1] = { L.el, l, F.M.phase, next(SIM.keys) }; if l:find("force") then L.viol[#L.viol + 1] = "force" end end; return c(l) end; seen = {}; if (SIM.boots or 0) > 0 then L.add("### ON AGAIN") end end
  L.el = el; if not L.noHyd then F.FUEL.hydOk = true end; F.FUEL.probed = true; L.T.mc()
  local M = F.M
  if M.msg ~= seen.msg then seen.msg = M.msg; if not tostring(M.msg):find("^SEQ") then L.add("[" .. tostring(M.msg) .. "]") end end
  if M.phase ~= seen.ph and not (M.phase == "PARKED" and SIM.V > 1) then
    if M.phase == "TAKEOFF" then local a, al, len, lt = L.at(F, SIM.x, SIM.z); L.to[#L.to + 1] = { t = el, at = a, to = tostring(F.PLAN.dest):match("^[^/]+"), hdg = SIM.psi, left = nil }; L.add(("TAKEOFF at %s, %.0f m along of %s, %.1f beside, to %s"):format(tostring(a), al or -1, tostring(len), lt or 0, tostring(F.PLAN.dest)))
      if next(SIM.keys) then L.viol[#L.viol + 1] = "takeoff with a key pressed" end end
    if M.phase == "PARKED" and SIM.wasUp and SIM.onGround and SIM.V < 1 then SIM.wasUp = nil; local a, al, len, lt = L.at(F, SIM.x, SIM.z); L.ld[#L.ld + 1] = { t = el, at = a }; L.add(("LANDED at %s, stands %.0f m along of %s, %.1f beside"):format(tostring(a), al or -1, tostring(len), lt or 0)) end
    seen.ph = M.phase
  end
  if not SIM.onGround and SIM.y > P.gearY + 15 then SIM.wasUp = true end
  local tk = L.to[#L.to]; if tk and not tk.up and not SIM.onGround and M.phase ~= "PARKED" then local a, al, len = L.at(F, SIM.x, SIM.z); tk.up = true; if a then tk.left = len - al else tk.left = -1 end; L.add(("  in the air, %.0f m of runway left"):format(tk.left)); if tk.left < 0 then L.viol[#L.viol + 1] = "lifted off behind the runway" end end
  if not L.dT or el >= L.dT + 1 then L.dT = el; local ok, e = pcall(function() T.mc().dump() end); if not ok then L.viol[#L.viol + 1] = "screen " .. tostring(e) end end
end
function L.page() local e = T.mc(); T.tap("MORE"); T.tap("ADD-ONS"); T.tap("AIRLINE") end
function L.report(F, SIM)
  if E("LOG") or L.bad > 0 and not E("QUIET") then print(table.concat(L.log, "\n")) end
  local X = F.api.FR.ao; L.chk("not crashed", not SIM.crashed); L.chk("add-on without an error", not X.err and (X.bad.airline or 0) == 0, X.err); L.chk("never forced, no hand", #L.viol == 0, table.concat(L.viol, "; "))
  return table.concat(L.res, "\n") .. ("\nAIRLINE %s %s: %d takeoffs, %d landings, %d writes, hardest %.2f, %s %d failed"):format(E("PLANE") and E("PLANE"):match("[^/]+/[^/]+$") or "own", E("WHAT") or "", #L.to, #L.ld, L.saves, SIM.maxVsTd, L.bad == 0 and "ALL PASS" or "SOME FAIL", L.bad)
end
return L
