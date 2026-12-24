dofile("tools/sim/lib_air.lua")
-- "Fastest at" on PERF > VERTICAL: shown, one tap takes it, then it says so; PRO shows it as OPT
local S = { t0 = 1000, duration = 6, events = {} }; local out = {}
function S.init(SIM) SIM.y = 68.86; SIM.psi = 180; SIM.th = 0.5; SIM.onGround = true end
S.events[1] = { t = 2, fn = function(F)
  local MC = dofile(os.getenv("MCDU")); MC.init(F); MC.setEasy(true); MC.dump()
  F.FUEL.hydOk = true; F.cmd("rwy ends A 0 0 0 3000 63"); F.cmd("rwy ends B 0 60000 0 63000 63"); F.cmd("land " .. (os.getenv("LAND") or "flat")); F.cmd("dest B/18"); F.cmd("crz 150"); F.cmd("fastcrz off"); if os.getenv("CURVE") then F.cmd("air use SERVER") end
  local function shot(n) out[#out + 1] = "== " .. n .. " | " .. tostring(F.M.msg); for _, l in ipairs(MC.dump()) do out[#out + 1] = "|" .. tostring(l) end end
  MC.easyTap("PERF"); MC.dump(); MC.easyTap("VERTICAL"); shot("vertical"); MC.easyTap("FASTEST"); shot("taken")
  out[#out + 1] = ("crz=%s fast=%s"):format(tostring(F.PLAN.crz), tostring(F.api.FR.set.fast))
  MC.setEasy(false); F.cmd("crz 150"); MC.key("PROG"); shot("pro"); MC.type("OPT"); MC.lsk("L", 1); shot("pro taken"); out[#out + 1] = "pro=" .. tostring(F.PLAN.crz)
end }
function S.report() local a = table.concat(out, "\n"); if os.getenv("SHOW") then print(a) end
  local y = tonumber(a:match("crz=(%d+) fast=true")) or 0
  print("CRZUI " .. ((y >= 320 and y <= 370 and a:find("Y3%d%d 130m/s") and a:find("THIS ALT") and a:find("OPT" .. y) and a:find("pro=" .. y) and not a:find("rror")) and "GOOD" or "BAD")); return "END" end
return S
