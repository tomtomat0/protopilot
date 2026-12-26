-- the two example programs of the manual (MCDU-GUIDE.md, chapter 15), word for word (EARS=1)
local S = { t0 = 1000, duration = 30, events = {} }; local bad = {}; local src = io.open("MCDU-GUIDE.md"):read("a"); local L = {}
local at = src:find("### Fuel: let a program tell it", 1, true); for c in src:sub(at, src:find("\n### ", at + 9, true)):gmatch("```lua\n(.-)```") do L[#L + 1] = c end
local function chk(n, ok, x) if not ok then bad[#bad + 1] = n .. " (" .. tostring(x) .. ")" end end
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; os.getComputerID = function() return 12 end
  local lf, pw, pc = loadfile, peripheral.wrap, peripheral.call; SIM.disk["/pp_fuel.lua"] = L[1]; loadfile = function(q, m, e) if q == "/pp_fuel.lua" then return load(SIM.disk[q], "@/pp_fuel.lua", "t", e) end return lf(q, m, e) end
  peripheral.wrap = function(n) if n == "bottom" then return { tanks = function() return { { name = "minecraft:lava", amount = 2000 } } end } end return pw(n) end
  peripheral.call = function(n, f, ...) if n == "back" then return f == "isWireless" and false end return pc and pc(n, f, ...) end end
S.events[1] = { t = 12, fn = function(F) local FR = F.api.FR; chk("example 1", FR.fuelSay() == "FUEL: 25%", FR.fuelSay()); chk("told by the file", FR.fuelW == "FILE", FR.fuelW); FR.fuelPrgOff = true end }
S.events[2] = { t = 14, fn = function(F) local m; local env = { peripheral = { wrap = function() return { transmit = function(a, b, c) m = { a, b, c } end } end }, sleep = function() error("stop", 0) end }; pcall(load(L[2], "x", "t", env))
  chk("example 2 sends", m and m[1] == 7710, m); if m then SIM.event("modem_message", "back", m[1], m[2], m[3], 3) end end }
S.events[3] = { t = 14.1, fn = function(F) chk("example 2 is heard", F.api.FR.fuelW == "WIRE" and F.api.FR.fuelSay() == "FUEL: 42 MIN", F.api.FR.fuelSay()) end }
function S.report() chk("two examples", #L == 2, #L); return "FUELMAN " .. (#bad == 0 and "PASS" or "FAIL " .. table.concat(bad, "; ")) end
return S
