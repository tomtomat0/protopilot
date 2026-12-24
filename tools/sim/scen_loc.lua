-- on final, OFF metres beside the line, HDG0 degrees off: how well is the runway met?
local S = { t0 = 1000, duration = 200, events = {} }
local OFF, H, D, V = tonumber(os.getenv("OFF") or 180), tonumber(os.getenv("HDG0") or 0), tonumber(os.getenv("DIST") or 6200), tonumber(os.getenv("V0") or 100)
function S.init(SIM) SIM.x, SIM.z, SIM.y = OFF, -(-D), 68.86 + 130; SIM.psi = H; SIM.th = 3; SIM.onGround = false
  local c = math.rad(H); SIM.vx, SIM.vy, SIM.vz = math.sin(c) * V, 0, -math.cos(c) * V end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true; F.cmd("rwy ends B 0 0 0 -1600 63"); F.cmd("crz 135"); F.cmd("dest B/36"); F.cmd("wp clr"); F.cmd("lnav"); F.cmd("vnav"); F.M.auto = true end }
local mx, tr, last = {}, {}, -9
S.events[2] = { t = 0.6, fn = function(F) local R = F.api.route and F.api.route() or F.ROUTE; if F.api.setLeg then F.api.setLeg("faf") end end }
function S.every(F, SIM, P, el)
  if el - last >= 8 then last = el; tr[#tr + 1] = ("%.0f"):format(SIM.x) end
  local d = SIM.z
  for _, q in ipairs({ 2000, 1000, 300 }) do if d < q and not mx[q] then mx[q] = SIM.x end end
  if F.M.phase == "ROLLOUT" and not mx.td then mx.td = SIM.x end
  if F.M.phase == "PARKED" and el > 20 then S.duration = math.min(S.duration, el + 0.5) end
  if F.M.gaT then mx.ga = true end
end
function S.report(F, SIM) local function f(v) return v and ("%.1f"):format(v) or "-" end
  return ("LOC off@2000=%s @1000=%s @300=%s touchdown=%s ga=%s %s | %s"):format(f(mx[2000]), f(mx[1000]), f(mx[300]), f(mx.td), tostring(mx.ga), F.M.phase .. "/" .. tostring(F.M.msg), table.concat(tr, " ")) end
return S
