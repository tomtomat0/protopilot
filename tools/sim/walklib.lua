-- looks at the Easy screen like a player: shots with colours checked, four left halves side by side
-- the harness gives every colour the same number: the real ones, before the screen program is loaded
local i = 0; for _, n in ipairs({ 'white', 'orange', 'magenta', 'lightBlue', 'yellow', 'lime', 'pink', 'gray', 'lightGray', 'cyan', 'purple', 'blue', 'brown', 'green', 'red', 'black' }) do colors[n] = 2 ^ i; i = i + 1 end
local W = { q = {}, warn = {} }
local PAL = { [colors.black] = 0x060a14, [colors.gray] = 0x14213a, [colors.lightGray] = 0x7f93b3, [colors.white] = 0xe8f2ff, [colors.cyan] = 0x22d3ee, [colors.blue] = 0x1d3f8f, [colors.lime] = 0x34d399, [colors.green] = 0x0f6b4f,
  [colors.orange] = 0xfbbf24, [colors.red] = 0xf43f5e, [colors.purple] = 0xa78bfa, [colors.lightBlue] = 0x7dd3fc, [colors.brown] = 0x7a1d33, [colors.yellow] = 0xdede6c }
local function lum(c) local v = PAL[c] or 0x808080; local s = 0
  for i, w in ipairs({ 0.2126, 0.7152, 0.0722 }) do local x = (math.floor(v / 256 ^ (3 - i)) % 256) / 255; x = x <= 0.03928 and x / 12.92 or ((x + 0.055) / 1.055) ^ 2.4; s = s + w * x end return s end
local function contrast(a, b) local x, y = lum(a), lum(b); if x < y then x, y = y, x end return (x + 0.05) / (y + 0.05) end
function W.look(MC, h)
  local B, cx, cy, fg, bg = {}, 1, 1, colors.white, colors.black
  for y = 1, 19 do B[y] = {} for x = 1, 51 do B[y][x] = { " ", colors.white, colors.black } end end
  local w = {}
  local t = { setCursorPos = function(x, y) cx, cy = x, y end, setTextColor = function(c) fg = c end, setBackgroundColor = function(c) bg = c end, clear = function() for y = 1, 19 do for x = 1, 51 do B[y][x] = { " ", fg, bg } end end end, setPaletteColor = function() end,
    write = function(s) s = tostring(s)
      if cy >= 3 and cy <= 15 and cx < 26 and cx + #s - 1 > 26 then w["runs into the map: '" .. s .. "' row " .. cy] = true end
      if cx + #s - 1 > 51 then w["off the screen: '" .. s .. "'"] = true end
      if s:find("%S") and B[cy] and cx >= 1 and cx <= 25 and cy > 2 and cy < 16 then for i = 1, #s do local o = B[cy][cx + i - 1]; if o and o[1]:find("%S") and s:sub(i, i):find("%S") then w[("covers text '%s' at row %d col %d"):format(s, cy, cx + i - 1)] = true; break end end end
      for i = 1, #s do if B[cy] and B[cy][cx] then B[cy][cx] = { s:sub(i, i), fg, bg } end; cx = cx + 1 end end }
  MC.render(t)
  local L = {}
  for y = 1, 19 do local s, hard, worst = "", "", 9
    for x = 1, 51 do local c = B[y][x]; local k = contrast(c[2], c[3]); if c[1]:find("%S") and c[1] ~= "\140" and k < 2.6 then hard = hard .. c[1]; worst = math.min(worst, k) end; s = s .. c[1] end
    if hard ~= "" then w[("hard to read (%.1f) row %d '%s'"):format(worst, y, hard)] = true end; L[y] = s:gsub("[\128-\255]", "#"):gsub("%c", "~") end
  for k in pairs(w) do W.warn[#W.warn + 1] = h .. ": " .. k end
  return L
end
function W.add(MC, h) local L = W.look(MC, h); W.q[#W.q + 1] = { h, L }; if #W.q >= 4 then W.flush() end end
function W.flush() if #W.q == 0 then return end
  local s = ""; for _, q in ipairs(W.q) do s = s .. ("%-27s"):format(("== " .. q[1]):sub(1, 26)) end; print(s)
  for y = 3, 15 do s = ""; for _, q in ipairs(W.q) do s = s .. q[2][y]:sub(1, 26) .. "|" end; print(s) end
  for i, q in ipairs(W.q) do print(i .. " row1 " .. q[2][1]:gsub("%s+", " ") .. " || msg:" .. q[2][16]:gsub("%s+$", "") .. " || " .. q[2][18]) end
  W.q = {} end
function W.report() W.flush(); table.sort(W.warn); local o; print("WARNINGS " .. #W.warn); for _, s in ipairs(W.warn) do if s ~= o then print("  " .. s) end; o = s end end
return W
