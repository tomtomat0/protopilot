-- the page OVERRIDE: every topic alone on SAFE (the others stay free), every topic alone on FREE, and what a tap on SAFE takes back
local W = dofile("tools/sim/walklib.lua"); local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot
local S = { t0 = 1000, duration = 9, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -26000 0 -26480 63"); F.cmd("rwy ends FAR 0 -60000 0 -62000 63") end }
local function look(n) shot(n); W.look(T.mc(), n) end
S.events[2] = { t = 4, fn = function(F) local ok, err = xpcall(function()
  local FR, M, CFG, PLAN = F.api.FR, F.M, F.CFG, F.PLAN; local set = FR.set; local far, city
  for i in pairs(F.AIRPORTS) do if i:find("^FAR/36") then far = i elseif i:find("^CITY/36") then city = i end end; F.cmd("dest " .. far)
  local app = function() return (F.AIRPORTS[far].app or {}) end
  -- one value of each topic, ordered twice: is it taken?
  local P = {
    speed = { function() FR.setFly("vCrz", 30) end, function() return set.vCrz == 30 end, function() FR.setFly("vCrz", nil) end },
    vapp = { function() FR.setFly("dVapp", -20) end, function() return set.dVapp == -20 end, function() FR.setFly("dVapp", nil) end },
    bank = { function() F.cmd("bank 45") end, function() return CFG.maxBank == 45 end, function() F.cmd("bank auto") end },
    climb = { function() FR.setFly("climbFpa", 15) end, function() return set.climbFpa == 15 end, function() FR.setFly("climbFpa", nil) end },
    gs = { function() FR.setFly("gs", 14) end, function() return set.gs == 14 end, function() FR.setFly("gs", nil) end },
    final = { function() FR.appSet(far, "tch", 30) end, function() return app().tch == 30 end, function() FR.appSet(far, "tch", nil) end },
    land = { function() F.cmd("dest " .. city) end, function() return PLAN.dest == city and FR.rkOn(F.AIRPORTS[city]) end, function() F.cmd("dest " .. far); set.rk = nil end },
    alt = { function() S.a = FR.ask("alt+", "TOO HIGH") end, function() return S.a == nil end, function() end },
    takeoff = { function() F.FUEL.hydOk = false; F.cmd("to"); S.b = tostring(M.msg); F.FUEL.hydOk = true end, function() return S.b:find("AGAIN = GO", 1, true) ~= nil end, function() S.b = "" end } }
  local function try(k) local p = P[k]; p[1](); if k ~= "takeoff" then p[1]() end; local r = p[2]() and true or false; p[3](); FR.rkQ = nil; return r end
  chk("nine topics", #FR.OVL == 9, #FR.OVL); for _, v in ipairs(FR.OVL) do chk("off: " .. v[1] .. " refused", P[v[1]] and not try(v[1])) end
  tap("MORE"); tap("EXTRAS"); look("extras off"); tap("OVERRIDE"); look("menu off"); tap("OVERRIDE SWITCH"); chk("asks first", T.toast():find("TAP AGAIN"), T.toast()); chk("not yet", not set.risk); tap("OVERRIDE SWITCH"); chk("on", set.risk == true); look("menu on")
  for _, v in ipairs(FR.OVL) do chk("all free: " .. v[1], try(v[1])) end
  for _, v in ipairs(FR.OVL) do local k = v[1]; tap("FREE " .. v[2]); local bad = {}; for _, w in ipairs(FR.OVL) do if try(w[1]) ~= (w[1] ~= k) then bad[#bad + 1] = w[1] end end; chk("only " .. k .. " safe", #bad == 0, table.concat(bad, " ")); tap("FREE " .. v[2]) end
  tap("ALL SAFE"); look("menu none"); for _, v in ipairs(FR.OVL) do chk("all safe: " .. v[1], not try(v[1])) end
  for _, v in ipairs(FR.OVL) do local k = v[1]; tap("FREE " .. v[2]); local bad = {}; for _, w in ipairs(FR.OVL) do if try(w[1]) ~= (w[1] == k) then bad[#bad + 1] = w[1] end end; chk("only " .. k .. " free", #bad == 0, table.concat(bad, " ")); tap("FREE " .. v[2]) end
  -- SAFE takes back its own values only
  tap("ALL FREE"); for _, k in ipairs({ "speed", "bank", "climb", "gs", "final" }) do P[k][1](); P[k][1]() end; chk("all set", P.speed[2]() and P.bank[2]() and P.climb[2]() and P.gs[2]() and P.final[2]())
  tap("FREE BANK"); chk("bank back inside", CFG.maxBank <= 30, CFG.maxBank); chk("the others stay", P.speed[2]() and P.climb[2]() and P.gs[2]() and P.final[2]()); look("menu bank")
  tap("BACK"); chk("EXTRAS says so", T.has("ON 8 OF 9")); look("extras on"); T.mc().ezReset(); tap("PERF"); tap("SPEEDS"); look("speeds"); chk("safe range only where it is free", T.has("safe") and not T.has("Bank 15"))
  F.cmd("override bank on"); chk("typed", FR.ov("maxBank"), M.msg); F.cmd("override climb off"); chk("typed off", not FR.ov("vs") and set.climbFpa ~= 15, tostring(set.climbFpa)); F.cmd("override"); chk("says it", tostring(M.msg):find("8 OF 9"), M.msg)
  F.cmd("override off"); chk("off: all inside", set.vCrz ~= 30 and set.gs ~= 14 and app().tch ~= 30); F.cmd("override on"); chk("the choice is kept", not FR.ov("vs") and FR.ov("gs"))
  local f = fs.open("/apset.txt", "r"); local s = f.readAll(); f.close(); chk("saved", s:find("ovN") and s:find("climb"), s:sub(1, 200))
  end, debug.traceback); if not ok then chk("no error", false, err) end end }
function S.report(F, SIM) chk("readable", #W.warn == 0, table.concat(W.warn, "|"):sub(1, 600)); return T.report(F, SIM) end
return S
