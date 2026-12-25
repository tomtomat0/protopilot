-- settings and runway-rules pages, taps only
local S = { t0 = 1000, duration = 4, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local MC; local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local log = {}
local function chk(n, ok, x) log[#log + 1] = ("%-30s %s %s"):format(n, ok and "PASS" or "FAIL", tostring(x or "")) end
local function tap(l) mc().dump(); if not mc().easyTap(l) then chk("tap " .. l, false) end end
local function click(x, y) mc().dump(); mc().easyClick(x, y) end
local function shot() print(table.concat(mc().dump(), "\n")) end
S.events[1] = { t = 0.5, fn = function(F)
  F.cmd("rwy ends HILL 0 -9000 0 -10500 63"); mc().setEasy(true)
  tap("PERF"); tap("VERTICAL")
  local c0 = F.PLAN.crz or F.CFG.crzAlt; click(24, 4); chk("cruise height +10", F.PLAN.crz == c0 + 10, F.PLAN.crz)
  click(15, 8); chk("descent angle -0.5", F.CFG.descFpa == 2.5, F.CFG.descFpa); tap("Desc. FPA AUTO"); chk("descent angle auto", F.CFG.descFpa == 3 and F.api.FR.isNormal(), F.CFG.descFpa)
  click(24, 15); click(24, 15); chk("hills up to 20 m", F.api.FR.terr.top == 83, F.api.FR.terr.top); shot()
  tap("SPEEDS"); click(24, 14); click(24, 14); chk("bank limit +2", F.CFG.maxBank == 24, F.CFG.maxBank)
  click(15, 12); chk("top speed -5", F.CFG.Vmo == 125, F.CFG.Vmo)
  tap("MAX CRUISE"); chk("fast cruise off", F.api.FR.set.fast == false); shot()
  tap("AIRPORTS"); local hit
  for _, y in ipairs({ 5, 8, 11, 14 }) do click(22, y); if mc().easyState().scr == "apt" then click(22, 5) end; local f = mc().easyForm(); if f and f.apt == "HILL" and mc().easyState().scr == "rwy" then hit = true; break end; if mc().easyState().scr == "rwy" then tap("BACK"); tap("BACK") end end
  chk("runway form found", hit); tap("RULES")
  for _ = 1, 8 do click(24, 7) end; for _ = 1, 4 do click(24, 9) end
  local id = mc().easyState().rid; local r = F.AIRPORTS[id]
  chk("hill 800 m before, 40 m high", r and r.app and r.app.obsD == 800 and r.app.obsH == 40, id); shot()
  click(3, 12); chk("no landing", r.app.noLdg == true); click(15, 12); chk("no takeoff", r.app.noTo == true)
  F.cmd("dest " .. id); chk("landing refused by rule", F.PLAN.dest ~= id, F.M.msg)
  tap("CLEAR RULES"); chk("rules: first tap only asks", r.app.obsD or r.app.noLdg); tap("TAP AGAIN"); chk("rules cleared", not (r.app.obsD or r.app.noLdg)); tap("BACK"); tap("BACK")
end }
function S.report(F) return table.concat(log, "\n") end
return S
