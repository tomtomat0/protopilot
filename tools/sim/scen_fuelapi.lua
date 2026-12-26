-- fuel told by another program (EARS=1). HOW = file (a function), prog (a program with a loop), event, wire, none (nobody tells anything: no warning ever, whatever the engines read),
-- radio (a wireless modem: must not count), bad (nonsense), gone (it stops in flight), crash (the file fails). SAY = amount | burn | minutes. WANT = low | ok. TANK = what is in it at the start, USE = per second
local E = os.getenv; local S = dofile(E("SIMDIR") .. "/scen_mission.lua"); local ev, i0 = S.every, S.init; S.duration = tonumber(E("DUR") or 1500)
local HOW, SAY, WANT = E("HOW") or "event", E("SAY") or "amount", E("WANT") or "ok"; local tank, use = tonumber(E("TANK") or 1000), tonumber(E("USE") or 1); local full = tank
local log, last, said, el0, bad = {}, nil, -9, 0, {}
local function rep()
  if HOW == "bad" then return ({ { amount = "much" }, { amount = -5 }, { amount = 0 / 0 }, {}, "full", { minutes = "3" } })[math.floor(el0 / 20) % 6 + 1] end
  if SAY == "minutes" then return { minutes = tank / use / 60 } elseif SAY == "burn" then return { amount = tank, capacity = full, burn = use } end; return { amount = tank, capacity = full }
end
_G.SIMFUEL = rep
function S.init(SIM) i0(SIM); local pw, pt, pc = peripheral.wrap, peripheral.getType, peripheral.call
  peripheral.getType = function(n) if (HOW == "wire" or HOW == "radio") and n == "back" then return "modem" end return pt and pt(n) end
  local open = {}; peripheral.call = function(n, f, a) if n == "back" and (HOW == "wire" or HOW == "radio") then if f == "isWireless" then return HOW == "radio" elseif f == "isOpen" then return open[a] == true elseif f == "open" then open[a] = true; S.open = a; return end end return pc and pc(n, f, a) end
  if HOW == "file" then SIM.disk["/pp_fuel.lua"] = "local R = SIMFUEL; print('hello'); return function() return R() end" elseif HOW == "crash" then SIM.disk["/pp_fuel.lua"] = "return { fuel = function() local a = nil; return a.b end }"
  elseif HOW == "prog" then SIM.disk["/pp_fuel.lua"] = "while true do os.queueEvent('pp_fuel', SIMFUEL()); sleep(5) end" end
  local lf = loadfile; loadfile = function(q, m, e) if q == "/pp_fuel.lua" then return load(SIM.disk[q], "@/pp_fuel.lua", "t", e) end return lf(q, m, e) end; os.getComputerID = os.getComputerID or function() return 12 end
  local qe = os.queueEvent; os.queueEvent = function(n, ...) if n == "pp_fuel" then SIM.event(n, ...) else return qe and qe(n, ...) end end
end
function S.every(F, SIM, P, el)
  el0 = el; if F.M.phase ~= "PARKED" then tank = math.max(0, tank - use * 0.05) end
  local U = F.FUEL; U.fuelN = (U.fuelN or 0) + 1; U.tanks = {}; for i = 1, #F.CFG.engines do U.e[i] = 0 end      -- (what it would read itself says: all empty)
  if el - said >= 5 and not (HOW == "gone" and el > 150) then said = el
    if HOW == "event" or HOW == "bad" or HOW == "gone" then SIM.event("pp_fuel", rep())
    elseif HOW == "wire" or HOW == "radio" then SIM.event("modem_message", "back", 7710, 7710, { pp_fuel = rep() }, 5); SIM.event("modem_message", "back", 7710, 7710, { pp_fuel = { amount = 0 }, to = 999 }, 5); SIM.event("modem_message", "back", 5, 5, { pp_fuel = { amount = 0 } }, 5); SIM.event("modem_message", "back", 7710, 7710, "x") end end
  if ev then ev(F, SIM, P, el) end
  local FR = F.api.FR; if el > 20 and not S.key then S.key = tostring(FR.fuelKey()); S.why = FR.legWhy and FR.legWhy() end
  local m = tostring(F.M.msg); if m ~= last then last = m; if m:find("FUEL") or m:find("FIELD") or m:find("ENGINE") then log[#log + 1] = ("%.0f:%s"):format(el, m) end end
  if FR.fuel.low or FR.fuel.said then S.warn = S.warn or el end
  if #FR.stFuel() > 0 then bad[1] = "engine counted as empty" end
  if FR.fuel.endur and SAY ~= "amount" and F.M.phase == "AIR" then local d = math.abs(FR.fuel.endur - tank / use); S.off = math.max(S.off or 0, d) end
  if F.M.phase == "PARKED" and el > 100 and not S.fin then S.fin = true; S.duration = el + 12 end
end
function S.report(F, SIM)
  local key = ({ none = "nil", radio = "nil", bad = "nil", crash = "nil" })[HOW] or SAY == "minutes" and "s" or "a"; if S.key ~= key then bad[#bad + 1] = "source " .. S.key end
  if SIM.crashed or F.M.phase ~= "PARKED" then bad[#bad + 1] = F.M.phase end
  if WANT == "ok" and S.warn then bad[#bad + 1] = "warned" elseif WANT == "low" and not S.warn then bad[#bad + 1] = "no warning" end
  if S.off and S.off > (SAY == "minutes" and 8 or 30) then bad[#bad + 1] = ("off by %.0f s"):format(S.off) end
  local t = table.concat(log, " / "); local w = ({ gone = "NO FUEL REPORT ANY MORE", bad = "NOT UNDERSTOOD", crash = "SWITCHED OFF" })[HOW]; if w and not t:find(w) then bad[#bad + 1] = "nothing said" end
  if (HOW == "none" or HOW == "radio") and #log > 0 then bad[#bad + 1] = "words" end
  return ("%s FUELAPI %s %s: %s | burn learned %s (%s) | left %.0f | %s"):format(#bad == 0 and "PASS" or "FAIL", HOW, SAY, table.concat(bad, ", "), tostring(F.api.LEARN.burn), tostring(F.api.LEARN.bk), tank, t)
end
return S
