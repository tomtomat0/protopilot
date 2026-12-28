-- THE MANUAL SWITCH, from parked to parked: on, roll, stop, it parks itself, roll again, SPACE, take off, down again by hand on the same runway line, thrust up while it brakes = taxi on, stand,
-- switch off, and then the autopilot takes off as ever. LEVER=1: thrust with the lever. KNOWN=1: the autopilot flew it to CITY first. FIELD=1: no runway saved at all (then no autopilot flight at the end)
local E = os.getenv; local S = { t0 = 1000, duration = 2400, events = {} }; local keys, bad, log, last, st, t1, v1 = {}, {}, {}, nil, 0, 0, 0; local LV = E("LEVER"); local U
local function chk(n, ok, v) log[#log + 1] = (ok and "" or "!") .. n; if not ok then bad[#bad + 1] = n .. "=" .. tostring(v) end end
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); if not E("FIELD") then F.cmd("rwy ends HOME 0 600 0 -14000 63"); F.cmd("rwy ends CITY 0 -40000 0 -54000 63") end; F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
function S.every(F, SIM, P, el)
  if not F or el < 4 then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR; if SIM.crashed then S.duration = math.min(S.duration, el + 1); return end
  local function thr(v) if LV then if U ~= v then U = v; FR.leverInput(math.floor(v * 15 + 0.5)) end else keys[82] = (M.thrMan or 0) < v - 0.02 and v > 0 or nil; keys[70] = (M.thrMan or 0) > v + 0.02 or nil end end
  local function go(n) st = n; t1 = el; keys = {} end; local dt = el - t1; if E("TR") and el % 1 < 0.05 then io.stderr:write(("%.0f st%d %s V%.1f ra%.1f thr%.2f/%.2f z%.0f x%.0f th%.1f mn%s %s\n"):format(el, st, M.phase, s.V, s.ra, M.thrMan or -1, FR.thrNow(), SIM.z, SIM.x, SIM.th, tostring(FR.mn), tostring(M.msg))) end
  if E("KNOWN") and not S.kn then if not S.k0 then S.k0 = true; for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 150"); F.cmd("auto force"); F.cmd("auto force") end
    if M.phase == "PARKED" and el > 60 and s.V < 0.1 then S.kn = true; S.z0 = -SIM.z; t1 = el end; return end
  if st == 0 then F.cmd("man on"); F.cmd("man on"); chk("on", FR.mn, M.msg); chk("still parked", M.phase == "PARKED"); go(1)
  elseif st == 1 then thr(0.2); if s.V > 6 or dt > 30 then chk("rolls", s.V > 5 and M.phase == "MANUAL", s.V); go(2) end
  elseif st == 2 then thr(0); keys[32] = true; if s.V < 0.2 or dt > 40 then chk("SPACE stops it", s.V < 0.3, s.V); go(3) end
  elseif st == 3 then thr(0); if dt > 6 then chk("parks itself", M.phase == "PARKED" and FR.mn, M.phase); go(4) end
  elseif st == 4 then thr(1); keys[83] = s.V > F.CFG.Vr * FR.vk() * (FR.first and 0.5 or 1) and s.pitch < 6 or nil; if s.ra > 25 then chk("takes off", M.phase == "AIR" and FR.mn, M.phase); v1 = -SIM.z - (S.z0 or 0); go(5) elseif dt > 70 then chk("takes off", false, s.V); S.duration = el end
  elseif st == 5 then keys = {}; if dt < 0.1 then F.cmd("athr spd"); if E("FIELD") then F.cmd("landhere"); F.cmd("landhere y 63") end end; if LV then U = nil end      -- (thrust to the computer, down again straight ahead)
    if s.onGround and s.ra < 1 then go(6) else local want = s.ra > 12 and (dt < 25 and ((60 - s.ra) * 0.08) or -3) or -0.9; local f = M.fpaT or 0; keys[83] = f < want - 0.3 or nil; keys[87] = f > want + 0.3 or nil end
  elseif st == 6 then if M.phase == "ROLLOUT" and not S.r then S.r = true; chk("switch stays on after landing", FR.mn) end; if s.V < 12 then go(7) elseif dt > 60 then chk("brakes", false, s.V); go(7) end
  elseif st == 7 then thr(0.25); if dt > 3 then chk("goes on taxiing", M.phase == "MANUAL" and FR.mn, M.phase); go(8) end
  elseif st == 8 then thr(0); keys[32] = true; if dt > 25 then chk("parked again", M.phase == "PARKED" and s.V < 0.3 and FR.mn, M.phase); F.cmd("man off"); chk("off", not FR.mn and M.phase == "PARKED", M.msg); go(9) end
  elseif st == 9 then keys[82], keys[83] = true, true; if dt > 6 then chk("off: keys do nothing", s.V < 0.3 and M.phase == "PARKED", s.V); go(10); if E("FIELD") then S.duration = el end end
  elseif st == 10 then if not S.d then S.d = true; for id in pairs(F.AIRPORTS) do if id:find(S.kn and "^HOME/36" or "^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 150"); F.cmd("auto force"); F.cmd("auto force") end
    if s.ra > 60 then chk("autopilot takes off", M.ap and M.auto and not FR.mn, M.msg); S.duration = el elseif dt > 90 then chk("autopilot takes off", false, M.msg); S.duration = el end end
end
function S.report(F, SIM) if st < (E("FIELD") and 9 or 10) then bad[#bad + 1] = "stuck at " .. st end; if SIM.crashed then bad[#bad + 1] = "crashed" end
  return ("%s SWITCH %s off the ground after %.0f m | %s | %s"):format(#bad == 0 and "PASS" or "FAIL", E("PLANE") or "airliner", v1, #bad == 0 and "all good" or table.concat(bad, "; "), table.concat(log, ", ")) end
return S
