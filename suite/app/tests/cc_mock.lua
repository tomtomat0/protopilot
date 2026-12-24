-- A few functions of ComputerCraft, on a real folder: enough to run the one-file installer.   lua5.4 cc_mock.lua FOLDER PROGRAM [free bytes]
local root, prog, free = arg[1], arg[2], tonumber(arg[3] or 1000000)
local function real(p) p = p:gsub("^/", ""); return root .. "/" .. p end
colors = { red = 1, white = 2, lime = 3 }
term = { isColor = function() return true end, setTextColor = function() end }
write = io.write
shell = { getRunningProgram = function() return prog end }
local yields = 0
os.queueEvent = function() end; os.pullEvent = function() yields = yields + 1 end; sleep = function() end
os.reboot = function() print("REBOOT yields=" .. yields); os.exit(0) end
fs = {}
function fs.exists(p) return os.rename(real(p), real(p)) and true or false end
function fs.getSize(p) local f = io.open(real(p), "rb"); local n = f:seek("end"); f:close(); return n end
function fs.isReadOnly() return false end
function fs.delete(p) os.remove(real(p)) end
function fs.getDir(p) return p:gsub("^/", ""):match("(.*)/[^/]*$") or "" end
function fs.makeDir(p) os.execute('mkdir -p "' .. real(p) .. '"') end
function fs.getFreeSpace() return free end
function fs.find(p)
  local out, h = {}, io.popen('ls -A "' .. root .. '"')
  local pat = "^" .. p:gsub("^/", ""):gsub("[%.%-]", "%%%0"):gsub("%*", ".*") .. "$"
  for l in h:lines() do if l:match(pat) then out[#out + 1] = l end end; h:close(); return out
end
function fs.open(p, m)
  local f = io.open(real(p), m); if not f then return nil end
  return { readAll = function() return f:read("a") end, write = function(s) f:write(s) end, close = function() f:close() end }
end
local f = assert(loadfile(real(prog))); f()
