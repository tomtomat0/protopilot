-- shared: the screens (a new one after every restart), and what is said on them
local T = { log = {} }
local MC, forF
function T.mc() if forF ~= _G.FMS then forF = _G.FMS; MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS); if MC.setEasy then MC.setEasy(true) end end return MC end
function T.rows() local r = {}; for i, l in ipairs(T.mc().dump()) do r[i] = (l:sub(1, 51):gsub("[\128-\255]", "#"):gsub("%c", "~")) end return r end
function T.shot(h) print("-- " .. h); for _, l in ipairs(T.rows()) do print("|" .. l .. "|") end end
function T.tap(l) T.mc().dump(); local ok = T.mc().easyTap(l); if not ok then print("NO BUTTON " .. l .. " among " .. table.concat(T.mc().easyButtons(), "|")) end; T.mc().dump(); return ok end
function T.click(x, y) T.mc().dump(); T.mc().easyClick(x, y); T.mc().dump() end
function T.has(s) return table.concat(T.mc().dump(), "\n"):find(s, 1, true) ~= nil end
function T.toast() return tostring(T.mc().easyState().toast) end
return T
