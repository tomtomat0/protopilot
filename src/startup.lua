-- Protopilot: starts the autopilot; the first time on an aircraft it starts the setup by itself
if not fs.exists("/aircraft.txt") then
  if fs.exists("/setup.run") then shell.run("/setup.lua", "off") end      -- the setup was cut off: engines and flaps to zero first
  if fs.exists("/aircraft.txt.tmp") and not fs.exists("/aircraft.txt") then fs.move("/aircraft.txt.tmp", "/aircraft.txt"); os.reboot() end
  shell.run("/setup.lua")      -- it shows what is still missing, asks its questions and restarts the computer when it is done
  if not fs.exists("/aircraft.txt") then print("The setup is not finished."); print("Type  setup  to go on, or hold Ctrl+R."); return end
  os.reboot()
end
local function toCheck()      -- a file from the import program: nobody has seen these flaps move yet
  local ok, t = pcall(function() local f = fs.open("/aircraft.txt", "r"); local s = f.readAll(); f.close(); return textutils.unserialize(s) end)
  return ok and type(t) == "table" and t.check == true
end
if toCheck() then
  if fs.exists("/setup.run") then shell.run("/setup.lua", "off") end
  shell.run("/setup.lua", "check")
  if toCheck() then print("The flaps are not checked yet."); print("Type  setup check  to go on, or hold Ctrl+R."); return end
  os.reboot()
end
shell.run("/fms.lua")
