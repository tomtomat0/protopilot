-- review2: air presets. The world is "thin" (its real top is far below the mod default) BEFORE the computer starts,
-- as on a server with its own dimension-physics file; /air/selected.txt is hand-edited (trailing newline) if SELNL=1.
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = 3
local THIN = { { altitude = 63.0, value = 1.0, slope = -0.008 }, { altitude = 163.0, value = 0.3, slope = -0.004 }, { altitude = 200.0, value = 0.0, slope = -0.01 } }
local THINJSON = [[{ "dimension": "minecraft:overworld", "base_pressure": 1.0, "pressure_function": [ { "altitude": 63.0, "value": 1.0, "slope": -0.008 },
  { "altitude": 163.0, "value": 0.3, "slope": -0.004 }, { "altitude": 200.0, "value": 0.0, "slope": -0.01 } ] }]]
local function herm(pts, y)
  local n = #pts
  if y <= pts[1].altitude then return pts[1].value end
  if y >= pts[n].altitude then return pts[n].value end
  for i = 1, n - 1 do local a, b = pts[i], pts[i + 1]
    if y < b.altitude then local h = b.altitude - a.altitude; local D = b.value - a.value; local t = (y - a.altitude) / h
      local c3 = (a.slope + b.slope) * h - 2 * D; local c2 = 3 * D - (2 * a.slope + b.slope) * h
      return math.max(((c3 * t + c2) * t + h * a.slope) * t + a.value, 0) end end
  return pts[n].value
end
local init0 = S.init
function S.init(SIM, P)
  init0(SIM, P)
  if os.getenv("WORLD") == "thin" then SIM.srvPts = THIN; SIM.worldP = function(y) return herm(THIN, y) end end
  if os.getenv("SELNL") then
    fs.makeDir("/air"); local f = fs.open("/air/THIN.json", "w"); f.write(THINJSON); f.close()
    f = fs.open("/air/selected.txt", "w"); f.write("THIN\n"); f.close()
  end
end
local out = {}
local function P_(s) out[#out + 1] = s end
S.events[#S.events + 1] = { t = 0.05, fn = function(F) P_("first message the pilot can see after start: " .. tostring(F.M.msg)) end }
S.events[#S.events + 1] = { t = 0.5, fn = function(F)
  local A, AIR = F.api, F.api.AIR
  P_(("after boot: sel=%s err=%s  top obeyed (CFG.ceiling)=%s  preset top=%s  server curve top=%s  measured top=%s  match=%s"):format(
    tostring(AIR.sel), tostring(AIR.err), tostring(F.CFG.ceiling), tostring(AIR.ceilSel), tostring(AIR.ceilSrv), tostring(AIR.ceilWorld), tostring(AIR.match)))
  local f = fs.open("/air/selected.txt", "r"); P_("selected.txt now: [" .. (f and f.readAll() or "nil") .. "]"); if f then f.close() end
  if not A.airList then return end            -- v11: no presets
  -- odd files
  local function try(name, txt) local ok, n, e = pcall(A.airImport, name, txt); P_(("import %-14s -> %s %s %s"):format(name, tostring(ok), tostring(n), tostring(e))); return ok and n end
  try("eq.json", '{"pressure_function":[{"altitude":63,"value":1,"slope":0},{"altitude":63,"value":0.9,"slope":0},{"altitude":200,"value":0,"slope":0}]}')
  local ok, m = pcall(A.airUse, "EQ"); P_("use EQ -> " .. tostring(ok) .. " " .. tostring(m))
  try("one.json", '{"pressure_function":[{"altitude":63,"value":1}]}'); ok, m = pcall(A.airUse, "ONE"); P_("use ONE (a single point) -> " .. tostring(m) .. "  CFG.ceiling=" .. tostring(F.CFG.ceiling))
  try("nopts.json", '{"pressure_function":[{"altitude":63}]}')
  try("nums.json", '{"pressure_function":[1,2,3]}')
  try("zero.json", '{"dimension":"x","base_pressure":0}'); ok, m = pcall(A.airUse, "ZERO"); P_("use ZERO (pressure 0 everywhere) -> " .. tostring(m) .. "  CFG.ceiling=" .. tostring(F.CFG.ceiling))
  try("default.json", THINJSON); try("selected.json", THINJSON); try("my other file.json", THINJSON)
  local names = {}; for _, e in ipairs(A.airList()) do names[#names + 1] = e.name end; P_("presets now: " .. table.concat(names, " "))
  -- server curve unreadable
  local raw = aerodynamics.getRaw; aerodynamics.getRaw = function() error("no") end
  local okL, L = pcall(A.airList); P_("airList with the server curve unreadable -> " .. tostring(okL) .. (okL and (" SERVER.err=" .. tostring(L[2].err)) or (" " .. tostring(L))))
  A.airUse("SERVER"); P_("use SERVER while unreadable -> sel=" .. AIR.sel .. " err=" .. tostring(AIR.err)); f = fs.open("/air/selected.txt", "r"); P_("  selected.txt now: [" .. f.readAll() .. "]"); f.close()
  local MC = dofile(os.getenv("MCDU")); MC.init(F); MC.setEasy(true); MC.dump(); MC.easyTap("PLANE"); MC.dump(); MC.easyTap("AIR CURVES")
  local scr = MC.dump(); P_("AIR CURVES screen, server unreadable (| marks column 26, the map starts at 27):")
  for y = 3, 6 do P_("  " .. scr[y]:sub(1, 25) .. "|" .. scr[y]:sub(26, 40)) end
  aerodynamics.getRaw = raw
  A.airImport("MYWIKI-CUR.json", (os.getenv("WORLD") == "thin") and '{"dimension":"x"}' or THINJSON); A.airUse("MYWIKI-CUR"); MC.ezReset(); MC.dump(); MC.easyTap("PLANE"); scr = MC.dump()
  P_("PLANE tab row 13 with a 10-letter preset that differs:"); P_("  " .. scr[13]:sub(1, 25) .. "|" .. scr[13]:sub(26, 40))
end }
function S.report() return "REVIEW2 air\n" .. table.concat(out, "\n") end
return S
