-- MONKEY: random taps on the Easy screen (and random PRO keys) for 500 s of a flight. No Lua error may happen, nothing may
-- fly the plane into the ground while the autopilot is on, and afterwards one tap-free "go there" must still land it. SEED=n PRO=1
local seed = tonumber(os.getenv("SEED") or 1); math.randomseed(seed); for _ = 1, 5 do math.random() end
local PRO = os.getenv("PRO")
local S = { t0 = 1000, duration = 2600, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local MC; local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local st = { taps = 0, log = {}, nextT = 6 }
local function try(what, f, ...) local ok, e = pcall(f, ...); if not ok and not st.err then st.err = what .. ": " .. tostring(e):sub(1, 160) end return ok end
S.events[1] = { t = 0.5, fn = function(F)
  F.FUEL.hydOk = true
  F.cmd("rwy ends HOME 0 600 0 -2000 63"); F.cmd("rwy ends FAR 9000 -9000 9000 -11000 63"); F.cmd("rwy ends SHRT -8000 -5000 -8600 -5000 63")
  F.cmd("wp add AA 4000 -9000"); F.cmd("dest FAR/36"); try("easy on", function() mc().setEasy(not PRO) end); F.cmd("auto"); F.cmd("auto") end }
local KEYS = { "FPLN", "RTE", "PERF", "PROG", "DIR", "HOLD", "FCU", "DATA", "MENU", "L1", "L2", "L3", "L4", "L5", "L6", "R1", "R2", "R3", "R4", "R5", "R6", "CLR", "UP", "DOWN", "NEXT", "PREV" }
function S.every(F, SIM, P, el)
  if el > st.nextT and el < 506 then
    st.nextT = el + 0.3 + math.random() * 3; st.taps = st.taps + 1
    try("draw", function() mc().dump() end)
    local w
    if PRO and math.random() < 0.7 then
      if math.random() < 0.25 then local q = tostring(math.random(-200, 300)); w = "type " .. q; try(w, function() mc().type(q) end)
      else local k = KEYS[math.random(#KEYS)]; w = "key " .. k; try(w, function() mc().key(k) end) end
    elseif not PRO and math.random() < 0.75 then
      local b = mc().easyButtons(); local l = b[math.random(math.max(#b, 1))]; if l then w = "tap " .. tostring(l); try(w, function() mc().easyTap(l) end) end
    else local x, y = math.random(1, 29), math.random(1, 19); w = ("click %d,%d"):format(x, y)
      if PRO then try(w, function() mc().click(x, y) end) else try(w, function() mc().easyClick(x, y) end) end end
    st.log[#st.log + 1] = ("%.0f %s [%s/%s/%s %s]"):format(el, tostring(w), F.M.phase, tostring(F.M.lat), tostring(F.M.vert), tostring(F.M.msg)); if #st.log > 14 and not st.crash then table.remove(st.log, 1) end
    try("draw after " .. tostring(w), function() mc().dump() end)
  end
  if not st.crash and SIM.crashed then st.crash = ("%.0f %s ap=%s"):format(el, F.M.phase, tostring(F.M.ap)); st.clog = table.concat(st.log, "\n   ", math.max(1, #st.log - 9)) end
  if el > 508 and not st.done then st.done = true
    if F.M.phase == "PARKED" or F.S.onGround then st.gnd = true else F.cmd("ap on"); F.cmd("hold exit"); F.cmd("wp clr"); F.cmd("crz 120"); F.cmd("dest FAR/36"); F.cmd("auto") end end
  if st.done and F.M.phase == "PARKED" then st.park = el; S.duration = math.min(S.duration, el + 3) end
end
function S.report(F, SIM)
  local ok = not st.err and not st.crash and (st.park or st.gnd)
  return ("%s MONKEY %d taps=%d %s end=%s %s dest=%s msg=%s%s%s"):format(ok and "PASS" or "FAIL", seed, st.taps, st.gnd and "(was on the ground)" or "", F.M.phase, st.park and "landed" or "", tostring(F.PLAN.dest), tostring(F.M.msg),
    st.err and ("\n   ERROR " .. st.err) or "", st.crash and ("\n   CRASH " .. st.crash .. "\n   " .. st.clog) or "")
end
return S
