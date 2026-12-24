-- three airports, five rounds without a hand: HOME > TEST > FAR > HOME ... (ROUNDS=5, PLANE=). It must stop by itself at HOME after the last one
local L = dofile("tools/sim/scen_airline_lib.lua"); local E = os.getenv; local N = tonumber(E("ROUNDS") or 5)
local S = { t0 = 1000, duration = tonumber(E("DUR") or N * 3 * 1500), events = {} }
function S.init(SIM, P) L.init(SIM, P); L.P = P end
S.events[1] = { t = 1, fn = function(F) L.world(F); L.setup(F, 60, 30, 120, N); F.cmd("airline out right"); F.cmd("airline start"); L.chk("started", L.run(), F.M.msg) end }
local done
function S.every(F, SIM, P, el)
  if not F then return end; L.tick(F, SIM, el)
  if E("SHOT") and el > 20 and not S.sh then S.sh = true; L.page(); L.T.shot("at a stop") end
  if E("SHOT") and #L.to == 1 and el > L.to[1].t + 100 and not S.sh2 then S.sh2 = true; L.T.shot("flying") end
  local r = L.run(); if r and r.st == "end" and not done then done = el; if E("SHOT") then L.T.shot("done") end end
  if r and r.st == "wait" and not done then done = el; L.chk("never paused", false, r.why) end
  if done and el > done + 120 then S.duration = el end
end
function S.report(F, SIM)
  L.chk("all flights", #L.to == 3 * N and #L.ld == 3 * N, #L.to .. "/" .. #L.ld); local ok, s = true, ""
  local W = { "TEST", "FAR", "HOME" }; for i, l in ipairs(L.ld) do if l.at ~= W[(i - 1) % 3 + 1] then ok = false; s = s .. i .. "=" .. tostring(l.at) .. " " end end
  L.chk("each one at the right airport", ok, s); L.chk("ended by itself", done, done and ("%.0f min"):format(done / 60)); L.chk("nobody ordered but the add-on", #L.autos == 3 * N, #L.autos)
  local w, wa = { 60, 30, 120 }, {}; local bad = ""; for i = 2, #L.to do local gap = L.to[i].t - L.ld[i - 1].t; local want = w[(i - 1) % 3 + 1]; wa[#wa + 1] = ("%.0f"):format(gap); if gap < want - 1 or gap > want + 25 then bad = bad .. i .. ":" .. math.floor(gap) .. " " end end
  L.chk("waits as set (60/30/120 s)", bad == "", bad .. "| " .. table.concat(wa, " "))
  -- the door signal: on at every stop, off 5 s before each takeoff
  local late = ""; for i, k in ipairs(L.to) do local off, on; for _, o in ipairs(L.outs) do if o[2] == "right" and o[1] <= k.t + 0.1 then if o[3] then on = o[1] else off = o[1] end end end; if not on or not off or off < on or k.t - off < 4 or k.t - off > 7 then late = late .. i .. ":" .. tostring(off and k.t - off) .. " " end end
  L.chk("door signal off 5 s before each takeoff", late == "", late); L.chk("few writes", L.saves <= 6 * #L.to + 20, L.saves)
  return L.report(F, SIM)
end
return S
