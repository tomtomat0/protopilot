-- manual step commands (as the bridge test did on the real plane): 0 -> 1.5 -> 0 deg, bank 0 -> 12 -> 0
local S = { t0 = 1000, duration = 70, events = {} }
local rows = {}
function S.init(SIM) SIM.y = 140; SIM.psi = 30; SIM.th = 5.4; local V = 85
  SIM.vx = V * math.sin(math.rad(30)); SIM.vz = -V * math.cos(math.rad(30)); SIM.vy = 0; SIM.thrLv = { 10, 10 } end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
ev(0.1, function(F) F.FUEL.hydOk = true end)
ev(8, function(F) F.cmd("man"); F.M.fpaT = 0 end)
ev(15, function(F) F.M.fpaT = 1.5 end)
ev(30, function(F) F.M.fpaT = 0 end)
ev(45, function(F) F.M.bankT = 12 end)
ev(57, function(F) F.M.bankT = 0 end)
function S.every(F, SIM, P, el) if math.floor(el * 20) % 5 == 0 then rows[#rows + 1] = { el, F.S.fpa, SIM.ph } end end
function S.report()
  local o = {}
  local function ext(a, b, k) local mn, mx = 1e9, -1e9; for _, r in ipairs(rows) do if r[1] >= a and r[1] < b then mn = math.min(mn, r[k]); mx = math.max(mx, r[k]) end end; return mn, mx end
  local a1, b1 = ext(15, 30, 2); local a2, b2 = ext(30, 45, 2); local a3, b3 = ext(45, 57, 3); local a4, b4 = ext(57, 70, 3)
  o[#o + 1] = string.format("step 0->1.5: fpa max %.2f (overshoot %.2f) | 1.5->0: fpa min %.2f | bank 12: max %.1f | bank 0: min %.1f", b1, b1 - 1.5, a2, b3, a4)
  return table.concat(o, "\n")
end
return S
