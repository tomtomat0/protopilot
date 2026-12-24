-- review2: thrust lever races. MODE = flare | stuck0 | jam | boot6 | climb
--   flare  : pilot pushes the lever to 15 in the flare at RA metres (go-around); how long until the computer notices?
--   stuck0 : the lever accepts setSignal but does not move (stays at 0); then "auto"
--   jam    : the lever jams in cruise (stops following writes)
--   boot6  : the lever stands at 6 when the computer starts, parked
--   climb  : pilot pulls the lever to 3 while autothrust is still changing the thrust after VNAV engages
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local MODE = os.getenv("MODE") or "flare"
local RA = tonumber(os.getenv("RA") or 12)
if MODE == "stuck0" or MODE == "boot6" then S.duration = 40 end
if MODE == "jam" then S.duration = tonumber(os.getenv("JDUR") or 400) end
if MODE == "stuck6" then S.duration = 40 end
if MODE == "climb" then S.duration = 120 end
local log, did, last, lastState = {}, {}, nil, nil
local function L(el, s) log[#log + 1] = ("t=%.2f %s"):format(el, s) end
local ev0 = S.every
local init0 = S.init
function S.init(SIM, P) init0(SIM, P); if MODE == "boot6" then SIM.lever = { state = 6, writes = 0 } end
  if MODE == "stuck0" then SIM.lever = { state = 0, writes = 0, stuck = true } end
  if MODE == "stuck6" then SIM.lever = { state = 6, writes = 0, stuck = true }; table.remove(S.events, 2) end end
function S.every(F, SIM, P, el)
  local M, lv = F.M, SIM.lever
  if M.msg ~= last then last = M.msg; L(el, "MSG " .. last) end
  if MODE == "flare" then
    if M.phase == "FLARE" and F.S.ra < RA and not did.a then did.a = el; lv.state = 15; did.w0 = lv.writes
      L(el, ("pilot pushes lever to 15 at ra=%.1f (computer had it at %s)"):format(F.S.ra, tostring(F.api.LV.set))) end
    if did.a and not did.done then
      if lv.state ~= 15 and not did.over then did.over = true; L(el, ("computer wrote the lever back to %d without noticing the pilot (ra=%.1f)"):format(lv.state, F.S.ra)) end
      if did.over and lv.state ~= 15 and not os.getenv("ONCE") then lv.state = 15 end        -- the pilot keeps pushing it forward (ONCE=1: pushes once only)
      if M.msg:find("GO AROUND") then did.done = true; L(el, ("go-around %.2f s after the push, ra=%.1f"):format(el - did.a, F.S.ra)) end
      if M.phase == "ROLLOUT" then did.done = true; L(el, ("LANDED %.2f s after the push: lever go-around never came (lever writes since push: %d)"):format(el - did.a, lv.writes - did.w0)) end
    end
  elseif MODE == "stuck0" then
    if el > 30 and not did.a then did.a = true; L(el, ("phase=%s V=%.1f lever=%d writes=%d LV.ok=%s LV.ro=%s"):format(M.phase, F.S.V, lv.state, lv.writes, tostring(F.api.LV.ok), tostring(F.api.LV.ro))) end
  elseif MODE == "stuck6" then
    if el > 30 and not did.a then did.a = true; L(el, ("lever stuck at 6 since start, no takeoff asked: phase=%s V=%.1f thrMan=%.2f writes=%d LV.ok=%s LV.ro=%s"):format(M.phase, F.S.V, M.thrMan, lv.writes, tostring(F.api.LV.ok), tostring(F.api.LV.ro))) end
  elseif MODE == "boot6" then
    if el > 30 and not did.a then did.a = true; L(el, ("phase=%s V=%.1f lever=%d thrMan=%.2f"):format(M.phase, F.S.V, lv.state, M.thrMan)) end
  elseif MODE == "jam" then
    if M.phase == "AIR" and SIM.y > 120 and el > 150 and not did.a then did.a = el; lv.stuck = true; L(el, ("lever jams at %d: athr=%s V=%.0f y=%.0f"):format(lv.state, M.athr, F.S.V, SIM.y)) end
    if did.a then
      did.minV = math.min(did.minV or 999, F.S.V); did.minY = math.min(did.minY or 999, SIM.y)
      if M.athr ~= did.athr then did.athr = M.athr; did.flips = (did.flips or 0) + 1 end
      if el > did.a + 200 and not did.b then did.b = true; L(el, ("200 s later: athr=%s thrMan=%.2f V=%.0f (min %.0f) y=%.0f (min %.0f) autothrust on/off switches=%d phase=%s"):format(M.athr, M.thrMan, F.S.V, did.minV, SIM.y, did.minY, did.flips, M.phase)) end
    end
  elseif MODE == "climb" then
    if M.vert == "VNAV" and not did.a then did.a = el; lv.state = 3; did.w0 = lv.writes; L(el, ("VNAV just engaged, pilot pulls lever to 3 (computer had %s)"):format(tostring(F.api.LV.set))) end
    if did.a and not did.done then
      if lv.state ~= 3 and not did.over then did.over = el; L(el, ("computer wrote the lever back to %d without noticing"):format(lv.state)) end
      if lv.state ~= 3 then lv.state = 3 end
      if M.athr == "OFF" then did.done = true; L(el, ("noticed %.2f s after the pull, lever writes meanwhile=%d"):format(el - did.a, lv.writes - did.w0)) end
      if el > did.a + 30 then did.done = true; L(el, ("NOT noticed within 30 s, lever writes meanwhile=%d"):format(lv.writes - did.w0)) end
    end
  end
  ev0(F, SIM, P, el)
  if MODE == "jam" and S.parkedT and not did.p then did.p = true; S.duration = S.parkedT + 40 end      -- watch 40 s more after parking
  if MODE == "jam" and did.p and el > S.duration - 0.2 and not did.q then did.q = true; L(el, ("40 s after ARRIVED: phase=%s V=%.1f thrMan=%.2f lever=%d y=%.1f"):format(M.phase, F.S.V, M.thrMan, lv.state, SIM.y)) end
end
local rep0 = S.report
function S.report(F, SIM) SIM.events = {}; return "REVIEW2 lever " .. MODE .. "\n" .. table.concat(log, "\n") .. "\n" .. rep0(F, SIM) end
return S
