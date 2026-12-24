-- airborne restart, altitude steps, nose-down upset
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 240), events = {} }
local samples = {}
function S.init(SIM, P)
  SIM.y = 140; SIM.psi = 30; SIM.th = 7.5; local V = 85
  SIM.vx = V * math.sin(math.rad(30)); SIM.vz = -V * math.cos(math.rad(30)); SIM.vy = 0
  SIM.thrLv = { 10, 10 }
end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
ev(0.1, function(F) F.FUEL.hydOk = true end)
ev(20, function(F) F.cmd("ap alt 110") end)
ev(80, function(F) F.cmd("ap alt 160") end)
ev(140, function(F, SIM) SIM.th = SIM.th - 8; SIM.vy = -8 end)          -- upset: nose down, sinking
ev(200, function(F) F.cmd("ap hdg 120") end)
function S.every(F, SIM, P, el)
  if math.floor(el * 20) % 10 == 0 then samples[#samples + 1] = { el, SIM.y, F.M.altSel, SIM.th, SIM.ph, SIM.V } end
end
function S.report(F, SIM)
  local o = {}
  for _, w in ipairs({ { 20, 80 }, { 80, 140 }, { 140, 200 }, { 200, 240 } }) do
    local mn, mx, overs, psd = 1e9, -1e9, 0, {}
    local tgt
    for _, s in ipairs(samples) do if s[1] >= w[1] and s[1] < w[2] then
      tgt = s[3]; mn = math.min(mn, s[2]); mx = math.max(mx, s[2]) end end
    o[#o + 1] = string.format("[%d-%d] tgt %s  y range %.1f..%.1f", w[1], w[2], tostring(tgt), mn, mx)
  end
  return table.concat(o, "\n")
end
return S
