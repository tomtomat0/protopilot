-- PLANE wrapper: BASEPLANE=<fuzz plane>, MUT=norud|twinnose|car|far|cluster|canard
local S = dofile(os.getenv("BASEPLANE")); local M = os.getenv("MUT") or ""
local function has(m) return (" " .. M .. " "):find(" " .. m .. " ", 1, true) end
if has("norud") then for i = #S.surf, 1, -1 do if S.surf[i].yaw then table.remove(S.surf, i) end end end
if has("twinnose") then       -- the steered end has two wheels side by side
  local w = S.wheels; local td = w[3][3] == 0 and w[1][3] ~= 0
  local i = td and 3 or 1; local o = w[i]; w[i] = { o[1], o[2], -1 }; w[#w + 1] = { o[1], o[2], 1 }
end
if has("car") then            -- four wheels at the corners, the same distance ahead of and behind the centre of mass
  local x0 = -S.router[1]; local y = S.wheels[1][2]; S.wheels = { { x0 - 5, y, -3 }, { x0 - 5, y, 3 }, { x0 + 5, y, -3 }, { x0 + 5, y, 3 } }
end
if has("far") then            -- the computer sits in the nose: every part is that much further away from the router
  local d = tonumber(os.getenv("FAR") or 70)
  for _, L in ipairs({ S.engines, S.wheels, S.surf }) do for _, p in ipairs(L) do p[1] = p[1] + d end end
  S.rr = { S.rr[1] + 0, S.rr[2], S.rr[3] }; S.router[1] = S.router[1] - d; S.reach = nil
end
if has("cluster") then        -- every engine is two thruster blocks side by side
  local n = #S.engines; for i = 1, n do local e = S.engines[i]; S.engines[#S.engines + 1] = { e[1] + 1, e[2], e[3] } end
  S.engKN = S.engKN * n / #S.engines
end
if has("mixed") then          -- two sizes of engine: big ones and small ones, the same total thrust (BIG=1: engine 1 is a big one)
  local n = #S.engines; S.engShare = {}; local big = tonumber(os.getenv("BIGX") or 3)
  local nb = math.ceil(n / 2); local unit = n / (nb * big + (n - nb))
  for i = 1, n do local isBig = (os.getenv("BIG") == "1") == (i <= nb); S.engShare[i] = unit * (isBig and big or 1) end
end
if has("alongz") then         -- the aircraft is built along the router's z axis instead of x
  for _, L in ipairs({ S.engines, S.wheels, S.surf }) do for _, p in ipairs(L) do p[1], p[3] = p[3], p[1] end end
  S.rr = { S.rr[3], S.rr[2], S.rr[1] }; S.swap = true
end
return S
