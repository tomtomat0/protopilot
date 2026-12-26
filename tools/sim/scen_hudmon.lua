-- the add-on "hud" on real monitors of the simulator (PP=hud): it gets the one it is given, the flight computer keeps the others and gets it back afterwards
local S = { t0 = 1000, duration = 74, events = {}, screens = { mon = { left = { 1, 1 }, right = { 2, 2 }, top = { 3, 2 } } } }
local bad, F0 = {}, nil; local function chk(n, ok, x) if not ok then bad[#bad + 1] = n .. " (" .. tostring(x) .. ")" end; if os.getenv("SHOW") then print((ok and "ok   " or "FAIL ") .. n) end end
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
local function txt(n) local o = SIM.ui.at[n]; return o and table.concat(o.T, "\n") or "" end
local function pfd(n) return txt(n):find("MAN THR", 1, true) and txt(n):find("GS", 1, true) ~= nil end
local names = function(F) local l = {}; for _, r in ipairs(F.api.FR.mons) do l[#l + 1] = r.nm end; return table.concat(l, " ") end
ev(0.5, function(F) F.cmd("rwy ends HOME 0 600 0 -2400 63") end)
local before
ev(14, function(F) before = txt("right"); local m = F.api.FR.ao.mods.hud; chk("free monitors: left right, not the touch display", table.concat(m.monitors(), " ") == "left right", table.concat(m.monitors(), " ")); chk("the flight computer draws on right", names(F):find("right"), names(F)); F.cmd("hud monitor right") end)
ev(22, function(F) chk("primary flight display on right", pfd("right"), txt("right"):sub(1, 80)); chk("the flight computer let go of it", not names(F):find("right"), names(F)); chk("touch display and left stay", names(F):find("top") and names(F):find("left"), names(F)); chk("letters small enough", SIM.ui.at.right.w >= 34, SIM.ui.at.right.w)
  if os.getenv("SHOW") then print((txt("right"):gsub("[\128-\255]", "#"):gsub("[^%g \n]", "~"))) end
  SIM.ui.detach("right") end)
ev(36, function(F) chk("monitor broken: status", F.api.FR.ao.mods.hud.status() == "NO GLASSES", F.api.FR.ao.mods.hud.status()); SIM.ui.attach("right", SIM.ui.monitor(3, 3)) end)
ev(44, function(F) chk("a new, larger one in its place", pfd("right"), txt("right"):sub(1, 80)); F.cmd("screen right left 0.75"); chk("known to the page MONITORS", F.api.FR.mg and F.api.FR.mg.right, F.M.msg) end)
ev(52, function(F) local o = SIM.ui.at.right; local n = math.ceil((0.75 - 0.15625) / (o.scale * 0.09375) - 0.02); local out = 0; for y = 1, o.h do if o.T[y]:sub(1, n):find("%S") or o.B[y]:sub(1, n):find("[^f]") then out = out + 1 end end
  chk("keeps out of the covered part", out == 0 and pfd("right"), out); if os.getenv("SHOW") then print((txt("right"):gsub("[\128-\255]", "#"):gsub("[^%g \n]", "~"))) end; F.cmd("screen right all"); F.cmd("hud monitor off") end)
ev(68, function(F) chk("given back to the flight computer", names(F):find("right") and not pfd("right"), names(F)) ; chk("no error", (F.api.FR.ao.bad.hud or 0) == 0, F.api.FR.ao.bad.hud) end)
function S.report() print("HUDMON " .. (#bad == 0 and "PASS" or "FAIL " .. table.concat(bad, "; "))); return "" end
return S
