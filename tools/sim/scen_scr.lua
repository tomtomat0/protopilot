-- what the screens say on a brand-new aircraft before its first flight
local S = dofile(os.getenv("SIMDIR") .. "/scen_prof.lua")
local MC; local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local out = {}
local function shot(tag) out[#out + 1] = "---- " .. tag .. "\n" .. table.concat(mc().dump(), "\n") .. "\nbuttons=[" .. table.concat(mc().easyButtons(), "|") .. "]" end
S.duration = 6
S.events[2] = { t = 3, fn = function(F)
  out[#out + 1] = "PRO first page (easy off by default):\n" .. table.concat(mc().dump(), "\n")
  mc().setEasy(true); shot("easy FLY")
  for _, tb in ipairs({ "PLANE", "FPLN", "AIRPORTS" }) do mc().easyTap(tb); shot("tab " .. tb) end
  mc().easyTap("FLY"); mc().dump(); mc().easyTap("MORE"); shot("MORE"); mc().easyTap("SYSTEMS"); shot("SYSTEMS")
end }
S.every = nil
function S.report() return table.concat(out, "\n") end
return S
