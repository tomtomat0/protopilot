local S = { t0 = 1000, duration = 3, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 180; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
function S.report(F) local R = {}; local FR, C = F.api.FR, F.CFG
  R[#R + 1] = ("aClb %s aLim %.1f A %.3f B %.3f grav %.1f"):format(tostring(C.alphaClb), FR.aLim(), C.liftA, C.liftB, F.S.grav)
  for _, y in ipairs({ 69, 120, 200, 280 }) do local t = ("y%d p%.2f:"):format(y, F.api.pressAt and F.api.pressAt(y) or 0); for _, a in ipairs({ 7, 9, 11, 13, 15 }) do local v = FR.vAt(a, (F.api.pressAt or FR.pressAt)(y)); t = t .. (" a%d V%.0f R%.0f"):format(a, v, v * v * 1.06 / (11 * math.tan(math.rad(18)))) end; R[#R + 1] = t end
  return table.concat(R, "\n") end
return S
