-- manual flying with the keyboard (fly-by-wire: W/S = path angle, A/D = bank)
local S = { t0 = 1000, duration = 130, events = {} }
local rows = {}
function S.init(SIM, P)
  SIM.y = 115; SIM.psi = 30; SIM.th = 5.0; local V = 85
  SIM.vx = V * math.sin(math.rad(30)); SIM.vz = -V * math.cos(math.rad(30)); SIM.vy = 0
  SIM.thrLv = { 10, 10 }
end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
local K = { w = 87, s = 83, a = 65, d = 68 }
ev(0.1, function(F) F.FUEL.hydOk = true end)
ev(5, function(F) F.cmd("man") end)
ev(15, function(F, SIM) SIM.keys[K.s] = true end)      -- pull: climb
ev(16, function(F, SIM) SIM.keys[K.s] = nil end)
ev(35, function(F, SIM) SIM.keys[K.w] = true end)      -- push back to level
ev(36, function(F, SIM) SIM.keys[K.w] = nil end)
ev(55, function(F, SIM) SIM.keys[K.a] = true end)      -- roll left
ev(56.5, function(F, SIM) SIM.keys[K.a] = nil end)
ev(80, function(F, SIM) SIM.keys[K.d] = true end)      -- roll back
ev(81.5, function(F, SIM) SIM.keys[K.d] = nil end)
ev(100, function(F, SIM) SIM.keys[K.w] = true; SIM.keys[K.d] = true end)   -- combined
ev(101, function(F, SIM) SIM.keys[K.w] = nil; SIM.keys[K.d] = nil end)
function S.every(F, SIM, P, el)
  if math.floor(el * 20) % 10 == 0 then rows[#rows + 1] = { el, SIM.y, F.S.fpa, F.M.fpaT or 0, SIM.th, SIM.ph, F.M.bankT or 0, SIM.V } end
end
function S.report()
  local o = {}
  for _, w in ipairs({ { 5, 15 }, { 18, 35 }, { 38, 55 }, { 58, 80 }, { 83, 100 }, { 103, 130 } }) do
    local n, sf, sf2, sr, sr2, mxe, mxr = 0, 0, 0, 0, 0, 0, 0
    for _, r in ipairs(rows) do if r[1] >= w[1] + 3 and r[1] < w[2] then
      n = n + 1; sf = sf + r[3]; sf2 = sf2 + r[3] ^ 2; sr = sr + r[6]; sr2 = sr2 + r[6] ^ 2
      mxe = math.max(mxe, math.abs(r[3] - r[4])); mxr = math.max(mxr, math.abs(r[6] - r[7])) end end
    local mf, mr = sf / n, sr / n
    o[#o + 1] = string.format("[%3d-%3d] fpa %+5.2f sd %.2f max|fpa-cmd| %.2f | roll %+6.2f sd %.2f max|roll-cmd| %.2f",
      w[1], w[2], mf, math.sqrt(math.max(0, sf2 / n - mf * mf)), mxe, mr, math.sqrt(math.max(0, sr2 / n - mr * mr)), mxr)
  end
  return table.concat(o, "\n")
end
return S
