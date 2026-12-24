-- Protopilot ground: starts the tower on a computer and the remote on a pocket computer. Drag all files of this folder onto the computer and hold Ctrl+R;
-- or put them on a floppy disk: a computer with that disk in a drive next to it installs them by itself when it starts.
local here = fs.getDir(shell.getRunningProgram())
if fs.exists("/fms.lua") then print("This computer flies an aircraft. Tower and remote need a computer of their own."); if here ~= "" and fs.exists("/startup.lua") then shell.run("/startup.lua") end; return end
local prog = pocket and "remote.lua" or "tower.lua"
if here ~= "" then
  for _, f in ipairs({ "pp_radio.lua", "pp_ground.lua", "tower.lua", "remote.lua" }) do local s = fs.combine(here, f)
    if fs.exists(s) then if fs.exists("/" .. f) then fs.delete("/" .. f) end; fs.copy(s, "/" .. f) end end      -- (startup.lua is written by the program itself, unless there is another one)
end
if not fs.exists("/" .. prog) then print(prog .. " is missing: copy all files of the folder."); return end
shell.run("/" .. prog)
