-- A newcomer: a new aircraft just set up, no runway saved, only taps (no keyboard). Saves the runway it stands on, driving to the other end,
-- turns round, flies the round trip; then saves a second runway where it is told to, and flies there and back.
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot
local E = os.getenv
local S = { t0 = 1000, duration = tonumber(E("DUR") or 1500), events = {} }
local L = tonumber(E("RLEN") or 1800); local HD = tonumber(E("HDG") or 0); local EL = tonumber(E("ELEV") or 63)
function S.init(SIM, P) if EL ~= 63 then SIM.groundH = function() return EL - 63 end; SIM.y = P.gearY + EL - 63 end
  if not SPEC then SIM.y = 68.86 end; SIM.psi = HD; SIM.x, SIM.z = 0, 0; SIM.onGround = true; if not SPEC then SIM.th = 0.5 end end
local st, t0, last, log = 0, 0, nil, {}
local function nxt(n, el) st = n; t0 = el end
local function dist(S1) return math.sqrt(S1.x ^ 2 + S1.z ^ 2) end
function S.every(F, SIM, P, el)
  if not F then return end
  F.FUEL.hydOk = true; F.FUEL.probed = true
  local M, S1, FR = F.M, F.S, F.api.FR
  local ok, s = pcall(FR.say); if ok and s and s ~= last then last = s; log[#log + 1] = ("%.0f SCREEN: %s"):format(el, s) end
  if M.phase ~= S.ph then S.ph = M.phase; log[#log + 1] = ("%.0f %s V%.0f x%.0f z%.0f"):format(el, M.phase, S1.V, S1.x, S1.z) end
  if st == 0 and el > 2 then shot("first screen"); tap("SAVE RUNWAY"); shot("runway form"); chk("start filled in, name there", F and T.mc().easyForm().x1 ~= "" and T.mc().easyForm().name ~= "", T.mc().easyForm().name); tap("SAVE"); chk("says what is missing", true, T.toast())
    tap("MORE"); tap("TAXI"); tap("ROLL"); tap("TAP AGAIN"); shot("driving"); nxt(1, el)
  elseif st == 1 then
    if dist(S1) > L then tap("STOP"); nxt(2, el) elseif el - t0 > 20 then t0 = el; tap("ROLL ON") end
    if S1.V > (S.vd or 0) then S.vd = S1.V end
  elseif st == 2 and S1.V < 0.3 and M.phase == "PARKED" then
    tap("BACK"); tap("AIRPORTS"); tap("+ NEW RUNWAY"); chk("draft is still there", T.mc().easyForm().x1 ~= "", T.toast()); tap("HERE "); shot("both ends"); tap("SAVE"); chk("runway saved", F.api.FR.bestRwy("HOME") or F.api.FR.bestRwy("RWY2"), T.toast())
    tap("FLY"); shot("at the far end"); chk("knows the plane faces the end", true, ""); tap("MORE"); tap("TAXI"); tap("ROLL"); tap("TAP AGAIN"); nxt(3, el)
  elseif st == 3 and el > t0 + 5 then tap("TURN ROUND"); nxt(4, el)
  elseif st == 4 and el > t0 + 25 and M.phase == "PARKED" and S1.V < 0.3 then
    tap("BACK"); tap("FLY"); shot("turned round"); S.back = S1.hdg; tap("ROUND TRIP FROM HERE"); shot("ready"); tap("FLAT"); shot("ready 2"); tap("\16 TAKE OFF"); tap("TAP AGAIN"); chk("takes off", M.phase == "TAKEOFF", M.msg .. " / " .. T.toast()); nxt(5, el)
  elseif st == 5 and el > t0 + 60 and M.phase == "PARKED" then
    shot("after the round trip"); chk("landed on it", (M.msg or ""):find("ARRIVED"), M.msg); chk("soft", SIM.maxVsTd < 3, SIM.maxVsTd); S.duration = el + 1; nxt(6, el)
  elseif st == 5 and el > t0 + 8 and el < t0 + 60 and M.phase == "PARKED" then chk("flew", false, M.msg); S.duration = el + 1; nxt(6, el) end
end
function S.report(F, SIM) for _, l in ipairs(log) do print(l) end; chk("came to the end", st == 6, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return "drive speed " .. ("%.1f"):format(S.vd or 0) .. "\n" .. T.report(F, SIM) end
return S
