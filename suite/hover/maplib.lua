-- the land of the map files as ground for the simulator (as tools/sim/scen_realland.lua): L = dofile("maplib.lua")(file) -> { file, at(x, z) = highest ground of the cell or nil, ground(pads) }
return function(fn)
  local f = assert(io.open(fn, "rb")); local file = f:read("*a"); f:close(); local M, p = {}, 1
  while true do local a, b, c, x, z, w, h, n = file:find("^PPH1 (%S+) (%S+) (%S+) (%S+) (%S+) (%d+)[^\n]*\n", p); if not a then break end
    c, x, z, w, h, n = tonumber(c), tonumber(x), tonumber(z), tonumber(w), tonumber(h), tonumber(n); local g, k = {}, 0
    for i = b + 1, b + n, 2 do local v, q = file:byte(i, i + 1); for _ = 1, q do k = k + 1; g[k] = v end end; M[#M + 1] = { c = c, x = x, z = z, w = w, h = h, g = g }; p = b + n + 1 end
  local L = { file = file, M = M }
  function L.at(x, z) for _, m in ipairs(M) do local i, k = math.floor((x - m.x) / m.c), math.floor((z - m.z) / m.c); if i >= 0 and k >= 0 and i < m.w and k < m.h then local v = m.g[k * m.w + i + 1]; if v and v > 0 then return 2 * v - 64 end end end end
  function L.ground(pads) return function(x, z) for _, q in ipairs(pads) do if (x - q.x) ^ 2 + (z - q.z) ^ 2 < 900 then return q.y end end; return L.at(x, z) or 64 end end
  return L
end
