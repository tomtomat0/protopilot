-- One of several aircraft in the same world, each in its own simulator process; tools/sim/link_multi.py runs them in lock step and carries the radio packets.
-- LID = computer number, LDIR = folder with the pipes, RWYS = "HOME 0 0 0 -2000 63;..." (both ends), AIR = "x z y heading speed" or GND = "x z heading", DEST, CRZ,
-- CMDS = "t:command;..." , DUR, RADIOOFF = second at which its radio stops, MOVEAT = second at which it is driven off the runway, VACATE = seconds after the landing at which it is driven off the runway (put 300 m aside), LINK=0: no add-on
local L = dofile((os.getenv("SIMDIR") or "tools/sim") .. "/link_stubs.lua")
local E, N = os.getenv, function(k, d) return tonumber(os.getenv(k) or "") or d end
local S = { t0 = 1000, duration = 1e9, events = {} }
local function split(s) local o = {}; for w in (s or ""):gmatch("%S+") do o[#o + 1] = tonumber(w) or w end return o end
local id, dir = E("LID") or "1", E("LDIR")
function S.init(SIM)
  fs.open("/link.txt", "w").close(); local f = fs.open("/link.txt", "w"); f.write(textutils.serialize({ on = true, code = "TESTGROUP", name = E("LNAME") or ("AC" .. id), rem = E("REM") == "1", rules = E("RULES") ~= "0" })); f.close()
  if E("AIR") then local a = split(E("AIR")); SIM.x, SIM.z, SIM.y, SIM.psi, SIM.th, SIM.onGround = a[1], a[2], a[3], a[4], 3, false; local c = math.rad(a[4]); SIM.vx, SIM.vz, SIM.vy = math.sin(c) * (a[5] or 90), -math.cos(c) * (a[5] or 90), 0
  else local a = split(E("GND")); SIM.x, SIM.z, SIM.psi, SIM.y, SIM.th, SIM.onGround = a[1], a[2], a[3], 68.86, 0.5, true end
end
S.events[1] = { t = 0.15, fn = function(F)
  F.FUEL.hydOk = true; F.cmd(E("LAND") or "land flat")
  for r in (E("RWYS") or ""):gmatch("[^;]+") do F.cmd("rwy ends " .. r) end
  F.cmd("wp clr"); for w in (E("WPS") or ""):gmatch("[^;]+") do F.cmd("wp add " .. w) end
  if E("DEST") then F.cmd("dest " .. E("DEST")) end
  F.cmd("crz " .. N("CRZ", 150))
  if E("AIR") then if E("HDGM") then F.cmd("ap hdg " .. split(E("AIR"))[4]); F.cmd("ap alt " .. N("CRZ", 150)) else F.cmd("reroute 1"); F.cmd("auto"); F.cmd("vnav") end end
end }
for c in (E("CMDS") or ""):gmatch("[^;]+") do local t, l = c:match("^([%d%.]+):(.*)$"); S.events[#S.events + 1] = { t = tonumber(t), fn = function(F) F.cmd(l); print(("%s t=%s CMD %s -> %s"):format(id, t, l, tostring(F.M.msg))) end } end
local out, inp, nextT, last, park, landed
local log = {}
function S.every(F, SIM, P, el)
  F.FUEL.hydOk = true
  if tostring(F.M.msg) ~= last then last = tostring(F.M.msg); log[#log + 1] = ("%4.0f %s"):format(el, last) end
  if N("RADIOOFF") and el >= N("RADIOOFF") then L.dead = true end
  if N("MOVEAT") and el >= N("MOVEAT") and not S.moved and SIM.onGround then S.moved = true; SIM.x = SIM.x + 300; log[#log + 1] = ("%4.0f [driven off the runway]"):format(el) end
  if F.M.phase == "PARKED" and el > 20 and landed and SIM.V < 0.5 then park = park or el; if N("VACATE") and el > park + N("VACATE") and not S.moved then S.moved = true; local c = math.rad(SIM.psi); SIM.x, SIM.z = SIM.x + math.cos(c) * 300, SIM.z + math.sin(c) * 300; log[#log + 1] = ("%4.0f [driven off the runway]"):format(el) end end
  if F.M.phase == "ROLLOUT" or F.M.phase == "FLARE" then landed = true end
  if not out then out = assert(io.open(dir .. "/" .. id .. ".out", "w")); inp = assert(io.open(dir .. "/" .. id .. ".in", "r")); nextT = 0 end
  if el >= nextT then nextT = nextT + 0.25
    local Q = F.api.FR.ao and F.api.FR.ao.mods.link and F.api.FR.ao.mods.link.Q or {}
    out:write(("S %.2f %.1f %.2f %.1f %.2f %.2f %.2f %.1f %s %s %s %s %s\n"):format(el, SIM.x, SIM.y, SIM.z, SIM.vx, SIM.vy, SIM.vz, SIM.psi, SIM.onGround and 1 or 0, F.M.phase, F.M.lat .. "/" .. F.M.vert, F.M.hold and "H" or "-", Q.res and (Q.res.h and "TURN" or "ALT" .. Q.res.y) or Q.hs and "QUEUE" or Q.pend and "WAIT" or "-"))
    for _, p in ipairs(L.out) do out:write("P ", p.v, " ", p.g, " ", p.n, " ", p.m, " ", (p.b:gsub(".", function(c) return ("%02x"):format(c:byte()) end)), "\n") end; L.out = {}
    out:write(".\n"); out:flush()
    while true do local l = inp:read("l"); if not l or l == "Q" then S.duration = el; break elseif l == "." then break end
      local d, v, g, n, m, b = l:match("^P (%S+) (%S+) (%S+) (%S+) (%S+) (%S+)$")
      if d and SIM.event and not L.dead then SIM.event("modem_message", "top", 7447, 7447, { v = tonumber(v), g = g, n = n, m = m, b = (b:gsub("..", function(h) return string.char(tonumber(h, 16)) end)) }, tonumber(d)) end end
  end
end
function S.report(F, SIM) if out then out:write("E\n"); out:close() end
  return ("== %s phase=%s crashed=%s dest=%s\n"):format(id, F.M.phase, tostring(SIM.crashed), tostring(F.PLAN.dest)) .. table.concat(log, "\n") .. "\n" .. (F.api.FR.ao and F.api.FR.ao.err and ("ADD-ON ERROR " .. F.api.FR.ao.err) or "") end
return S
