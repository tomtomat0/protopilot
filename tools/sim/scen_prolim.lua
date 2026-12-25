-- PRO pages on any aircraft (SV = how fast it flies compared with the first one): typed speeds are taken within what THIS aircraft can fly, stay after a new fit, CLR = automatic
local T = dofile("tools/sim/lib_taps.lua"); local chk = T.chk
local S = { t0 = 1000, duration = 12, events = {} }; local st = 0
function S.init(SIM) if not os.getenv("PLANE") then SIM.y = 68.86; SIM.th = 0.5 end; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
function S.every(F, SIM, P, el)
  if not F or st > 0 or el < 4 then return end; st = 0.5
  F.FUEL.hydOk = true; local FR, C, M = F.api.FR, F.CFG, F.M; local m = T.mc(); m.setEasy(false)
  local sv = tonumber(os.getenv("SV")); if sv then FR.first = nil; FR.setLift(F.S.mass * F.S.grav / (0.97 * 0.592 * 73.3 * sv)) end
  print(("SPEEDS sv %.2f Vr %.0f V2 %.0f Vcrz %.0f Vapp %.0f Vmo %.0f lowest %.0f"):format(FR.sv or 1, C.Vr, C.V2, C.Vcrz, C.Vapp, C.Vmo, FR.spdLo()))
  local function put(side, n, s) m.key("DEL"); if s ~= "CLR" then m.type(tostring(s)) end; m.lsk(side, n); return m.state().msg end
  local function row(side, n) local l = m.dump()[2 * n + 1]; return side == "L" and l:sub(1, 13) or l:sub(14) end
  local function r(v) return math.floor(v + 0.5) end
  for _, q in ipairs({ { "L", 3, "Vclb", "vClb" }, { "L", 4, "Vcrz", "vCrz" }, { "L", 5, "Vdes", "vDes" } }) do
    m.key("PERF"); local lo, hi = FR.spdLo(), C.Vmo; local v = r((lo + hi) / 2)
    put(q[1], q[2], v); chk(q[3] .. " taken", FR.set[q[4]] == v, v .. " " .. tostring(m.state().msg)); chk(q[3] .. " shown", row(q[1], q[2]):find(tostring(v), 1, true), row(q[1], q[2]))
    local e = put(q[1], q[2], hi + 20); chk(q[3] .. " too fast refused", FR.set[q[4]] == v and tostring(e):find("OUT OF RANGE"), e); e = put(q[1], q[2], math.max(lo - 5, 1)); chk(q[3] .. " too slow refused", FR.set[q[4]] == v and tostring(e):find("OUT OF RANGE"), e)
    FR.fit(); chk(q[3] .. " stays after a new fit", FR.set[q[4]] == v)
    put(q[1], q[2], "CLR"); chk(q[3] .. " automatic again", FR.set[q[4]] == nil, FR.set[q[4]]) end
  for _, q in ipairs({ { "L", 1, "Vr" }, { "L", 2, "V2" } }) do
    m.key("PERF"); local n = FR.nrm[q[3]]; local v = r(n * 1.1); local w = put(q[1], q[2], v); chk(q[3] .. " taken", C[q[3]] == v and FR.set[q[3]] == v, v .. " " .. C[q[3]] .. " " .. tostring(w) .. " " .. tostring(M.phase))
    FR.fit(); chk(q[3] .. " stays", C[q[3]] == v, C[q[3]]); local e = put(q[1], q[2], r(n * 1.6)); chk(q[3] .. " too fast refused", C[q[3]] == v and tostring(e):find("OUT OF RANGE"), e)
    put(q[1], q[2], "CLR"); chk(q[3] .. " automatic again", FR.set[q[3]] == nil and C[q[3]] == n, C[q[3]]) end
  m.key("PERF"); local n = C.Vapp; local lo = FR.vapLim(); local v = r(FR.nrm.Vapp) + math.min(lo + 0, -1)
  put("R", 5, v); chk("APPR SPD taken", r(C.Vapp) == v and FR.set.dVapp, v .. " " .. C.Vapp); FR.fit(); chk("APPR SPD stays", r(C.Vapp) == v, C.Vapp); chk("normal one not moved", FR.nrm.Vapp == n, FR.nrm.Vapp .. " " .. n)
  local e = put("R", 5, r(n * 0.7)); chk("APPR SPD too slow refused", r(C.Vapp) == v and tostring(e):find("OUT OF RANGE"), e); put("R", 5, "CLR"); chk("APPR SPD automatic", C.Vapp == n, C.Vapp)
  put("R", 1, 5); chk("CLB FPA", C.climbFpa == 5, C.climbFpa); put("R", 1, "CLR"); chk("CLB FPA automatic", C.climbFpa == FR.nrm.climbFpa, C.climbFpa)
  put("R", 3, 16); chk("MAX BANK", C.maxBank == 16, C.maxBank); F.api.savePerf(); chk("the normal bank is kept", textutils.unserialize(fs.open("/fms_perf.txt", "r").readAll()).maxBank == FR.nrm.bank); put("R", 3, "CLR"); chk("MAX BANK automatic", C.maxBank == FR.nrm.bank, C.maxBank)
  m.key("INIT"); local ri; for i = 1, 6 do if m.dump()[2 * i]:find("CRZ SPD") then ri = i end end; local w = r((FR.spdLo() + C.Vmo) / 2); put("R", ri, w); chk("CRZ SPD on INIT", FR.set.vCrz == w, tostring(FR.set.vCrz) .. " " .. row("R", ri)); put("R", ri, "CLR")
  chk("nothing left behind", FR.isNormal()); st = 1
end
function S.report(F, SIM) chk("done", st == 1); return "PROLIM\n" .. T.report(F, SIM) end
return S
