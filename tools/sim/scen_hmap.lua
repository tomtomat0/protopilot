-- the terrain map /heights.dat: read, hills before a runway found by themselves, damaged and foreign files, the question about hills, the terrain line
local S = { t0 = 1000, duration = 14, events = {} }; local bad = 0
local function chk(n, ok, v) print((ok and "PASS " or "FAIL ") .. n .. " " .. tostring(v)); if not ok then bad = bad + 1 end end
local function map(c, x0, z0, w, h, f) local b, l, q = {}, nil, 0; local function put() if l then b[#b + 1] = string.char(l, q) end end
  for k = 0, h - 1 do for i = 0, w - 1 do local y = f(x0 + (i + .5) * c, z0 + (k + .5) * c); local v = y and math.ceil((y + 64) / 2) or 0; if v == l and q < 255 then q = q + 1 else put(); l, q = v, 1 end end end
  put(); local d = table.concat(b); return ("PPH1 %d %d %d %d %d %d test\n"):format(c, x0, z0, w, h, #d) .. d end
-- HILL/36 is landed northwards from z 0 on: a hill of 60 m 1.5 km before it; FREE has flat land; HALF lies at the edge of the map
local function gnd(x, z) if x > 20000 then return nil end; if math.abs(x) < 400 and z > 1300 and z < 1700 then return 123 end; return 63 end
function S.init(SIM) SIM.disk["/heights.dat"] = map(128, -12800, -12800, 200, 200, gnd) .. "PPH1 64 0 0 broken"; SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 5000, 0 end
S.events[1] = { t = 0.5, fn = function(F) for _, l in ipairs({ "rwy ends HILL 0 0 0 -2500 63", "rwy ends FREE 5000 0 5000 -2500 63", "rwy ends HALF 5000 9000 5000 6500 63", "rwy ends OUT 90000 0 90000 -2500 63" }) do F.cmd(l) end end }
S.events[2] = { t = 9, fn = function(F) local A = F.AIRPORTS; local FR = F.api.FR
  chk("one good map, the damaged one left out", #FR.hm == 1, #FR.hm); chk("no error", FR.hmErr == nil, FR.hmErr)
  chk("height of the hill", FR.hAt(0, 1500) == 124, FR.hAt(0, 1500)); chk("outside: not known", FR.hAt(90000, 0) == nil, FR.hAt(90000, 0))
  chk("line from the map, but still asked: OUT lies beyond it", FR.terr.top == 124 and FR.terr.kind == nil and FR.terrFloor() ~= nil, tostring(FR.terr.top) .. " " .. tostring(FR.terr.kind))
  F.cmd("land hills"); FR.hmLine(); chk("hills answered: at least what the map shows", FR.terr.top >= 124 and FR.terr.kind == "hills", tostring(FR.terr.top) .. " " .. tostring(FR.terr.kind))
  local a = A["HILL/36"].app or {}; chk("hill before HILL/36", a.obsH and a.obsH >= 58 and a.obsH <= 64 and a.obsD > 1100 and a.obsD < 1700, tostring(a.obsD) .. " " .. tostring(a.obsH))
  chk("its glideslope passes it", F.api.APP(A["HILL/36"]).tch + (a.obsD + F.api.APP(A["HILL/36"]).aim) * math.tan(math.rad(F.api.APP(A["HILL/36"]).gs)) >= a.obsH + 14 or F.api.APP(A["HILL/36"]).fafAgl > a.obsH + 14, F.api.APP(A["HILL/36"]).gs)
  chk("nothing asked for HILL/36", not FR.unk("HILL/36")); chk("nothing asked for FREE/36", not FR.unk("FREE/36")); chk("no hill before FREE/36", not (A["FREE/36"].app or {}).obsD, (A["FREE/36"].app or {}).obsD)
  chk("still asked where the map ends", FR.unk("HALF/36") and FR.unk("OUT/36")); F.cmd("hill HILL/36 no"); chk("pilot says none: his word counts", not (A["HILL/36"].app or {}).obsD and not FR.unk("HILL/36")) end }
S.events[3] = { t = 12, fn = function(F) chk("and it stays so", not (F.AIRPORTS["HILL/36"].app or {}).obsD) end }
function S.every() end
function S.report() print(bad == 0 and "ALL PASS" or "SOME FAIL " .. bad) end
return S
