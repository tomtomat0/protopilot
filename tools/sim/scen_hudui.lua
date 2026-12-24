-- the pages VOICE and HUD on the Easy screens: every button is tapped. PP=voice,hud   (screens: SHOW=1)
os.setlocale("C"); local S = dofile("tools/sim/scen_hud.lua"); S.duration = 12; local out, fail = {}, {}
local rep0 = S.report
S.events = S.events or {}; S.events[#S.events + 1] = { t = 6, fn = function(F)
  local MC = dofile(os.getenv("MCDU")); MC.init(F); MC.setEasy(true); MC.dump()
  local function shot(n) out[#out + 1] = "== " .. n; for _, l in ipairs(MC.dump()) do out[#out + 1] = "|" .. tostring(l) end end
  local function has(n, s) local d = table.concat(MC.dump(), "\n"):gsub("%z", " "); if not d:find(s, 1, true) then fail[#fail + 1] = n .. " (no " .. s .. ")" end end
  local function tap(n, s) local r = MC.easyTap(n); local t = table.concat(MC.dump(), "\n"); if not r then fail[#fail + 1] = "no button " .. n end; if s then has(n, s) end end
  local function go(id) MC.EZ.scr = "x_" .. id; MC.dump() end
  local E = MC.EZ; out[#out + 1] = "EZ " .. tostring(E)
  for _, a in ipairs({ "MORE", "ADD-ONS" }) do MC.easyTap(a); MC.dump() end; shot("add-ons")
  tap("VOICE", "COCKPIT VOICE"); shot("voice"); tap("HEIGHTS"); tap("TAKEOFF"); tap("WARNINGS"); tap("AUTOPILOT"); tap("+", "VOLUME 4"); tap("-", "VOLUME 3"); tap("ON", "OFF"); tap("OFF", "ON"); tap("TEST"); shot("voice2")
  local d = SIM.disk["/voice.txt"]; out[#out + 1] = tostring(d); for _, k in ipairs({ "hgt", "to", "warn", "sys" }) do if not tostring(d):find(k .. "%s*=%s*false") then fail[#fail + 1] = k .. " not saved as off" end end
  tap("BACK"); tap("HUD", "HEAD-UP DISPLAY"); shot("hud"); tap("AUTO", "MINIMAL"); tap("MINIMAL", "NORMAL"); tap("NORMAL", "LANDING"); tap("LANDING", "AUTO"); tap("EDGE SHADOW", "EDGE OUTLINE"); tap("EDGE OUTLINE", "EDGE NONE"); tap("EDGE NONE", "EDGE SHADOW"); tap("GLASSES ON", "OFF"); tap("OFF", "GLASSES ON"); tap("MONITOR_7", "NONE"); tap("NONE", "MONITOR_7"); shot("hud2"); tap("BACK")
end }
function S.report() if os.getenv("SHOW") then print(table.concat(out, "\n")) end; print("HUDUI " .. (#fail == 0 and "PASS" or "FAIL " .. table.concat(fail, "; "))); return "" end
return S
