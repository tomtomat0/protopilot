-- the computer goes off (OFF seconds; LONG=1: the server stood still for 40 minutes) at the moment WHEN, on the line HOME > TEST > FAR > HOME. The rotation has to go on
-- by itself: the next airports in the right order. STAY=1: in this case it may stop, with a reason
local L = dofile("tools/sim/scen_airline_lib.lua"); local E = os.getenv
local W = { stop = "M.phase=='PARKED' and n==1 and now>ld+20", signal = "M.phase=='PARKED' and n==2 and now>ld+30", count = "M.phase=='PARKED' and n==1 and r.st=='stop' and tostring(M.msg):find('TAKES OFF')", roll20 = "M.phase=='TAKEOFF' and n==1 and S.V>20*sv",
  roll60 = "M.phase=='TAKEOFF' and n==1 and S.V>60*sv", climb = "M.phase=='AIR' and n==1 and S.ra>40", cruise = "M.phase=='AIR' and n==1 and now>to+80", app = "M.phase=='APPROACH' and n==1 and S.ra<60", flare = "M.phase=='FLARE' and n==1 and S.ra<5",
  ro = "M.phase=='ROLLOUT' and n==1 and S.V<40*sv and S.V>12*sv", ro5 = "M.phase=='ROLLOUT' and n==1 and S.V<5", parked = "M.phase=='PARKED' and n==2 and now<ld+1", paused = "r.st=='wait'", turning = "M.phase=='TAXI' and n==1" }
local w = E("WHEN") or "stop"; local cond = assert(load("local F,M,S,sv,n,now,ld,to,r=... return " .. (W[w] or w)))
local S = { t0 = 1000, duration = tonumber(E("DUR") or 3600), events = {} }; local at, on, n0, up
function S.init(SIM, P) L.init(SIM, P) end
S.events[1] = { t = 1, fn = function(F) L.world(F); L.setup(F, 30, 60, w == "signal" and "left" or 30, 0); F.cmd("airline out right"); if w == "turning" or E("TURNS") then for i = 1, 3 do F.cmd("airline turn " .. i .. " 150") end end; F.cmd("airline start"); L.chk("started", L.run()) end }
function S.every(F, SIM, P, el)
  if not F then return end; L.tick(F, SIM, el); local r = L.run() or {}; local last = L.ld[#L.ld]
  if w == "paused" and #L.ld == 1 and not S.pz then S.pz = true; F.cmd("airline pause") end
  if not at and el > 5 and cond(F, F.M, F.S, F.api.FR.sv or 1, #L.ld, el, last and last.t or 1e9, L.to[#L.to] and L.to[#L.to].t or 1e9, r) then at = el; n0 = #L.ld; up = not SIM.onGround
    SIM.offS = tonumber(E("OFF") or 3); if E("LONG") then SIM.torn = function() SIM.t = SIM.t + 2400 end; S.duration = S.duration + 2400 end; if w == "signal" then L.rs.on.left = false end; L.rs.out = {}; L.add(("### OFF at %s V%.0f ra%.1f, %s"):format(F.M.phase, F.S.V, F.S.ra, tostring(r.st))) end
  if at and SIM.boots and not on then on = el; S.nt = #L.to; S.mv = SIM.V > 5; L.chk("state kept", (L.run() or {}).st == r.st, r.st) end
  if on and not S.first and #L.to > S.nt then S.first = L.to[#L.to].t - on; L.chk("next takeoff not at once", up or S.first > 25 or S.mv and S.first < 5, ("%.0f s after the restart, from %s"):format(S.first, tostring(L.to[#L.to].at))) end
  if on and w == "signal" and el > on + 200 and not S.sig then S.sig = true; L.chk("still waits for the signal", #L.to == 2 and r.st == "stop"); L.rs.on.left = true end
  if on and w == "paused" and el > on + 300 and not S.pz2 then S.pz2 = true; L.chk("still paused", r.st == "wait" and #L.to == 1, r.why); F.cmd("airline resume") end
  if on and r.st == "stop" and F.M.phase == "PARKED" and L.rs.out.right then S.door = true end
  if on and #L.ld >= (w == "paused" and 3 or 4) and not S.fin then S.fin = el; S.duration = math.min(S.duration, el + 5) end
end
function S.report(F, SIM)
  L.chk("door signal on again at a stop", S.door)
  local W2, s, ok = { "TEST", "FAR", "HOME" }, "", true; for i, l in ipairs(L.ld) do s = s .. tostring(l.at) .. " "; if l.at ~= W2[(i - 1) % 3 + 1] then ok = false end end
  local r = L.run() or {}; if E("STAY") and not S.fin then L.chk("stopped with a reason", r.st == "wait" or r.st == "stop", tostring(F.api.FR.ao.mods.airline.held()) .. " / " .. F.api.FR.ao.mods.airline.status()) else L.chk("rotation went on, right order", ok and S.fin, s .. tostring(r.st) .. " " .. tostring(F.api.FR.ao.mods.airline.held())) end
  return L.report(F, SIM)
end
return S
