dofile("tools/sim/lib_air.lua")
-- the extended limits on the Easy screens: switch on (two taps), glideslope past 10 degrees, back, off again
local S = { t0 = 1000, duration = 6, events = {} }; local out = {}
function S.init(SIM) SIM.y = 68.86; SIM.psi = 180; SIM.th = 0.5; SIM.onGround = true end
S.events[1] = { t = 2, fn = function(F)
  local MC = dofile(os.getenv("MCDU")); MC.init(F); MC.setEasy(true); MC.dump()
  F.FUEL.hydOk = true; F.cmd("rwy ends A 0 0 0 3000 63"); F.cmd("rwy ends B 0 20000 0 23000 63"); F.cmd("land mountains"); F.cmd("dest B/18"); if os.getenv("CURVE") then F.cmd("air use SERVER") end
  local function P(s) out[#out + 1] = s end
  local function shot(n) P("== " .. n .. " | " .. tostring(F.M.msg)); for _, l in ipairs(MC.dump()) do P("|" .. tostring(l)) end end
  local function tap(n) local r = MC.easyTap(n); P("TAP " .. n .. " -> " .. tostring(r) .. " | " .. tostring(F.M.msg)); MC.dump() end
  tap("PERF"); tap("VERTICAL"); shot("vertical"); tap("LIMITS"); shot("armed"); tap("LIMITS"); shot("on"); P("ext=" .. tostring(F.api.FR.set.ext))
  tap("APPROACH"); shot("approach"); for _ = 1, 22 do MC.easyTap("+.5"); MC.dump(); local A = F.api.APP(F.AIRPORTS["B/18"]); P(("  gs %.1f sd %s stp %s no %s faf %.0f need %d | %s"):format(A.gs, tostring(A.sd), tostring(A.stp and A.stp.g), tostring(A.stNo), A.fafAlt, A.need, tostring(F.M.msg))) end
  shot("steepest"); for _ = 1, 6 do MC.easyTap("-.5"); MC.dump(); local A = F.api.APP(F.AIRPORTS["B/18"]); P(("  back gs %.1f sd %s"):format(A.gs, tostring(A.sd))) end
  F.cmd("limits normal"); local A = F.api.APP(F.AIRPORTS["B/18"]); P(("off: %s gs %.1f stp %s"):format(tostring(F.M.msg), A.gs, tostring(A.stp)))
end }
function S.report() local a = table.concat(out, "\n"); if os.getenv("SHOW") then print(a) end
  print("EXTUI " .. ((a:find("ext=true") and a:find("sd 20 stp [12][09]") and a:find("sd 30 stp 30") and a:find("sd 35 stp 3[2-9]") and a:find("sd nil") and a:find("off: NORMAL LIMITS gs %d+%.%d stp nil") and not a:find("rror")) and "GOOD" or "BAD")); return "END" end
return S
