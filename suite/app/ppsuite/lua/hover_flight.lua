-- One simulated flight of a helicopter, multicopter, VTOL or airship for the desktop program: takes off, makes its test movements, flies to a pad and lands.
-- lua hover_flight.lua SUITE_HOVER_FOLDER/ CRAFT_FILE [key=value ...]      Lines: "@T t x y z v pitch bank heading phase", then "@@ key=value"
local dir, file = arg[1], arg[2]
local Sim = dofile(dir .. "sim.lua"); Sim.HERE = dir; Sim.core = dir .. "hover.lua"
local o, job = { seed = 1 }, { dist = 250, time = 420 }
for i = 3, #arg do local k, v = arg[i]:match("^(%w+)=(.*)$"); if job[k] or k == "line" or k == "track" then job[k] = tonumber(v) else o[k] = tonumber(v) or v end end
if o.late then o.live = true end
if o.air and Sim.setAir then Sim.setAir(o.air) end      -- the air of this world or server
io.stdout:setvbuf("line")
local function put(k, v) if v ~= nil then io.stdout:write("@@ " .. k .. "=" .. (type(v) == "number" and ("%.4g"):format(v) or tostring(v):gsub("%c", " ")) .. "\n") end end
local W = Sim.new(Sim.loadCraft(file), o); local H = Sim.boot(W)
for _ = 1, 10 do Sim.tick(W) end
H.cmd(("pad save B %d 40 64"):format(job.dist)); if job.line then H.cmd("terr " .. job.line) end
H.cmd("check"); local r = H.chk or {}
put("TW", r.TW); put("roll", r.roll); put("pitch", r.pitch); put("yaw", r.yaw); put("fwd", r.fwd); put("ceiling", H.ceiling and H.ceiling())
if r.warn then for i, w in ipairs(r.warn) do put("warn" .. i, w) end end
if r.why then put("result", "REFUSED"); put("why", r.why); os.exit(0) end
local e = H.cmd("land B"); local top, vmax, up, last, said, t0 = 0, 0, false, "", 0, nil
for i = 1, job.time * 20 do
  Sim.tick(W); H = W.H
  local v = math.sqrt(W.v[1] ^ 2 + W.v[3] ^ 2); vmax = math.max(vmax, v); top = math.max(top, W.y)
  if H.M.msg ~= last and said < 40 then last = H.M.msg; said = said + 1; put("say" .. said, ("%.0f:%s"):format(W.T / 20, tostring(last))) end
  if H.M.phase == "AIR" or H.M.phase == "TUNE" then up = true; t0 = t0 or W.T end
  if job.track and i % 5 == 0 then io.stdout:write(("@T %.2f %.1f %.1f %.1f %.1f %.1f %.1f %.0f %s\n"):format(W.T / 20, W.x, W.y, W.z, v, H.S.pitch or 0, H.S.roll or 0, H.S.hdg or 0, H.M.phase == "AIR" and tostring(H.M.leg or H.M.mode) or H.M.phase)) end
  if W.crash or H.M.phase == "PARKED" and (up or i > 400) then break end
end
local td = W.td or {}
put("maxTilt", W.maxTilt); put("top", top); put("vmax", vmax); put("time", W.T / 20)
if W.crash then put("result", "CRASH"); put("why", W.crash)
elseif H.M.refused then put("result", "REFUSED"); put("why", H.M.refused)
elseif not up then put("result", "NO TAKEOFF"); put("why", H.M.msg)
elseif H.M.phase ~= "PARKED" then put("result", "LATE"); put("why", "it was still " .. H.M.phase .. " after " .. job.time .. " seconds")
else put("result", "OK"); put("sink", td.v); put("off", math.sqrt((W.x - job.dist) ^ 2 + (W.z - 40) ^ 2)) end
