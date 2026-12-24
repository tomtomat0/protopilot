-- heading mode: turn 90 right, 170 left, 20 right. How far does it swing past, how often does the bank change sides?
local S = { duration = 1500, events = {} }
function S.init(SIM) SIM.x, SIM.z = 0, 0; SIM.y = 68.86; SIM.th = 0.5; SIM.onGround = true end
local T = { { 150, 90 }, { 270, 280 }, { 430, 300 } }; local cur, res = 0, {}; local h0
S.events[1] = { t = 0.5, fn = function(F) F.cmd("rwy ends A 0 0 0 -2500 63"); F.FUEL.hydOk = true; F.cmd("wp clr"); F.cmd("dest A/36") end }
S.events[2] = { t = 6, fn = function(F) F.cmd("takeoff") end }
function S.every(F, SIM, P, el) if not F or F.M.phase ~= "AIR" then return end; S.c = (S.c or 0) + math.max(0, math.min(1, el - (S.le or el))); S.le = el; local t = S.c; S.tl = t
  for i, q in ipairs(T) do if t > q[1] and cur < i then cur = i; h0 = F.S.hdg; F.cmd("ap hdg " .. q[2]); F.cmd("ap alt 160"); res[i] = { over = 0, rev = 0, side = 0, to = q[2] } end end
  local r = res[cur]; if not r then return end; local e = (F.S.hdg - r.to + 540) % 360 - 180; r.last = e
  if not r.near and math.abs(e) < 3 then r.near = t - T[cur][1]; end; if r.near then r.over = math.max(r.over, math.abs(e)) end
  local s = F.S.roll > 4 and 1 or F.S.roll < -4 and -1 or 0; if s ~= 0 and s ~= r.side then if r.side ~= 0 then r.rev = r.rev + 1 end; r.side = s end end
function S.report(F, SIM) local o = {}; for i, r in ipairs(res) do o[i] = ("to %d: there after %s s, past by %.0f, bank changes %d, end %.1f"):format(r.to, r.near and math.floor(r.near) or "-", r.over, r.rev, r.last or 0) end
  local ok = #res == 3 and not SIM.crashed; for _, r in ipairs(res) do if not r.near or r.over > 5 or r.rev > 1 then ok = false end end
  return (ok and "HDGT PASS " or "HDGT FAIL ") .. "t " .. tostring(S.tl) .. " cur " .. cur .. " " .. F.M.phase .. " " .. F.M.lat .. (SIM.crashed and " CRASHED " or " ") .. table.concat(o, " | ") end
return S
