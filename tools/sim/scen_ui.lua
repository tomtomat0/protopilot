-- new main screen, taps only: save a runway from two ends, add/remove a stop, fly there, autopilot panel, circle, land
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local MC
local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local log, shots = {}, {}
local function shot(tag) local d = mc().dump(); shots[#shots + 1] = "---- " .. tag .. "\n" .. table.concat(d, "\n") end
local function tap(l) mc().dump(); local ok = mc().easyTap(l); if not ok then log[#log + 1] = "tap MISSING: " .. l .. " [" .. table.concat(mc().easyButtons(), "|") .. "]" end end
local function click(x, y) mc().dump(); mc().easyClick(x, y) end
local function setf(x, y, v) click(x, y); for _ = 1, 8 do mc().key("CLR") end; mc().type(v) end
local function chk(name, ok, extra) log[#log + 1] = string.format("%-34s %s %s", name, ok and "PASS" or "FAIL", extra or "") end
table.remove(S.events, 2)
S.events[#S.events + 1] = { t = 0.5, fn = function(F)
  F.cmd("rwy add FAR/22 8817 -12135 216 63"); F.cmd("wp clr"); F.PLAN.dest = nil
  F.WPDB.LAKE = { x = 2500, z = -3000 }
  mc().setEasy(true)
  tap("AIRPORTS"); tap("+ NEW RUNWAY")
  mc().type("NEW")
  setf(4, 7, "5000"); setf(16, 7, "-5000"); setf(4, 10, "5400"); setf(16, 10, "-5600"); setf(16, 11, "63")
  
  tap("SAVE")
  local r = F.AIRPORTS["NEW/03"]
  chk("runway saved with both ends", r and r.len == 721 and F.AIRPORTS["NEW/21"] ~= nil, r and ("len=" .. tostring(r.len) .. " crs=" .. r.crs) or "missing; toast=" .. tostring(mc().easyState().toast))
  tap("FPLN"); tap("+ WAYPOINT"); click(3, 5)
  chk("stop added from saved spots", #F.PLAN.wps == 1 and F.PLAN.wps[1].name == "LAKE")
  
  click(24, 4)
  chk("stop removed with X", #F.PLAN.wps == 0, mc().easyState().toast)
  -- the small map opens the big one; a tap there and ADD STOP HERE: a stop at that place
  tap("FPLN"); click(43, 5); mc().dump(); local v = mc().mapView(); click(20, 6); tap("ADD WPT HERE")
  local w = F.PLAN.wps[1]
  local ex, ez = v.cx + (20 * 2 - 0.5 - 51) * v.mp, v.cz + ((6 - 3) * 3 + 2 - 19.5 - 0.5) * v.mp
  chk("map tap adds a stop at that place", w and math.abs(w.x - ex) < 3 and math.abs(w.z - ez) < 3, w and (w.name .. " " .. w.x .. "," .. w.z) or mc().easyState().toast)
  click(24, 4)
  -- delete an airport from its runway form (two taps)
  F.cmd("rwy ends OLD 9000 9000 9000 8000 63")
  tap("AIRPORTS"); mc().dump()
  local found
  for pg = 1, 3 do
    for _, y in ipairs({ 5, 8, 11, 14 }) do
      click(22, y); if mc().easyState().scr == "apt" then click(22, 5) end; local f = mc().easyForm()      -- OPEN the airport, EDIT its first runway
      if mc().easyState().scr == "rwy" and f and f.apt == "OLD" then found = true; break end
      if mc().easyState().scr == "rwy" then tap("BACK"); tap("BACK") end
    end
    if found then break end
    mc().key("DOWN")
  end
  if found then tap("DELETE"); tap("TAP AGAIN") end
  chk("airport deleted from its form", found and F.AIRPORTS["OLD/36"] == nil and F.AIRPORTS["OLD/18"] == nil, tostring(mc().easyState().toast))
  tap("AIRPORTS"); click(3, 8)
  chk("destination picked in PLACES", F.PLAN.dest ~= nil, tostring(F.PLAN.dest))
  tap("FLAT"); tap("\16 TAKE OFF"); tap("TAP AGAIN")
end }
local did = {}
local ev0 = S.every
function S.every(F, SIM, P, el)
  ev0(F, SIM, P, el)
  local M = F.M
  if M.phase == "PARKED" and did.c and not did.p then did.p = el end
  if not did.c then S.parkedT = nil; S.duration = tonumber(os.getenv("DUR") or 1500) end
  if M.phase == "AIR" and SIM.y > 105 and not did.a and el > 60 then
    did.a = el
    tap("\16"); chk("heading > sets a heading", M.lat == "HDG", "hdgSel=" .. tostring(M.hdgSel))
    click(20, 12); chk("heading AUTO follows the route", M.lat == "LNAV")
    tap("\30"); chk("height up sets a height", M.vert == "ALT", "altSel=" .. tostring(M.altSel))
    click(20, 15); chk("height AUTO", M.vert == "VNAV" and M.lat == "LNAV")
    tap("-"); chk("speed - sets a speed, or says it is the slowest", M.spdSelMode == true or tostring(mc().easyState().toast):find("IS THE SLOWEST") ~= nil, "spdSel=" .. tostring(M.spdSel) .. " " .. tostring(mc().easyState().toast))
    click(20, 9); chk("speed AUTO", not M.spdSelMode)
  end
  if did.a and not did.b and el > did.a + 15 and M.phase == "AIR" then did.b = el; tap("HOLD HERE") end
  if did.b and not did.c and M.hold and M.hold.st == "OUT" then did.c = el; tap("EXIT HOLD") end
end
local rep0 = S.report
function S.report(F, SIM)
  local rw = F.AIRPORTS[F.PLAN.dest or ""]
  local d = rw and math.sqrt((SIM.x - rw.x) ^ 2 + (SIM.z - rw.z) ^ 2) or -1
  return table.concat(shots, "\n") .. "\n" .. table.concat(log, "\n") .. ("\nEND phase=%s dest=%s distFromThreshold=%.0f maxTdSink=%.2f"):format(F.M.phase, tostring(F.PLAN.dest), d, SIM.maxVsTd)
end
return S
