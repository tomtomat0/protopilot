-- review: "lperf reset" (PLANE tab > FORGET LEARNED) without a restart. RESETT = seconds after start (default 100, in flight)
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 400), events = {} }
local crs, LEN = 36, 3000
local c = math.rad(crs); local dx, dz, rx, rz = math.sin(c), -math.cos(c), math.cos(c), math.sin(c)
function S.init(SIM) SIM.y = 68.86; SIM.psi = crs; SIM.th = 0.5; SIM.onGround = true; SIM.x = 0; SIM.z = 0 end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
local RT = tonumber(os.getenv("RESETT") or 100)
ev(0.1, function(F)
  F.FUEL.hydOk = true
  F.cmd(("rwy ends SIM 0 0 %d %d 63"):format(math.floor(dx * LEN + 0.5), math.floor(dz * LEN + 0.5)))
  local function P(a, r) return math.floor(dx * a + rx * r), math.floor(dz * a + rz * r) end
  F.cmd("wp clr")
  local x, z = P(6000, 0); F.cmd(("wp add UPW %d %d"):format(x, z))
  x, z = P(7500, 5000); F.cmd(("wp add XWD %d %d"):format(x, z))
  x, z = P(-3000, 5000); F.cmd(("wp add DWN %d %d 110 @"):format(x, z))
  x, z = P(-12000, 4500); F.cmd(("wp add BSE %d %d"):format(x, z))
  F.cmd("crz 140"); F.cmd("dest SIM/04")
end)
ev(RT, function(F, SIM)
  local ok, e = pcall(F.cmd, "lperf reset")
  SIM.events[#SIM.events + 1] = ("RESET at t=%d ok=%s y=%.0f"):format(RT, tostring(ok), SIM.y)
  local ok2, e2 = pcall(F.api.ldgNeed, 80, false)
  SIM.events[#SIM.events + 1] = "ldgNeed after reset: " .. tostring(ok2) .. " " .. tostring(e2)
end)
ev(1, function(F, SIM) local ok, e = pcall(F.cmd, "auto"); SIM.events[#SIM.events + 1] = "auto cmd ok=" .. tostring(ok) .. " " .. tostring(e) end)
local lastMsg, errs, minY, maxY = nil, 0, 1e9, -1e9
function S.every(F, SIM, P, el)
  if F.M.msg ~= lastMsg then
    lastMsg = F.M.msg
    if tostring(lastMsg):find("ERR") then errs = errs + 1 end
    if errs <= 2 or not tostring(lastMsg):find("ERR") then SIM.events[#SIM.events + 1] = ("t=%.0f MSG %s"):format(el, tostring(lastMsg):sub(1, 110)) end
  end
  if el > RT then minY = math.min(minY, SIM.y); maxY = math.max(maxY, SIM.y) end
end
function S.report(F, SIM)
  return string.format("END phase=%s lat=%s vert=%s y=%.0f minY=%.0f maxY=%.0f crashed=%s errMsgs=%d lastMsg=%s", F.M.phase, F.M.lat, F.M.vert, SIM.y, minY, maxY, tostring(SIM.crashed), errs, tostring(F.M.msg):sub(1, 90))
end
return S
