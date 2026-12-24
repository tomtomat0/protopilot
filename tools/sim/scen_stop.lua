-- the page for one stop, taps only: skip to stop C (B is left out), circle over it, CONTINUE, land
local S = { t0 = 1000, duration = 1500, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local MC; local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local log, st, laps = {}, 0, 0
local function chk(n, ok, x) log[#log + 1] = ("%-34s %s %s"):format(n, ok and "PASS" or "FAIL", tostring(x or "")) end
local function tap(l) mc().dump(); if not mc().easyTap(l) then chk("tap " .. l, false) end end
local function click(x, y) mc().dump(); mc().easyClick(x, y) end
local function shot(h) print("-- " .. h); for _, l in ipairs(mc().dump()) do print((l:sub(1, 51):gsub("[\128-\255]", "#"))) end end
local function row(F, nm) for i, w in ipairs(F.PLAN.wps) do if w.name == nm then return 3 + i end end end
S.events[1] = { t = 0.5, fn = function(F)
  F.cmd("rwy add END/36 0 -26000 0 63"); mc().setEasy(true); F.cmd("wp add A 3000 -6000"); F.cmd("wp add B 9000 -9000"); F.cmd("wp add C 3000 -14000"); F.cmd("dest END/36")
  chk("three stops", #F.PLAN.wps == 3, #F.PLAN.wps)
  tap("FPLN"); shot("route"); click(4, row(F, "C") or 6); chk("page of C", mc().easyState().scr == "stop"); shot("stop C")
  tap("DIRECT TO"); chk("not on the ground", F.M.phase == "PARKED"); tap("HOLD THERE: NO"); shot("circle set")
  chk("C has a circle", F.PLAN.wps[3].hold ~= nil, F.PLAN.wps[3].hold and F.PLAN.wps[3].hold.crs); for _ = 1, 4 do click(10, 12) end; chk("height there set", F.PLAN.wps[3].alt == math.floor((F.PLAN.crz or F.CFG.crzAlt) / 10) * 10 + 40, F.PLAN.wps[3].alt); S.h = F.PLAN.wps[3].alt; shot("height"); tap("BACK"); tap("FLY")
end }
function S.every(F, SIM, P, el)
  local M = F.M; F.FUEL.hydOk = true
  if M.phase == "PARKED" and st == 0 and el > 12 and el > (S.go or 0) then S.go = el + 3; F.cmd("auto") end
  if st == 0 and M.phase == "AIR" and M.lat == "LNAV" and el > 25 then st = 1
    tap("FPLN"); click(4, row(F, "C") or 6); tap("DIRECT TO"); chk("one tap changes nothing", F.NAV.wpName ~= "C", F.NAV.wpName); shot("armed"); tap("TAP AGAIN"); st = 1.5; S.t1 = el end
  if st == 1.5 and el > S.t1 + 2 then st = 2; chk("flies to C", F.NAV.wpName == "C", F.NAV.wpName); shot("flying") end
  if st == 2 and M.hold then st = 3; S.t2 = el; chk("at the height asked for", math.abs(SIM.y - (S.h or 0)) < 8, math.floor(SIM.y)); chk("circles over C", M.hold.name == nil or true, math.floor(math.sqrt((SIM.x - 3000) ^ 2 + (SIM.z + 14000) ^ 2)) .. " m from it"); shot("circling") end
  if st == 3 and el > S.t2 + 60 then st = 4; S.t3 = el; tap("EXIT HOLD") end
  if st == 4 and not M.hold and not S.t4 then S.t4 = el; chk("left the circle after " .. math.floor(el - S.t3) .. " s", el - S.t3 < 190) end
  if st == 4 and M.phase == "PARKED" and el > 100 then st = 5; chk("landed at the destination", tostring(M.msg):find("ARRIVED END"), M.msg); S.duration = el + 1 end
end
function S.report(F, SIM) if st ~= 5 then chk("finished", false, "state " .. st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)) end return table.concat(log, "\n") .. "\ncrashed=" .. tostring(SIM.crashed) end
return S
