-- OVERRIDE for the values of one runway (Final leg, Final from, Threshold, Pattern): refused without it, warned with it, then really flown. And what only
-- OVERRIDE allows is red. LEG = metres of the final to fly (nothing: as short as it goes)
local T = dofile("tools/sim/lib_taps.lua"); local chk = T.chk
local function tap(l)      -- "Final leg -": the button of the line with that name
  local n, d = l:match("^(.-) ([-+])$"); if not n then return T.tap(l) end
  for y, q in ipairs(T.mc().dump()) do if q:find(n, 1, true) == 2 then return T.click(d == "-" and 15 or 24, y) end end; chk("line " .. n, false)
end
local SIDE = os.getenv("SIDE")      -- the runway lies across: it has to turn onto the final
local S = { t0 = 1000, duration = 1500, events = {} }; local st, t0, ga = 0, 0, 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd(SIDE and "rwy ends CITY 0 -30000 2400 -30000 63" or "rwy ends CITY 0 -30000 0 -32400 63") end }
local function say(n, s) chk(n, T.toast():find(s, 1, true), T.toast()) end
-- the colour of the value beside a label (14 = red, 4 = yellow, 9 = cyan of the blit letters)
local function col(lbl)
  local B, cx, cy, a, r = {}, 1, 1, "0", nil; for y = 1, 19 do B[y] = {} end
  local function put(s, u) for i = 1, #s do if B[cy] then B[cy][cx] = { s:sub(i, i), u and u:sub(i, i) or a } end; cx = cx + 1 end end
  T.mc().render({ setCursorPos = function(x, y) cx, cy = x, y end, write = function(s) put(tostring(s)) end, blit = function(s, u) put(s, u) end, setTextColor = function(c) a = colors.toBlit(c) end, setBackgroundColor = function() end,
    clear = function() end, clearLine = function() end, getSize = function() return 51, 19 end, setCursorBlink = function() end, isColor = function() return true end, setPaletteColor = function() end, setPaletteColour = function() end, setTextScale = function() end, getCursorPos = function() return cx, cy end })
  for y = 1, 19 do local s = ""; for x = 1, 51 do s = s .. (B[y][x] and B[y][x][1] or " ") end
    local i = s:find(lbl, 1, true); if i then for x = math.max(i + #lbl, 14), 51 do local q = B[y][x]; if q and q[1]:find("%d") then r = q[2]; break end end end; if r then break end end
  return ({ e = "red", ["4"] = "yellow", ["9"] = "cyan", ["3"] = "cyan" })[r or ""] or tostring(r)
end
local function twice(l) tap(l); local a = T.toast(); tap(l); return a end
local function step(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; local M, PLAN, FR, A = F.M, F.PLAN, F.api.FR, F.api
  if tostring(M.msg):find("GO AROUND") and not S.g then S.g = M.msg; ga = ga + 1 end
  if st == 0 and el > 3 then
    for i in pairs(F.AIRPORTS) do if i:find(SIDE and "^CITY/09" or "^CITY/36") then F.cmd("dest " .. i) end end; local id = PLAN.dest; local r = F.AIRPORTS[id]; local function ap() return A.APP(r) end; S.id = id
    tap("PERF"); tap("APPROACH"); tap("TOUCHDOWN"); T.shot("off"); chk("automatic: cyan", col("Final leg") == "cyan", col("Final leg"))
    S.lo = ap().ifDist; for _ = 1, 60 do tap("Final leg -") end; say("off: the limit", "THAT IS THE LIMIT"); S.min = ap().ifDist; chk("off: much shorter than by itself", S.min < S.lo - 1000, ("%.0f of %.0f"):format(S.min, S.lo)); chk("off: set by hand, not red", col("Final leg") == "yellow", col("Final leg"))
    -- after a miss: the same final again, unless the pilot wants it longer
    chk("after a miss: same, by itself", not FR.set.ifG and T.has("SAME")); local m, m0 = FR.missN, FR.miss0; local function miss(n) FR.missN, FR.miss0 = n, 0; local v = ap().ifDist; FR.missN, FR.miss0 = m, m0; return v end
    chk("off: as short after two misses", math.abs(miss(2) - S.min) < 1, miss(2)); tap("AFTER A MISS"); say("switched on", "A LONGER FINAL"); chk("on: shown", T.has("LONGER"))
    chk("on: half way, then all the way", miss(1) > S.min + 300 and miss(2) > miss(1) + 300 and math.abs(miss(0) - S.min) < 1, ("%.0f %.0f %.0f"):format(miss(0), miss(1), miss(2)))
    F.cmd("final"); chk("command tells", tostring(M.msg):find("A LONGER FINAL"), M.msg); F.cmd("final same"); chk("command: off", not FR.set.ifG, M.msg); T.shot("miss")
    local e = FR.setRisk(true); chk("on", FR.set.risk, e); chk("on: not red", col("Final ") == "yellow", col("Final ")); chk("on: safe range shown", T.has("safe 0-400m") and T.has("safe 1.5-6km") and T.has("Final " .. ("%.1f"):format(S.min / 1000)), S.min); chk("on: as before", math.abs(ap().ifDist - S.min) < 1, ap().ifDist)
    tap("Final -"); say("the outermost end", "NOT EVEN WITH OVERRIDE"); T.shot("short")
    for _ = 1, 20 do tap("Threshold +") end; chk("threshold above 15", ap().tch > 15, ap().tch); chk("threshold red", col("Threshold") == "red", col("Threshold")); tap("Threshold AUTO")
    for _ = 1, 20 do tap("Pattern -") end; chk("pattern below 1500", ap().patW < 1500, ap().patW); chk("pattern red", col("Pattern") == "red", col("Pattern")); tap("Pattern AUTO")
    for _ = 1, 25 do tap("Aim point +") end; chk("aim beyond 400", ap().aim > 400, ap().aim); chk("aim red", col("Aim point") == "red", col("Aim point")); tap("Aim point AUTO"); chk("aim: automatic again", col("Aim point") == "cyan", col("Aim point"))
    tap("BACK"); for _ = 1, 9 do tap("Final from -") end; chk("final from below 40", ap().fafAgl < 40, ap().fafAgl); chk("final from red", col("Final from") == "red", col("Final from"))
    for _ = 1, 12 do tap("Vapp -") end; chk("Vapp red", col("Vapp") == "red", col("Vapp")); T.shot("app"); tap("Vapp AUTO"); tap("Final from AUTO"); chk("Vapp: automatic again", col("Vapp") == "cyan", col("Vapp"))
    -- the pages for all airports
    F.cmd("bank 50"); F.cmd("bank 50"); F.cmd("vmo 300"); F.cmd("vmo 300"); for _ = 1, 2 do FR.setFly("vClb", math.floor(FR.spdLo() * 0.8)) end; tap("SPEEDS"); T.shot("speeds")
    chk("bank red", col("Bank ") == "red", col("Bank")); chk("VMO red", col("VMO") == "red", col("VMO")); chk("climb red", col("Climb") == "red", col("Climb")); chk("cruise untouched", col("Cruise") == "cyan", col("Cruise"))
    F.cmd("bank auto"); F.cmd("vmo auto"); FR.setFly("vClb", nil); chk("bank: automatic again", col("Bank ") == "cyan", col("Bank"))
    -- off: all back inside
    FR.setRisk(false); chk("off: the final stays", math.abs(ap().ifDist - S.min) < 2, ("%.0f of %.0f"):format(ap().ifDist, S.min)); chk("off: nothing red", (tap("APPROACH") or tap("TOUCHDOWN") or col("Final leg") ~= "red"), col("Final leg"))
    FR.setRisk(true); local leg = tonumber(os.getenv("LEG")) or S.min; FR.appSet(id, "ifDist", leg); FR.appSet(id, "ifDist", leg); S.leg = ap().ifDist; print(("LEG %.0f, faf %.0f, usual %.0f"):format(S.leg, ap().fafDist, S.lo))
    F.cmd("auto"); st, t0 = 1, el
  end
  if st == 1 and M.phase == "PARKED" and el > t0 + 60 then st = 2; chk("landed there", (SIDE and SIM.x > -100 and SIM.x < 2600 or not SIDE and math.abs(SIM.x) < 60) and SIM.z < -29900 and SIM.z > -32500, ("%.0f %.0f"):format(SIM.x, SIM.z)); chk("the leg stayed short", A.APP(F.AIRPORTS[S.id]).ifDist < S.lo - 500 or ga > 0, A.APP(F.AIRPORTS[S.id]).ifDist); print("GO AROUNDS " .. ga .. " " .. tostring(S.g)) end
end
function S.every(...) if st < 0 then return end; local ok, e = xpcall(step, debug.traceback, ...); if not ok then st = -1; chk("no error", false, e) end end
function S.report(F, SIM) chk("came to the end", st == 2, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return T.report(F, SIM) end
return S
