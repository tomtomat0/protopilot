-- pictures for the manual: the terrain map, the way round the peaks, no-fly zones, hills before a runway. SHOTDIR=dir MEMFS=1
local T = dofile("tools/sim/lib_taps.lua"); local tap, shot, click = T.tap, T.shot, T.click
local S = { t0 = 1000, duration = 900, events = {} }
local function map(c, x0, z0, w, h, f) local b, l, q = {}, nil, 0; local function put() if l then b[#b + 1] = string.char(l, q) end end
  for k = 0, h - 1 do for i = 0, w - 1 do local y = f(x0 + (i + .5) * c, z0 + (k + .5) * c); local v = math.ceil((y + 64) / 2); if v == l and q < 255 then q = q + 1 else put(); l, q = v, 1 end end end
  put(); local d = table.concat(b); return ("PPH1 %d %d %d %d %d %d test\n"):format(c, x0, z0, w, h, #d) .. d end
local HILL = { { 2500, -7500, 1700, 230 }, { 1200, -9000, 1300, 190 }, { 4200, -8600, 1200, 150 }, { -6000, -3500, 2400, 110 }, { 11000, -5000, 2600, 120 }, { 11500, -18000, 2200, 95 }, { -3500, -18500, 2500, 130 }, { -8000, -11000, 1800, 60 }, { 13500, -11500, 1700, 70 } }
local function gnd(x, z) local y = 63; for _, h in ipairs(HILL) do local d = ((x - h[1]) ^ 2 + (z - h[2]) ^ 2) / h[3] ^ 2; y = y + h[4] * math.exp(-d * 1.6) * (1 + 0.12 * math.sin(x / 310) * math.cos(z / 270)) end; return y < 66 and 62 or y end
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.x, SIM.z = 0, 0; SIM.onGround = true; SIM.disk["/heights.dat"] = map(128, -12800, -28160, 220, 260, gnd) end
local st, nx, n, L = 0, 0, 0, 0
S.events[1] = { t = 0.5, fn = function(F) F.cmd("rwy ends HOME 0 0 0 -2100 63"); F.cmd("rwy ends LAKE 5000 -21000 5000 -23200 63"); T.mc().setEasy(true) end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; F.FUEL.total = 96000 - el * 14; F.FUEL.burner = 4000; F.FUEL.e = { 16000, 16000 }; F.FUEL.tanks = { 1 }; F.FUEL.scanned = 1; local M, S1, FR = F.M, F.S, F.api.FR
  if M.phase ~= S.ph then S.ph = M.phase; print(("%.0f %s %s %s"):format(el, M.phase, tostring(M.msg), T.toast())) end
  if st == 0 and el > 40 then st = 1; print("line", FR.terr.top, FR.terr.kind); tap("MAP"); shot("map empty"); tap("FLY"); click(5, 5); shot("chosen"); if T.has("How high") then tap("MOUNTAINS"); shot("chosen2") end; L = el
  elseif st == 1 and el > L + 12 then st = 2; shot("ready"); tap("MAP"); shot("map route"); print("   [" .. table.concat(T.mc().easyButtons(), "|") .. "]")
    click(24, 9); shot("map spot"); tap("NO-FLY ZONE"); shot("zone new"); tap("SMALLER"); tap("SMALLER"); click(27, 8); shot("zone moved"); tap("SAVE"); shot("zone saved"); L = el; S.z = true
  elseif st == 2 and not S.z2 and el > L + 14 then S.z2 = true; T.mc().ezReset(); tap("MAP"); shot("zone round"); F.cmd("zone NF1 del"); F.cmd("zone GUNS -2500 -9500 1300"); L = el
  elseif st == 2 and S.z2 and el > L + 12 then st = 3; T.mc().ezReset(); tap("MAP"); shot("map zone"); tap("NO-FLY ZONES"); shot("zone list"); tap("BACK"); tap("PERF"); tap("VERTICAL"); shot("vertical"); tap("APPROACH"); shot("approach"); print("   [" .. table.concat(T.mc().easyButtons(), "|") .. "]"); tap("SYSTEMS"); shot("systems"); tap("FLY"); tap("\16 TAKE OFF"); tap("TAP AGAIN"); print("GO", M.phase, T.toast()); L = el
  elseif st == 3 then if M.phase == "PARKED" and el > L + 14 and not S.g2 then S.g2 = true; T.mc().ezReset(); shot("asks"); print("B [" .. table.concat(T.mc().easyButtons(), "|") .. "]"); for _, w in ipairs({ "GO ANYWAY", "\16 TAKE OFF", "TAP AGAIN", "SURE" }) do if T.has(w) then tap(w); print(w, M.phase, T.toast()) end end end; if el >= nx and M.phase ~= "TAKEOFF" and M.phase ~= "PARKED" and n < 400 then nx = el + 5; n = n + 1; T.mc().ezReset(); tap("MAP"); T.pix(("m%03d"):format(n)) end
    if M.phase == "PARKED" and el > L + 60 then S.duration = el + 1; st = 9; print("landed", el) end end
end
function S.report(F, SIM) return T.report(F, SIM) end
return S
