-- MCDU driven in flight (headless): insert before active, insert later, DIR TO, load route in flight,
-- raw command, approach-locked edits; must still land
local base = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local S = base
local MC
local checks = {}
local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local function rowOf(name)
  local d = mc().dump()
  for n = 1, 6 do local l = d[2 * n + 1]; if l:sub(2, 1 + #name) == name then return n end end
end
local function active(F) local R, li = F.ROUTE(); return R[li] and R[li].name end
local function chk(name, ok, extra) checks[#checks + 1] = string.format("%-34s %s %s", name, ok and "PASS" or "FAIL", extra or "") end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
local c = math.rad(36); local dx, dz, rx, rz = math.sin(c), -math.cos(c), math.cos(c), math.sin(c)
local function P(a, r) return math.floor(dx * a + rx * r), math.floor(dz * a + rz * r) end
ev(70, function(F)
  local before = active(F)
  local m = mc(); m.key("FPLN")
  local n = rowOf(before)
  local x, z = P(8000, 2000)
  m.type(("NEWA/%d/%d"):format(x, z)); m.lsk("L", n)
  local st = m.state()
  m.lsk("R", 6)
  chk("insert before active -> new TO", active(F) == "NEWA", "was " .. tostring(before) .. " now " .. tostring(active(F)) .. " tmpy=" .. tostring(st.tmpy))
end)
ev(100, function(F)
  local before = active(F)
  local m = mc(); m.key("FPLN")
  local n = rowOf("BSE") or (m.key("DN") or rowOf("BSE"))
  local x, z = P(-8000, 5200)
  m.type(("NEWB/%d/%d"):format(x, z)); m.lsk("L", n or 1); m.lsk("R", 6)
  local names = {}; for _, w in ipairs(F.PLAN.wps) do names[#names + 1] = w.name end
  chk("insert later keeps active", active(F) == before, before .. " -> " .. tostring(active(F)) .. " plan " .. table.concat(names, ","))
end)
ev(125, function(F)
  local m = mc(); m.key("DIR")
  local n = rowOf("<DWN")
  if n then m.lsk("L", n) end
  chk("DIR TO DWN", active(F) == "DWN", "row " .. tostring(n) .. " active " .. tostring(active(F)))
end)
ev(150, function(F)
  local m = mc()
  m.key("DATA"); m.lsk("L", 3); m.type("LOOPX"); m.lsk("L", 6)
  chk("route saved", F.ROUTES.LOOPX ~= nil and #F.ROUTES.LOOPX.wps == #F.PLAN.wps)
  m.key("INIT"); m.type("LOOPX"); m.lsk("L", 1)
  local st = m.state()
  m.lsk("R", 6)
  chk("load route in flight via TMPY", st.tmpy == true and (active(F) == "DWN" or active(F) == "NEWB"), "active " .. tostring(active(F)))
end)
ev(200, function(F)
  local m = mc(); m.type("/SPD 86"); m.key("ENTER")
  local ok1 = F.M.spdSelMode == true and F.M.spdSel == 86
  m.type("/SPD MANAGED"); m.key("ENTER")
  chk("raw command with args", ok1 and F.M.spdSelMode == false)
  F.cmd("park"); chk("PARK refused airborne", F.M.phase ~= "PARKED", F.M.msg)
  F.cmd("taxi"); chk("TAXI refused airborne", F.M.phase ~= "TAXI")
end)
local done = false
local every0 = S.every
function S.every(F, SIM, P2, el)
  every0(F, SIM, P2, el)
  if not done and F.M.phase == "APPROACH" and SIM.y < 120 then
    done = true
    local m = mc()
    m.key("PERF"); m.key("NEXT"); m.type("3.0"); m.lsk("L", 1)
    chk("PERF APPR locked in approach", m.state().msg == "APPR ACTIVE: LOCKED", tostring(m.state().msg))
    m.key("CLR"); for _ = 1, 10 do if m.state().sp ~= "" then m.key("CLR") end end
    F.cmd("rwy add ALT2 5000 5000 90 63")
    m.key("INIT"); m.type("/ALT2"); m.lsk("R", 1)
    local st1 = m.state()
    m.key("FPLN"); m.lsk("R", 6)
    chk("dest change locked in approach", st1.tmpy and F.PLAN.dest == "SIM", "after INIT tmpy=" .. tostring(st1.tmpy) .. " msg=" .. tostring(st1.msg) .. " / " .. tostring(m.state().msg))
    m.lsk("L", 6)  -- erase
  end
end
local rep0 = S.report
function S.report(F, SIM)
  if not done then chk("approach lock test ran", false) end
  return rep0(F, SIM) .. "\n" .. table.concat(checks, "\n")
end
return S
