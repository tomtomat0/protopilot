local S = { t0 = 1000, duration = 60, events = {} }
function S.init(SIM) SIM.y = 140; SIM.psi = 30; SIM.th = 7; SIM.vx = 85 * math.sin(math.rad(30)); SIM.vz = -85 * math.cos(math.rad(30)); SIM.thrLv = { 10, 10 } end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true end }
S.events[2] = { t = 10, fn = function(F) F.cmd("ap hdg 120") end }
function S.every(F, SIM, P, el)
  if el > 9 and el < 40 and math.floor(el * 20 + 0.5) % 10 == 0 then
    print(string.format("%5.1f roll %+6.1f/%+6.1f  p %+5.2f/%+5.2f  q %+5.2f/%+5.2f r %+5.2f/%+5.2f ail %+.2f cmd %+.2f Tb %+.1f hdg %.0f/%.0f",
      el, SIM.ph, F.S.roll, SIM.p, F.S.p, SIM.q, F.S.q, SIM.r, F.S.r, SIM.ail, F.surf.roll, F.T.bank, SIM.psi, F.S.hdg))
  end
end
return S
