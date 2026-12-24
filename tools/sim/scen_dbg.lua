local S = { t0 = 1000, duration = 4, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
function S.report(F) local FR = F.api.FR; F.cmd("land hills"); F.cmd("rwy ends LAKE 3000 -14000 3000 -15100 63"); local r = F.AIRPORTS["LAKE/36"]; local o = {}
  FR.hillTop("LAKE/36", 3000, 110, -12000); FR.hillTop("LAKE/36", 3000, 400, -10000)
  do local T = r.tops; r.app = { cv = "L", cvA = 60 }; for _, k in ipairs({ 0, 1 }) do FR.hfNo = k == 1 and r or nil; local A = F.api.APP(r); local d, x = FR.cvAt(r, A, 3000, -10000); o[#o + 1] = ("clean%d R %.0f F %.0f gs %.1f %s fafAgl %.0f vapp %.0f wide %.1f top d %.0f x %.0f p69 %.2f"):format(k, A.cvR, A.cvF, A.gs, tostring(A.gsWhy), A.fafAgl, A.vapp, A.wide, d, x, F.S.press) end; FR.hfNo = nil end
  for _, c in ipairs({ "L", "R" }) do for _, w in ipairs({ 45, 60, 90 }) do r.app = r.app or {}; r.app.cv, r.app.cvA = c, w; FR.hillFit(r); local A = F.api.APP(r); local d, x = FR.cvAt(r, A, 3000, -10000)
    o[#o + 1] = ("%s%d cv %s R %.0f F %.0f D %.0f gs %.1f %s obs %s/%s bad %s short %s need %d/%d top at d %.0f x %.0f"):format(c, w, tostring(A.cv), A.cvR or 0, A.cvF or 0, A.cvD or 0, A.gs, tostring(A.gsWhy), tostring(A.obsD), tostring(A.obsH), tostring(A.obsBad), tostring(A.tooShort), A.needS, A.len, d, x) end end
  return table.concat(o, "\n") end
return S
