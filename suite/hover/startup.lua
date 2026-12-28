-- Protopilot hover: starts the flight core and the screen. Other programs on this computer can use HOVER.cmd("takeoff 10").
local dir = fs.getDir(shell.getRunningProgram())
local function at(n) return fs.exists(fs.combine(dir, n)) and "/" .. fs.combine(dir, n) or fs.exists("/hover/" .. n) and "/hover/" .. n or nil end
local core = at("hover.lua")
if not core then print("hover.lua is missing") return end
local H = dofile(core)
local lk, rd = at("hoverlink.lua"), at("pp_radio.lua") or fs.exists("/pp_radio.lua") and "/pp_radio.lua"      -- the radio: only when both files are there
if lk and rd then local ok, L = pcall(function() return dofile(lk).init(H, dofile(rd)) end); if ok then H.link = L else print("RADIO: " .. tostring(L)); sleep(2) end end
local pt = at("hoverparts.lua")      -- voice, head-up display, logbook: each only when its file is there
if pt then local fl = {}; for k, n in pairs({ voice = "pp_voice.lua", hud = "pp_hud.lua" }) do fl[k] = at(n) or fs.exists("/" .. n) and "/" .. n or nil end
  local ok, q = pcall(function() return dofile(pt).init(H, fl) end); if ok then H.parts = q else print("VOICE AND DISPLAY: " .. tostring(q)); sleep(2) end end
local ui = at("hoverui.lua")
if ui then
  local ok, U = pcall(dofile, ui)
  if ok and type(U) == "table" then H.run(function() U.run(H) end) return end
  print("SCREEN: " .. tostring(U)); sleep(2)
end
term.clear(); term.setCursorPos(1, 1)
print("Protopilot hover. No screen program: type takeoff 10, goto x z y, land, hold")
H.run(function() while true do write("> "); local s = read(); H.touchT = os.epoch("utc") / 1000; local e = H.cmd(s); print(e or "ok") end end,
  function() local last; while true do if H.M.msg ~= last then last = H.M.msg; print(tostring(last)) end sleep(0.5) end end)
