dofile("tools/sim/lib_air.lua")
-- the terrain line on the screens: two taps on the Easy screen, - and +, typed in, PRO, the commands (old ones too), saved; the caution BELOW MSA when an altitude below it is selected in flight
local S = { t0 = 1000, duration = 200, events = {} }; local out, bad, MC = {}, {}, nil
local function chk(n, ok, x) if not ok then bad[#bad + 1] = n .. " (" .. tostring(x) .. ")" end end
local function shot(F, n) out[#out + 1] = "== " .. n .. " | " .. tostring(F.M.msg); local t = {}; for _, l in ipairs(MC.dump(true)) do t[#t + 1] = tostring(l) end; local a = table.concat(t, "\n"); out[#out + 1] = a; if a:find("rror") then bad[#bad + 1] = n .. ": error on the page" end return a end
function S.init(SIM) SIM.y = 68.86; SIM.psi = 180; SIM.th = 0.5; SIM.onGround = true end
S.events[1] = { t = 0.5, fn = function(F) local FR = F.api.FR
  MC = dofile(os.getenv("MCDU")); MC.init(F); MC.setEasy(true); MC.dump(); F.FUEL.hydOk = true
  F.cmd("rwy ends A 0 0 0 3000 63"); F.cmd("rwy ends B 0 60000 0 63000 63"); F.cmd("dest B/18"); F.cmd("crz 150"); if os.getenv("CURVE") then F.cmd("air use SERVER") end
  for _, r in pairs(F.AIRPORTS) do r.clr = true end
  local a = shot(F, "start"); chk("start asks", a:find("How high is the land") and MC.easyTap("TERRAIN LINE"), a:sub(1, 20)); a = shot(F, "from the start page"); chk("page", a:find("350") and a:find("256"))
  MC.easyTap("BACK"); MC.ezReset(); MC.dump()
  MC.easyTap("PERF"); MC.dump(); MC.easyTap("VERTICAL"); a = shot(F, "vertical, not set")
  MC.easyTap("TERRAIN LINE"); shot(F, "the presets"); MC.easyTap("LINE 350"); a = shot(F, "350 taken")
  chk("two taps", FR.terr.top == 350 and not FR.terr.auto, FR.terr.top); chk("back on VERTICAL with the MSA", a:find("MSA Y 390") and a:find("Terrain line") and a:find("Y 350"))
  chk("low cruise is shown to fly at MSA", FR.autoCrz(60000) >= 390)
  MC.easyClick(24, 15); chk("+10", FR.terr.top == 360, FR.terr.top); MC.dump(); MC.easyClick(15, 15); chk("-10", FR.terr.top == 350, FR.terr.top)
  MC.dump(); MC.easyTap("TERRAIN LINE"); MC.dump(); MC.easyClick(15, 13); MC.dump(); for c in ("333"):gmatch(".") do MC.char(c) end; MC.dump(); MC.easyClick(22, 13); a = shot(F, "typed 333"); chk("typed", FR.terr.top == 333, FR.terr.top)
  local t = textutils.unserialize((function() local f = fs.open("/terrain.txt", "r"); local s = f.readAll(); f.close(); return s end)()); chk("saved", t and t.top == 333 and t.kind == "mountains", t and t.top)
  F.cmd("land hills"); chk("land hills", FR.terr.top == 163 and FR.terr.auto, FR.terr.top); F.cmd("land mountains"); chk("land mountains", FR.terr.top == 319, FR.terr.top); F.cmd("land flat"); chk("land flat", FR.terr.top == nil and FR.msa() == nil)
  F.cmd("terrain 120"); chk("terrain 120", FR.terr.top == 120 and FR.terr.kind == "hills", FR.terr.kind); F.cmd("terrain off"); chk("terrain off", FR.terr.top == nil and FR.terr.kind == "flat")
  F.cmd("terrain line 350"); chk("terrain line 350", FR.terr.top == 350); F.cmd("crz 120"); chk("low cruise said", tostring(F.M.msg):find("BELOW MSA 390"), F.M.msg)
  F.cmd("terrain 700"); chk("too high for the air is said", tostring(F.M.msg):find("TOO HIGH FOR THIS AIR"), F.M.msg); F.cmd("auto"); chk("and before the takeoff", F.M.phase == "PARKED" and tostring(F.M.msg):find("TOO HIGH FOR THIS AIR"), F.M.msg)
  MC.setEasy(false); MC.key("PERF"); MC.type("350"); MC.lsk("L", 6); a = shot(F, "PRO"); chk("PRO", FR.terr.top == 350 and a:find("TERRAIN LINE") and a:find("MSA390"), FR.terr.top); MC.setEasy(true); MC.ezReset() end }
S.events[2] = { t = 1.5, fn = function(F) F.cmd("auto") end }; S.events[3] = { t = 2, fn = function(F) if F.M.phase == "PARKED" then F.cmd("auto") end end }
S.events[4] = { t = 90, fn = function(F) local a = shot(F, "en route"); chk("no caution above it", not a:find("BELOW MSA"), F.S.y); F.cmd("ap alt 250"); chk("selected: said", tostring(F.M.msg):find("^BELOW MSA 390"), F.M.msg); chk("not refused", F.M.vert == "ALT" and F.M.altSel == 250) end }
S.events[5] = { t = 160, fn = function(F) S.y = F.S.y; chk("it flies there", math.abs(F.S.y - 250) < 25, F.S.y); local a = shot(F, "low by hand"); chk("caution (Easy)", a:find("BELOW MSA 390")); MC.setEasy(false); a = shot(F, "low by hand, PRO"); chk("caution (PRO)", a:find("BELOW MSA")); F.cmd("vnav") end }
S.events[6] = { t = 199, fn = function(F) chk("VNAV brings it back above", F.S.y >= 390, F.S.y) end }
function S.report() if os.getenv("SHOW") then print(table.concat(out, "\n")) end; print("MSAUI " .. (#bad == 0 and #out >= 8 and "GOOD" or "BAD " .. table.concat(bad, "; "))); return "END" end
return S
