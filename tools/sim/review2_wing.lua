-- review2: manual flight low over the runway (H metres wheel height), pilot holds D (bank right) for HOLD seconds.
-- Shows whether rollLaw's wing-tip limit (1.5 m under the tip) really holds once the plane is banked.
local H, HOLD = tonumber(os.getenv("H") or 5), tonumber(os.getenv("HOLD") or 3)
local S = { t0 = 1000, duration = 9, events = {} }
if os.getenv("AIL") then S.P = { ailEff = 0.0289 * tonumber(os.getenv("AIL")) } end   -- AIL=n: ailerons n times stronger than the sim default
function S.init(SIM, P)
  SIM.y = 68.86 + H; SIM.psi = 30; SIM.th = tonumber(os.getenv("TH") or 6.0); local V = 82
  SIM.vx = V * math.sin(math.rad(30)); SIM.vz = -V * math.cos(math.rad(30)); SIM.vy = 0
  SIM.thrLv = { 10, 10 }
end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
ev(0.1, function(F) F.FUEL.hydOk = true end)
ev(0.3, function(F) F.cmd("man") end)
ev(1.0, function(F, SIM) SIM.keys[68] = true end)
ev(1.0 + HOLD, function(F, SIM) SIM.keys[68] = nil end)
local st = { tip = 99 }
local rows = {}
function S.every(F, SIM, P, el)
  local ra = SIM.y - 68.86
  local tip = 5.07 + ra - 4 * (math.sin(math.rad(SIM.th)) - math.sin(math.rad(0.12))) - 39 * math.sin(math.rad(SIM.ph))
  if tip < st.tip then st.tip = tip; st.at = ("t=%.2f ra=%.1f roll=%.1f bankCmd=%.1f optOk=%s dwr=%s dwl=%s"):format(el, ra, SIM.ph, F.T.bank or 0, tostring(F.S.optOk), tostring(F.S.dwr and math.floor(F.S.dwr * 10) / 10), tostring(F.S.dwl and math.floor(F.S.dwl * 10) / 10)) end
  if st.wasOk and not F.S.optOk and not st.lost then st.lost = ("t=%.2f ra=%.1f roll=%.1f pitch=%.1f right tip %.1f m; readings nose=%s tail=%s left=%s right=%s"):format(el, ra, SIM.ph, SIM.th, tip, tostring(F.S.dnose and math.floor(F.S.dnose*10)/10), tostring(F.S.dtail and math.floor(F.S.dtail*10)/10), tostring(F.S.dwl and math.floor(F.S.dwl*10)/10), tostring(F.S.dwr and math.floor(F.S.dwr*10)/10)) end
  st.wasOk = st.wasOk or F.S.optOk
  if math.floor(el * 20 + 0.5) % 10 == 0 then rows[#rows + 1] = ("  t=%.1f ra=%4.1f roll=%5.1f cmd=%5.1f tipR=%5.2f optOk=%s"):format(el, ra, SIM.ph, F.T.bank or 0, tip, tostring(F.S.optOk)) end
end
function S.report(F)
  return table.concat(rows, "\n") .. ("\nREVIEW2 wing: lowest right wing tip %.2f m at %s\n  sensors dropped out (optOk false) at %s\n  wing protection ever used: %s"):format(st.tip, tostring(st.at), tostring(st.lost), tostring(F.api.PROT.wing ~= nil))
end
return S
