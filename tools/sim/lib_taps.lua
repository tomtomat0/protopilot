-- shared by the scenarios of this folder: taps only
local T = { log = {}, bad = 0 }
local MC; function T.mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
function T.chk(n, ok, x) if not ok then T.bad = T.bad + 1 end; T.log[#T.log + 1] = ("%-40s %s %s"):format(n, ok and "PASS" or "FAIL", tostring(x == nil and "" or x)) end
function T.tap(l) T.mc().dump(); if not T.mc().easyTap(l) then T.chk("tap " .. l, false, table.concat(T.mc().easyButtons(), "|")) end; T.mc().dump() end
function T.click(x, y) T.mc().dump(); T.mc().easyClick(x, y); T.mc().dump() end
function T.has(s) return table.concat(T.mc().dump(), "\n"):find(s, 1, true) ~= nil end
function T.pix(h)      -- SHOTDIR=dir: the screen with its colours, for tools/mapshot.py
  local dir = os.getenv("SHOTDIR"); if not dir then return end; local B, cx, cy, a, b = {}, 1, 1, "0", "f"; for y = 1, 19 do B[y] = {}; for x = 1, 51 do B[y][x] = "32:0:f" end end
  local function put(s, u, v) for i = 1, #s do if B[cy] and cx >= 1 and cx <= 51 then B[cy][cx] = s:byte(i) .. ":" .. (u and u:sub(i, i) or a) .. ":" .. (v and v:sub(i, i) or b) end; cx = cx + 1 end end
  T.mc().render({ setCursorPos = function(x, y) cx, cy = x, y end, write = function(s) put(tostring(s)) end, blit = function(s, u, v) put(s, u, v) end, setTextColor = function(c) a = colors.toBlit(c) end, setBackgroundColor = function(c) b = colors.toBlit(c) end, clear = function() end, setPaletteColor = function() end })
  local f = io.open(dir .. "/shot_" .. h:gsub("%W", "_"), "w"); for y = 1, 19 do f:write(table.concat(B[y], " "), "\n") end; f:close()
end
function T.shot(h) T.pix(h); print("-- " .. h); for _, l in ipairs(T.mc().dump()) do print((l:sub(1, 51):gsub("[\128-\255]", "#"):gsub("%c", "~"))) end end
function T.toast() return tostring(T.mc().easyState().toast) end
function T.report(F, SIM) if SIM.crashed then T.chk("not crashed", false) end; return table.concat(T.log, "\n") .. ("\n%s %d failed"):format(T.bad == 0 and "ALL PASS" or "SOME FAIL", T.bad) end
return T
