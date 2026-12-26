-- the slowest speed the pilot can choose by hand: it really flies that, holds its height, turns with it, and gets fast again
local S = { t0 = 1000, duration = 900, events = {} }; local st, t0, L, bad = 0, 0, {}, 0; local yl, yh, vl, al, dn = 1e9, -1e9, 1e9, 0, 0
local function chk(n, ok, x) if not ok then bad = bad + 1 end; L[#L + 1] = ("%-34s %s %s"):format(n, ok and "PASS" or "FAIL", tostring(x or "")) end
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 1200 0 -4000 63"); F.cmd("wp add A 0 -60000"); F.cmd("wp add B 0 -90000") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; local M, FR = F.M, F.api.FR
  if st == 0 and el > 3 then F.cmd("to free"); st, t0 = 1, el
  elseif st == 1 and M.phase == "AIR" and F.S.V > 8 and el > t0 + 150 then S.y0 = SIM.y; F.cmd("ap alt " .. math.floor(SIM.y)); S.v = FR.spdLo(); S.vm = FR.vMin(); F.cmd("spd 1"); chk("asked for the slowest", M.spdSel == S.v, ("%s, own %.0f"):format(tostring(M.spdSel), S.vm)); S.y0 = SIM.y; st, t0 = 2, el
  elseif st == 2 then if el > t0 + 45 then yl, yh = math.min(yl, SIM.y), math.max(yh, SIM.y); vl = math.min(vl, F.S.V); al = math.max(al, F.S.alpha or 0) end
    if el > t0 + 90 and not S.tn then S.tn = true; F.cmd("ap hdg 120") end
    if el > t0 + 200 then print(("AOA now %.1f model %.1f flap %s thr %.2f press %.3f NP %s mass %.0f"):format(F.S.alpha, F.S.alphaFor(0), tostring(F.api.flap and F.api.flap()), F.T and F.T.thr or -1, F.S.press, tostring(F.api.liftNat and F.api.liftNat(F.S.press)), F.S.mass)); chk("flies that slowly", vl < S.v + 3, ("%.1f of %d, normal lowest %.0f"):format(vl, S.v, S.vm)); chk("holds its height, turn as well", yh - yl < 17, ("%.0f to %.0f"):format(yl, yh)); chk("angle of attack below 16", al < 16, ("%.1f"):format(al)); F.cmd("ap hdg 0"); F.cmd("ap alt " .. math.floor(S.y0 - 45)); st, t0 = 2.5, el end
  elseif st == 2.5 then al = math.max(al, F.S.alpha or 0); if not S.up and el > t0 + 60 then S.up = true; chk("came down slowly", math.abs(SIM.y - S.y0 + 45) < 8, ("%.0f, %.0f m/s"):format(SIM.y, F.S.V)); F.cmd("ap alt " .. math.floor(S.y0 + 15)) end
    if el > t0 + 150 then chk("climbed slowly", math.abs(SIM.y - S.y0 - 15) < 8, ("%.0f, %.0f m/s"):format(SIM.y, F.S.V)); chk("angle never above 17", al < 17, ("%.1f"):format(al)); F.cmd("spd managed"); F.cmd("vmo " .. S.v); st, t0 = 3, el end
  elseif st == 3 and el > t0 + 60 then chk("fast again, no crash", not SIM.crashed and SIM.y > S.y0 - 60, ("%.0f"):format(F.S.V)); st = 4 end
end
function S.report(F, SIM) if SIM.crashed then chk("not crashed", false) end; chk("came to the end", st == 4, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return table.concat(L, "\n") .. "\n" .. (bad == 0 and "ALL PASS" or "SOME FAIL") end
return S
