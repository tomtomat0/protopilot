-- WRAP=scenario file: runs it, and switches the computer off for OFF seconds at the moment OFFWHEN (Lua condition over F,M,S,SIM,FR,el).
local E = os.getenv
local I = dofile(E("WRAP"))
local fn = assert(load("local F,M,S,SIM,FR,el=... return " .. E("OFFWHEN")))
local T = dofile("tools/sim/lib_reboot.lua")
local old, log, at, on, ph, msg, say = I.every, {}, nil, nil, nil, nil, nil
local function add(el, s) log[#log + 1] = ("%.1f %s"):format(el, s) end
local rep = I.report
function I.every(F, SIM, P, el)
  if F then
    local M, S, FR = F.M, F.S, F.api.FR
    if M.phase ~= ph then ph = M.phase; add(el, "phase " .. ph .. (" V%.0f ra%.1f"):format(SIM.V or 0, S.ra)) end
    if M.msg ~= msg then msg = M.msg; if not tostring(msg):match("^SEQ") then add(el, "[" .. tostring(msg) .. "]") end end
    local ok, s = pcall(FR.say); if ok and s ~= say then say = s; add(el, "SCREEN: " .. tostring(s)) end
    if not at then local ok2, r = pcall(fn, F, M, S, SIM, FR, el); if ok2 and r then at = el; SIM.offS = tonumber(E("OFF") or 2); msg = nil; F.api.saveApts(); F.api.savePlan()      -- (some scenarios put runways straight into the tables)
      add(el, ("### OFF %s %s/%s V%.0f ra%.1f"):format(M.phase, tostring(M.lat), tostring(M.vert), S.V, S.ra)); if E("SHOT") then T.shot("before") end end
    elseif SIM.boots and not on then on = el; add(el, "### ON") end
    if E("SHOT") and on then for _, d in ipairs({ 1, 6, 20 }) do if el > on + d and (T.sh or 0) < d then T.sh = d; T.shot("after " .. d .. " s") end end end
  end
  -- (the inner scenario knows nothing about a restart: what it trips over then is not a fault of the program)
  if old and not on then return old(F, SIM, P, el) elseif old then pcall(old, F, SIM, P, el) end
  if on then I.duration = math.max(I.duration, on + 30); if F and F.M.phase == "PARKED" and SIM.V < 0.3 and el > on + 25 then I.duration = el end end
end
function I.report(F, SIM, ...) for _, l in ipairs(log) do print(l) end
  print(("WRAP END crashed=%s phase=%s V=%.0f y=%.0f dest=%s boots=%s"):format(tostring(SIM.crashed), F.M.phase, SIM.V or 0, SIM.y, tostring(F.PLAN.dest), tostring(SIM.boots)))
  local ok, r = pcall(function(...) return rep and rep(F, SIM, ...) end, ...); return ok and r or "(report of the inner scenario: " .. tostring(r) .. ")" end
return I
