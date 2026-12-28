-- the airport it stands at as a destination: listed first, a round trip by taps. KIND=along (nose along the runway), across (not lined up: only the pages), pad (a Harrier-like VTOL)
local T = dofile(os.getenv("SIMDIR") .. "/lib_taps.lua"); local tap, chk, look = T.tap, T.chk, T.shot
local KIND = os.getenv("KIND") or "along"; local S = { t0 = 1000, duration = 900, events = {} }; local st, t0 = 0, 0
function S.init(SIM) SIM.y = KIND == "pad" and P.gearY or 68.86; SIM.th = KIND == "pad" and 0 or 0.5; SIM.psi = KIND == "across" and 135 or 45; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local function nx(el) st = st + 1; t0 = el end
local function row(n) local D = T.mc().dump(); for i, l in ipairs(D) do if i > 3 and l:sub(1, 26):find(n, 1, true) then return i, l, D[i + 1] end end end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; local M, FR, PLAN = F.M, F.api.FR, F.PLAN; if KIND == "pad" and not FR.vt then return end
  if st == 0 and el > 3 then
    T.mc().setEasy(true); for k in pairs(F.AIRPORTS) do F.AIRPORTS[k] = nil end; F.cmd("wp clr"); PLAN.dest = nil; FR.terr.kind = FR.terr.kind or "flat"
    if KIND == "pad" then F.cmd("pad OAKEN 0 0 63"); F.cmd("pad BASE 4700 0 63") else F.cmd("rwy ends OAKEN 0 0 2546 -2546 63"); F.cmd("rwy ends BASE 4700 0 4700 -3600 63") end
    tap("FLY"); look("list"); local a, l, l2 = row("OAKEN"); local b = row("BASE")
    chk("the airport here is listed first", a and b and a < b, l); chk("it says what it is", l and l:find("here") and l2:find("round trip"), l2)
    tap("RWY OAKEN"); look("its runways"); tap("RUNWAY " .. (KIND == "pad" and "P1" or "05")); chk("one runway chosen", PLAN.dest and FR.aptOf(PLAN.dest) == "OAKEN" and T.has("ROUND TRIP, BACK TO"), T.toast()); PLAN.dest = nil; T.mc().dump()
    local function set(n) tap("FLY"); chk(n, PLAN.dest and FR.aptOf(PLAN.dest) == "OAKEN" and T.has("ROUND TRIP, BACK TO"), T.toast()); PLAN.dest = nil; T.mc().dump() end
    tap("AIRPORTS"); look("AIRPORTS"); local y = row("OAKEN"); T.click(5, y); set("from the page AIRPORTS")
    tap("MAP"); local at; for i, l in ipairs(T.mc().dump()) do if i > 2 and i < 16 then local p = l:find("OAKEN", 1, true); if p then at = at or { p, i } end end end
    chk("on the map", at); if at then T.click(at[1] + 1, at[2]); look("MAP"); tap("ROUND TRIP"); set("from the map") end
    F.cmd("wp add MID 3000 3000"); tap("FLY"); look("trip to a place"); tap("PICK RUNWAY"); tap("FLY TO OAKEN"); chk("there and back: the place stays", #PLAN.wps == 1 and PLAN.dest and FR.aptOf(PLAN.dest) == "OAKEN", #PLAN.wps); F.cmd("wp clr"); PLAN.dest = nil; T.mc().dump()
    tap("FLY"); tap("FLY TO BASE"); chk("BASE is an ordinary trip", PLAN.dest and FR.aptOf(PLAN.dest) == "BASE" and T.has("READY TO FLY TO"), PLAN.dest); PLAN.dest = nil; T.mc().dump()
    tap("FLY TO OAKEN"); look("ready"); chk("round trip is set", PLAN.dest and FR.aptOf(PLAN.dest) == "OAKEN" and T.has("ROUND TRIP, BACK TO"), T.toast()); chk("the direction it looks", KIND == "across" or PLAN.dest == (KIND == "pad" and "OAKEN/P1" or "OAKEN/05"), PLAN.dest)
    if KIND == "across" then chk("says that it is not lined up", T.has("NOT ON A RUNWAY")); st = 99
      for k in pairs(F.AIRPORTS) do if FR.aptOf(k) == "BASE" then F.AIRPORTS[k] = nil end end; PLAN.dest = nil; T.mc().dump(); look("only one"); tap("ROUND TRIP FROM HERE"); chk("also with one airport", PLAN.dest and FR.aptOf(PLAN.dest) == "OAKEN", T.toast()) else nx(el) end
  elseif st == 1 and el > t0 + 2 then tap("\16 TAKE OFF"); tap("TAP AGAIN"); nx(el)
  elseif st == 2 and el > t0 + 40 then chk("it flies", M.phase == "AIR" or KIND == "pad", M.phase .. " " .. tostring(M.msg)); nx(el)
  elseif st == 3 and M.phase == "PARKED" and el > t0 + 20 then look("back"); local d = math.sqrt(SIM.x ^ 2 + SIM.z ^ 2); chk("back at OAKEN", d < (KIND == "pad" and 4 or 3700), ("%.0f m after %.0f s"):format(d, el)); S.back = true; tap("FLY"); st = 99 end
end
function S.report(F, SIM) if KIND ~= "across" and not S.back then T.chk("came back", false, F and F.M.phase .. " " .. tostring(F.M.msg) .. " step " .. st) end; return T.report(F, SIM) end
return S
