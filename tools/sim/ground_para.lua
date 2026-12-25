-- the tower's list of airports with runways side by side: lua5.x tools/sim/ground_para.lua
colors = colors or setmetatable({}, { __index = function() return 1 end }); os.epoch = os.epoch or function() return 1e12 end; term = term or {}; peripheral = peripheral or {}
local G = dofile("suite/ground/pp_ground.lua"); local f = G.fleet(); local bad = 0
local function ck(ok, s) print((ok and "ok   " or "BAD  ") .. s); if not ok then bad = bad + 1 end end
local function names() local L = {}; for _, a in pairs(f.apts) do for k in pairs(a.rw) do L[#L + 1] = a.nm .. "/" .. k end end; table.sort(L); return table.concat(L, " ") end
local function rw(n, x, i, j) return { n = n, x1 = x, z1 = 0, x2 = x, z2 = -2000, y = 63, i = i, j = j } end
f:hear(5, "apt", { list = { rw("CITY", 0, "36", "18") } }, {}, 1); ck(names() == "CITY/18 CITY/36", "one: " .. names())
f:hear(5, "apt", { list = { rw("CITY", 0, "36L", "18R"), rw("CITY", 60, "36R", "18L") } }, {}, 2); ck(names() == "CITY/18L CITY/18R CITY/36L CITY/36R", "a second one beside it: " .. names())
f:hear(6, "apt", { list = { rw("CITY", 0, "36", "18") } }, {}, 3); ck(names() == "CITY/18L CITY/18R CITY/36L CITY/36R", "another aircraft knows only one: " .. names())
f:hear(5, "apt", { list = { rw("CITY", 0, "36C", "18C"), rw("CITY", 60, "36R", "18L"), rw("CITY", -60, "36L", "18R") } }, {}, 4); ck(names() == "CITY/18C CITY/18L CITY/18R CITY/36C CITY/36L CITY/36R", "a third on the left: " .. names())
local n = 0; for _, q in ipairs(f:offer()) do n = n + 1 end; ck(n == 3, "offers " .. n .. " runways")
f = G.fleet(); f:hear(7, "apt", { list = { rw("OLD", 0), rw("OLD", 100) } }, {}, 1); ck(#f:offer() == 2, "without names in the message: " .. names())
print(bad == 0 and "ALL PASS" or "FAIL " .. bad)
