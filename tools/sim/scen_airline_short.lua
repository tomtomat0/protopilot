-- TEST is too short to go on straight ahead after the landing (LENT=1200). TURN=1: the player has said that the east side is free: it turns round (or rolls
-- back and turns twice) and leaves by itself. Without it: it says so, waits, never tries, and goes on when somebody has turned it round
local L = dofile("tools/sim/scen_airline_lib.lua"); local E = os.getenv
local S = { t0 = 1000, duration = tonumber(E("DUR") or 4000), events = {} }; local st = 0
function S.init(SIM, P) L.init(SIM, P, tonumber(E("ALONG"))) end
S.events[1] = { t = 1, fn = function(F) L.world(F); L.setup(F, 30, 60, 30, 1); F.cmd("airline out right"); if E("TURN") then for i = 1, 3 do F.cmd(("airline turn %d %s"):format(i, E("TURN"))) end end; if E("GEO") then S.geo = true end; F.cmd("airline start") end }
function S.every(F, SIM, P, el)
  if not F then return end; L.tick(F, SIM, el); local r = L.run(); if not r then return end; local ph = F.M.phase
  if st == 0 and #L.ld == 1 then st = 1; S.w = el; S.a0 = #L.autos end
  if st == 1 then
    local a, al, len, lt = L.at(F, SIM.x, SIM.z); if ph ~= "TAXI" then S.tx0 = el end; if ph == "TAXI" then S.taxi = (S.taxi or 0) + 0.05; S.aside = math.max(S.aside or 0, math.abs((SIM.x - F.AIRPORTS["TEST/06"].x) * math.cos(math.rad(60)) + (SIM.z - F.AIRPORTS["TEST/06"].z) * math.sin(math.rad(60)))); if L.rs.out.right and el > (S.tx0 or 0) + 1 then L.viol[#L.viol + 1] = "doors open while turning" end end
    if el > S.w + 40 and not S.sh and ph == "PARKED" then S.sh = true; L.page(); L.T.shot("at the short runway") end
    if not E("TURN") and el > S.w + 600 and not S.asked then S.asked = true; L.chk("waits, did not try", #L.autos == S.a0 and #L.to == 1); L.chk("page says so", L.T.has("RUNWAY AHEAD TOO SHORT"), F.M.msg); S.hand = E("BYHAND") and 1 end
    if S.hand and ph == "PARKED" and SIM.V < 0.1 then      -- somebody turns it round by hand (DRIVE page), rolls back to the end and turns again
      local _, _, _, lt = L.at(F, SIM.x, SIM.z); if S.hand == 1 then S.hand = 2; F.cmd("drive go"); F.cmd("drive turn"); S.ht = el
      elseif S.hand == 4 then S.hand = 5; F.cmd("drive go"); F.cmd("drive turn"); S.ht = el end end
    if S.hand and F.api.FR.drv and el > (S.hg or 0) + 10 then S.hg = el; F.cmd("drive go") end
    if S.hand == 2 and el > S.ht + 35 then S.hand = 3 end; if S.hand == 5 and el > S.ht + 32 then S.hand = nil; F.cmd("drive stop") end
    if S.hand == 3 then local r = F.AIRPORTS["TEST/06"]; local c = math.rad(60); local al2 = (SIM.x - r.x) * math.sin(c) - (SIM.z - r.z) * math.cos(c); if al2 < 60 then S.hand = 4; F.cmd("drive stop") end end
    if #L.to == 2 then st = 2; L.chk("left TEST again", true, ("after %.0f s, turned %.0f s, %.0f m aside, course %.0f"):format(el - S.w, S.taxi or 0, S.aside or 0, SIM.psi)) end
  end
  if st == 2 and r.st == "end" then st = 3; S.duration = el + 5 end
  if r.st == "wait" and not S.no then S.no = true; L.chk("not paused", false, r.why) end
end
function S.report(F, SIM)
  if E("STAY") then L.chk("stays and says so: no turn can help", st == 1 and #L.to == 1 and #L.autos == S.a0 and L.T.has("RUNWAY AHEAD TOO SHORT"), F.api.FR.ao.mods.airline.held()) else L.chk("finished the round", st == 3, st) end return L.report(F, SIM) end
return S
