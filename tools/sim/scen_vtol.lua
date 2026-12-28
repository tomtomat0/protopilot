-- A Harrier-like VTOL (PLANE=planes_vtol/harrier.lua, VT="mass=700 lift=0.7"): straight up, on the wings with the plane autopilot, straight down on a pad.
-- PADAT="x z y": where the pad lies. OFF="12,40": the computer stops there for 3 s. AT="hover:200,auto:230": orders at these times. DEAD="fl:9": that engine stops. RWY=1: runway to runway
local E = os.getenv; local S = { t0 = 1000, duration = tonumber(E("DUR") or 700), events = {} }
local px, pz, py = (E("PADAT") or "0 -9000 63"):match("(%S+) (%S+) (%S+)"); px, pz, py = tonumber(px), tonumber(pz), tonumber(py)
function S.init(SIM) SIM.y = P.gearY; SIM.th = 0; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0; if py ~= 63 then SIM.groundH = function(x, z) return (x - px) ^ 2 + (z - pz) ^ 2 < 400 ^ 2 and py - 63 or 0 end end
  if E("WX") then P.windX = tonumber(E("WX")) end; if E("WZ") then P.windZ = tonumber(E("WZ")) end end
local GO = E("NODEST") and "takeoff" or "auto"
local function at(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
at(1, function(F) F.FUEL.hydOk = true; F.cmd("pad HOME"); if E("RWY") then F.cmd("rwy ends HOME 0 0 0 -1500 63"); F.cmd("rwy ends CITY 0 -9000 0 -10500 63"); F.cmd("dest CITY/36") else F.cmd(("pad CITY %d %d %d"):format(px, pz, py)); if not E("NODEST") then F.cmd("dest CITY/P1") end end end)
at(5, function(F) F.FUEL.hydOk = true; F.cmd(GO) end)
at(8, function(F) if F.S.onGround and F.M.phase == "PARKED" then F.cmd(GO) end end)
for c, t in (E("AT") or ""):gmatch("([^:,]+):([%d.]+)") do at(tonumber(t), function(F) F.cmd(c) end) end
for t in (E("OFF") or ""):gmatch("[%d.]+") do at(tonumber(t), function(F, SIM) SIM.offS = 3 end) end
for id, t in (E("DEAD") or ""):gmatch("(%w+):([%d.]+)") do at(tonumber(t), function(F, SIM) for _, e in ipairs(SIM.W.A) do if e.id == id then e.alive = false end end end) end
table.sort(S.events, function(a, b) return a.t < b.t end)
local n, still, lm, L = 0, 0, nil, {}
local maxR, maxP, tdx, tdz = 0, 0, nil, nil
function S.every(F, SIM, P, el) F.FUEL.hydOk = true; n = n + 1; still = el > 30 and SIM.V < 0.2 and F.M.phase == "PARKED" and still + 1 or 0; if still > 160 then S.duration = 0 end
  if SIM.maxVsTd > 0 and not tdx then tdx, tdz = SIM.x, SIM.z end
  if F.S.onGround ~= true and SIM.y > 70 then maxR = math.max(maxR, math.abs(SIM.ph)); maxP = math.max(maxP, math.abs(SIM.th)) end
  local v = F.api.FR.vt; if F.M.msg ~= lm then lm = F.M.msg; L[#L + 1] = ("%.0f %s"):format(el, tostring(lm)); if E("TR") then print("      " .. L[#L]) end end
  if E("TR") and n % math.floor(20 * tonumber(E("TR"))) == 0 then print(("%5.0f %-8s %-4s %-5s V%5.1f y%6.1f vs%+5.1f p%+5.1f r%+5.1f h%3.0f x%6.0f z%7.0f thr%.2f | %s own %s | %s"):format(el, F.M.phase, F.M.lat, F.M.vert, SIM.V, SIM.y, SIM.vy, SIM.th, SIM.ph, SIM.psi, SIM.x, SIM.z, F.thr(), tostring(v and v.on), v and v.own and ("%.1f vgo %.0f vmin %.0f"):format(v.own, v.vGo(), F.api.FR.vMin()) or "-", v and (v.H.M.phase .. " " .. v.H.M.mode .. " " .. tostring(v.H.M.leg) .. " " .. tostring(v.H.lastErr)) or tostring(F.api.FR.vtErr))) end end
function S.report(F, SIM)
  local d = math.sqrt(((tdx or SIM.x) - px) ^ 2 + ((tdz or SIM.z) - pz) ^ 2); local v = F.api.FR.vt; local err = v and v.H.lastErr; local bad = {}
  if SIM.crashed then bad[#bad + 1] = "CRASHED" end; if F.M.phase ~= "PARKED" then bad[#bad + 1] = "NOT DOWN: " .. F.M.phase end; if SIM.maxVsTd > ((E("RWY") or E("DEAD")) and 3 or 2) then bad[#bad + 1] = "HARD" end; if not (E("RWY") or E("NODEST") or E("ANY")) and d > 4 then bad[#bad + 1] = "NOT ON THE PAD" end; if err then bad[#bad + 1] = tostring(err) end
  return ("%s VTOL t=%.0f %.1f m from the pad, touchdown %.2f, bank %.0f nose %.0f %s | %s"):format(#bad == 0 and "PASS" or "FAIL", SIM.t - S.t0, d, SIM.maxVsTd, maxR, maxP, table.concat(bad, ", "), table.concat(L, "; ", math.max(1, #L - (E("LAST") or 4)))) end
return S
