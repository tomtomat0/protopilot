-- air curves: Sable formula vs real-world samples, presets (DEFAULT / SERVER / imported files), selection, delete, screens
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = 3
local out = {}
local function ck(name, ok, info) out[#out + 1] = (ok and "PASS " or "FAIL ") .. name .. (info and ("  [" .. tostring(info) .. "]") or "") end
local MOON = [[{ "dimension": "minecraft:overworld", "priority": 5, "universal_drag": 0.05, "base_gravity": [0.0, -4.0, 0.0], "base_pressure": 1.0,
  "pressure_function": [ { "altitude": 63.0, "value": 1.0, "slope": -0.008 }, { "altitude": 163.0, "value": 0.3, "slope": -0.004 }, { "altitude": 200.0, "value": 0.0, "slope": -0.01 } ],
  "magnetic_north": [0.0, 0.0, 0.0] }]]
local WIKI = [[{ "dimension": "minecraft:overworld", "priority": 0, "universal_drag": 0.09, "base_gravity": [0.0, -11.0, 0.0], "base_pressure": 1.0,
  "pressure_function": [ { "altitude": -38.366277, "value": 1.5, "slope": -0.006 }, { "altitude": 63.0, "value": 1.0, "slope": -0.004 },
    { "altitude": 263.0, "value": 0.449329, "slope": -0.001797 }, { "altitude": 280.0, "value": 0.419786, "slope": -0.001679 },
    { "altitude": 320.0, "value": 0.0, "slope": -0.020989 } ], "magnetic_north": [0.0, 0.0, 0.0] }]]
S.events[#S.events + 1] = { t = 0.5, fn = function(F)
  local A, AIR = F.api, F.api.AIR
  local pts = textutils.unserializeJSON(WIKI).pressure_function
  local real = { [-38] = 1.498, [63] = 1.000, [163] = 0.670, [263] = 0.449, [280] = 0.420, [300] = 0.306, [320] = 0.000, [-60] = 1.5, [400] = 0 }
  local worst = 0
  for y, v in pairs(real) do worst = math.max(worst, math.abs(A.airCurve(pts, y) - v)) end
  ck("formula matches 9 samples from the real world", worst < 0.002, ("worst %.4f"):format(worst))
  ck("mod default is selected at first start", AIR.sel == "DEFAULT" and AIR.ceil == 231, AIR.sel .. " top " .. tostring(AIR.ceil))
  ck("default fits the server's curve and the measured air", AIR.match == true and AIR.diffSrv < 0.001 and AIR.diff < 0.02 and AIR.srvIsDefault == true,
    ("srv %.4f meas %.4f"):format(AIR.diffSrv, AIR.diff))
  -- import the wiki file (dropped file name with odd characters) -> preset, selected
  local n = A.airImport("My Wiki-curve.JSON", WIKI); local m = A.airUse(n)
  ck("import names the preset after the file", n == "MYWIKI-CUR", tostring(n))
  ck("imported wiki curve is in use and fits", AIR.sel == n and AIR.match == true and AIR.ceil == 231, m)
  -- a different curve: selectable, top height follows it, flagged as not fitting this world
  local n2 = A.airImport("moon.json", MOON); m = A.airUse(n2)
  ck("other curve sets its own top height and is flagged", AIR.sel == "MOON" and AIR.ceil and AIR.ceil < 150 and AIR.match == false and m:find("DIFFERS"), m)
  ck("not a pressure file is refused", A.airImport("x.json", '{"hello": 1}') == nil and A.airImport("y.json", "garbage") == nil)
  local L = A.airList(); local names = {}
  for _, e in ipairs(L) do names[#names + 1] = e.name .. (e.sel and "*" or "") .. ":" .. tostring(e.top) .. ":" .. (e.diff and ("%.3f"):format(e.diff) or "?") end
  ck("list has DEFAULT, SERVER and both files", #L == 5 and L[1].name == "DEFAULT" and L[2].name == "SERVER" and L[3].name == "MEASURED", table.concat(names, " "))
  -- the screens
  local MC = dofile(os.getenv("MCDU")); MC.init(F); MC.setEasy(true); MC.dump(); MC.easyTap("PLANE")
  local scr = table.concat(MC.dump(), "\n")
  ck("PLANE tab shows the preset and the warning", (scr:find("Air differs!", 1, true) and scr:find("MOON", 1, true)) ~= nil)
  MC.easyTap("AIR CURVES"); scr = table.concat(MC.dump(), "\n"); out[#out + 1] = scr
  ck("preset screen lists them", scr:find("DEFAULT", 1, true) and scr:find("SERVER", 1, true) and scr:find("MOON", 1, true) and scr:find("IN USE", 1, true) ~= nil)
  -- the server runs its own curve: SERVER preset follows it, DEFAULT is flagged
  SIM.srvPts = textutils.unserializeJSON(MOON).pressure_function
  SIM.worldP = function(y) return A.airCurve(SIM.srvPts, y) end
  A.airLoad()                      -- the world changed under the test: measure again (kept for a minute otherwise)
  m = A.airUse("DEFAULT")
  ck("server with its own curve: default is flagged", AIR.match == false and AIR.srvIsDefault == false, m)
  m = A.airUse("SERVER")
  ck("SERVER preset reads the server's curve", AIR.sel == "SERVER" and AIR.match == true and AIR.ceil < 150 and (AIR.srvMeas or 1) < 0.001, m)
  m = A.airUse("DEFAULT"); ck("the selected curve is obeyed even when the world has less air", AIR.ceil == 231 and AIR.match == false, m)
  m = A.airUse("MEASURED"); ck("MEASURED follows the air at the plane", AIR.sel == "MEASURED" and AIR.ceil < 150 and AIR.match == true, m)
  -- delete the preset in use -> back to default; selection survives a restart file
  A.airUse("MOON"); m = A.airDelete("MOON")
  ck("deleting the preset in use falls back to DEFAULT", AIR.sel == "DEFAULT" and not fs.exists("/air/MOON.json"), m)
  F.cmd("air use " .. n); local f = fs.open("/air/selected.txt", "r"); local sel = f.readAll(); f.close()
  ck("selection is remembered", sel == n and AIR.sel == n, sel)
  F.cmd("air use NOPE"); ck("unknown preset -> default with a message", AIR.sel == "DEFAULT" and AIR.err ~= nil, tostring(AIR.err))
  F.cmd("air import /air/" .. n .. ".json COPY2"); ck("import by command", AIR.sel == "COPY2", F.M.msg)
end }
function S.report() return table.concat(out, "\n") end
return S
