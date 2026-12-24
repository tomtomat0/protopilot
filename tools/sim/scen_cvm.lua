-- bend chosen from a map with a ridge on the direct way; then a new map without it: straight again. A bend set by hand stays.
local S = dofile("tools/sim/scen_prof.lua"); local ev = S.every; local st = 0; local out = {}
local function map(wall) local b = {}; local c, N = 64, 400; for k = 0, N - 1 do for i = 0, N - 1 do local x, z = -12800 + i * c, -12800 + k * c; local h = 63; if wall and z > -9500 and z < -8900 and math.abs(x) < 2500 then h = 200 end; b[#b + 1] = string.char(math.ceil((h + 64) / 2), 1) end end
  local d = table.concat(b); return ("PPH1 %d %d %d %d %d %d sim\n"):format(c, -12800, -12800, N, N, #d) .. d end
function S.every(F, SIM, P, el) if not F then return end; local FR = F.api.FR
  if st == 0 and el > 3 then st = 1; F.cmd("rwy ends W 0 0 0 4000 63"); local r = F.AIRPORTS["W/18"]; local function sh(t) local A = F.api.APP(r); out[#out + 1] = ("%s: cv %s/%s auto %s bad %s leg %s"):format(t, tostring(r.app and r.app.cv), tostring(r.app and r.app.cvA), tostring(r.cvM), tostring(A.obsBad), tostring(A.legBad)) end
    SIM.disk["/heights.dat"] = map(true); FR.hmLoad(); FR.hmDo("W/18"); sh("ridge"); SIM.disk["/heights.dat"] = map(false); FR.hmLoad(); FR.hmDo("W/18"); sh("no ridge")
    r.app = r.app or {}; r.app.cv, r.app.cvA = "R", 60; SIM.disk["/heights.dat"] = map(true); FR.hmLoad(); FR.hmDo("W/18"); sh("by hand"); S.duration = el + 1 end end
function S.report() local t = table.concat(out, "\n"); local ok = t:find("^ridge: cv [LR]/%d+ auto [LR]%d+ bad nil leg nil\nno ridge: cv nil/nil auto nil bad nil leg nil\nby hand: cv R/60 auto nil"); return "CVM " .. (ok and "PASS" or "FAIL") .. "\n" .. t end
return S
