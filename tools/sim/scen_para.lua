-- several runways at one airport: names (L, C, R, the number next to it), pages, change, delete, radio offers. No flying.
local T = dofile("tools/sim/lib_taps.lua"); local S = { t0 = 1000, duration = 14, events = {} }; local step, bad, n = 0, {}, 0
local function ck(ok, s) n = n + 1; if not ok then bad[#bad + 1] = s; print("BAD", s) end end
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63") end }
local function fill(x, z1, z2, nm) local f = T.mc().easyForm(); if nm then f.name = nm end; f.x1, f.z1, f.x2, f.z2 = x, z1, x, z2; T.mc().dump(); f.y = "63" end
local function names(F, apt) local L = {}; for k, r in pairs(F.AIRPORTS) do if r.apt == apt then L[#L + 1] = k:match("/(.+)$") end end; table.sort(L); return table.concat(L, " ") end
local function wrap(a) return (a + 180) % 360 - 180 end
local function check(F, apt, nr, what)      -- every rule a pilot counts on
  local A, c = F.AIRPORTS, 0
  for id, r in pairs(A) do if r.apt == apt then c = c + 1; local num, l = id:match("/(%d%d)(%a?)%d?$")
    ck(num, what .. " odd name " .. id); local o = F.api.FR.oppRwy(id); ck(o and F.api.FR.oppRwy(o) == id and A[o].x == r.ex and A[o].z == r.ez, what .. " other end of " .. id .. " is " .. tostring(o))
    if num and o then local on, ol = o:match("/(%d%d)(%a?)"); ck((tonumber(num) - tonumber(on)) % 36 == 18, what .. " " .. id .. " " .. o); ck(({ L = "R", R = "L", C = "C", [""] = "" })[l] == ol, what .. " letters " .. id .. " " .. o)
      ck(math.abs(wrap(tonumber(num) * 10 - r.crs)) <= 36, what .. " number far off " .. id .. " " .. r.crs)
      for k, q in pairs(A) do if q.apt == apt and k ~= id and k:match("/(%d%d)") == num then      -- L is left of C is left of R, seen by the pilot
        local h = math.rad(r.crs); local s = (q.x + q.ex - r.x - r.ex) / 2 * math.cos(h) + (q.z + q.ez - r.z - r.ez) / 2 * math.sin(h); local m = k:match("%d%d(%a)")
        local v = { L = 1, C = 2, R = 3 }; ck(m and v[l] and (v[m] > v[l]) == (s > 0), what .. " order " .. id .. " " .. k) end end end end end
  ck(c == 2 * nr, what .. " count " .. c .. " wanted " .. 2 * nr)
end
local function put(F, apt, i, crs, gap, stag) local h = math.rad(crs); local ux, uz, rx, rz = math.sin(h), -math.cos(h), math.cos(h), math.sin(h); local x, z = 20000 + rx * i * gap + ux * (stag or 0), -9000 + rz * i * gap + uz * (stag or 0)
  F.cmd(("rwy ends %s %.0f %.0f %.0f %.0f 63"):format(apt, x, z, x + ux * 2000, z + uz * 2000)) end
S.events[2] = { t = 3, fn = function(F)
  math.randomseed(7)
  for _, crs in ipairs({ 0, 4, 7, 45, 88, 90, 137, 174, 176, 180, 233, 270, 355, 359 }) do for nr = 1, 9 do
    local O = {}; for i = 1, nr do O[i] = i end; for i = nr, 2, -1 do local j = math.random(i); O[i], O[j] = O[j], O[i] end
    for k, i in ipairs(O) do put(F, "CITY", i, (crs + (k % 2) * 180) % 360, 60, math.random(0, 900)); check(F, "CITY", k, crs .. "x" .. k) end
    if nr < 7 and crs == 0 then print(nr .. " side by side: " .. names(F, "CITY")) end
    for k = nr - 1, 0, -1 do local L = F.api.FR.strips("CITY"); ck(#L == k + 1, "strips"); F.api.FR.rwyDel(L[math.random(#L)][math.random(2)]); check(F, "CITY", k, crs .. " del " .. k) end
  end end
  -- a neighbour that already has the next number; one across; the destination goes along with its new name
  put(F, "CITY", 1, 350, 80); put(F, "CITY", 1, 90, 80); for i = 1, 4 do put(F, "CITY", i + 9, 0, 80) end; print("with 35 and 09: " .. names(F, "CITY")); check(F, "CITY", 6, "mixed")
  while true do local L = F.api.FR.strips("CITY"); if #L == 0 then break end; F.api.FR.rwyDel(L[1][1]) end
  put(F, "CITY", 3, 0, 80); F.cmd("dest CITY/36"); local r = F.AIRPORTS[F.PLAN.dest]; put(F, "CITY", 1, 0, 80); ck(F.PLAN.dest == "CITY/36R" and F.AIRPORTS[F.PLAN.dest] == r, "dest is " .. tostring(F.PLAN.dest)); print(F.M.msg)
  put(F, "CITY", 1, 0, 80, 40); check(F, "CITY", 2, "measured again"); put(F, "CITY", 1.12, 0.6, 80, -30); check(F, "CITY", 2, "measured again askew")
  F.cmd("rwy len CITY/36R 2500"); check(F, "CITY", 2, "len"); ck(F.AIRPORTS["CITY/36R"].len == 2500, "len kept"); F.cmd("dest HOME/36") end }
S.events[3] = { t = 5, fn = function(F, SIM) local t = T.mc(); t.setEasy(true); t.ezReset(); t.dump(); T.tap("AIRPORTS"); T.shot("airports"); T.click(23, 8); T.shot("city"); T.click(23, 5); T.shot("edit") end }
S.events[4] = { t = 7, fn = function(F) T.tap("DELETE"); T.tap("TAP AGAIN"); T.shot("one deleted"); ck(#F.api.FR.strips("CITY") == 1 and (names(F, "CITY") == "18 36"), "after delete: " .. names(F, "CITY"))
  T.tap("+ RUNWAY"); T.shot("add"); fill("20500", "-9000", "-11000"); T.tap("SAVE"); T.shot("second one"); ck(names(F, "CITY") == "18L 18R 36L 36R", "added: " .. names(F, "CITY"))
  T.tap("+ RUNWAY"); fill("20525", "-9000", "-11000"); T.tap("SAVE"); ck(T.toast():find("ONLY 25 m BESIDE"), "near one asked: " .. T.toast()); T.tap("BACK")
  -- the same place typed again under NEW RUNWAY; an airport that exists; one far away
  T.tap("BACK"); T.tap("+ NEW RUNWAY"); fill("20501", "-9010", "-10990", "CITY"); T.tap("SAVE"); ck(T.toast():find("IS THERE ALREADY"), "same asked: " .. T.toast())
  fill("20900", "-9010", "-10990"); T.tap("SAVE"); ck(T.toast():find("EXISTS: SAVE AGAIN ADDS"), "exists asked: " .. T.toast()); fill("60900", "-9010", "-10990"); T.tap("SAVE"); ck(T.toast():find("AWAY %- SAVE AGAIN ADDS"), "far asked: " .. T.toast()); T.tap("BACK")
  -- another name: for the whole airport; an airport that exists: only this runway moves
  F.cmd("dest CITY/36R"); T.click(23, 8); T.click(23, 8); local f = T.mc().easyForm(); f.name = "TOWN"; T.tap("SAVE"); T.shot("renamed"); ck(names(F, "TOWN") == "18L 18R 36L 36R" and names(F, "CITY") == "" and F.PLAN.dest == "TOWN/36R", "renamed: " .. names(F, "TOWN") .. " " .. tostring(F.PLAN.dest))
  T.click(23, 5); f = T.mc().easyForm(); f.name = "HOME"; T.tap("SAVE"); ck(T.toast():find("MOVES THIS RUNWAY"), "move asked: " .. T.toast()); T.tap("SAVE"); T.shot("moved"); ck(#F.api.FR.strips("HOME") == 2 and names(F, "TOWN") == "18 36", "moved: " .. names(F, "HOME") .. " / " .. names(F, "TOWN")) end }
S.events[5] = { t = 9, fn = function(F) T.tap("BACK"); T.click(23, 8); T.shot("town"); T.tap("DELETE ALL"); T.tap("TAP AGAIN"); T.shot("gone"); ck(names(F, "TOWN") == "", "all gone") end }
function S.report(F, SIM) if SIM.crashed or n < 1000 then bad[#bad + 1] = "stopped early" end; print(n .. " checks, " .. #bad .. " bad"); if T.bad > 0 then bad[#bad + 1] = table.concat(T.log, " ") end; return #bad == 0 and "PASS several runways" or "FAIL " .. bad[1] end
return S
