-- random no-fly zones round the destination, nobody touches anything: does it arrive, or decide for another runway, and never fly round and round? SEED
local seed = tonumber(os.getenv("SEED") or "1"); math.randomseed(seed); for _ = 1, 5 do math.random() end
local S = { t0 = 1000, duration = 3400, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local st = { mx = 0, Z = {} }
S.events[1] = { t = 0.5, fn = function(F)
  F.FUEL.hydOk = true
  F.cmd("rwy ends HOME 0 600 0 -2000 63"); F.cmd("rwy ends FAR 9000 -9000 9000 -11000 63")
  local L = {}; for i = 1, math.random(2, 5) do local a, d, r = math.random() * 6.283, math.random(1500, 7000), math.random(500, 1900)
    if d > r + 1300 then L[#L + 1] = { n = "NF" .. i, x = math.floor(9000 + math.sin(a) * d), z = math.floor(-10000 + math.cos(a) * d), r = r } end end
  for _, z in ipairs(L) do st.Z[#st.Z + 1] = ("%d %d %d"):format(z.x, z.z, z.r) end
  st.L = L; F.cmd("crz 150"); F.cmd("dest FAR/" .. (math.random() < 0.5 and "36" or "18")); F.cmd("auto"); F.cmd("auto") end }
S.events[2] = { t = 50 + math.random(0, 70), fn = function(F) F.api.FR.nfL = st.L; F.api.FR.nfSave("ZONES") end }      -- (in the air)
function S.every(F, SIM, P, el)
  local L = F.api.FR.hmLp; if L and L.n > st.mx then st.mx = L.n end
  if F.M.hold and not st.h then st.h = el end; if tostring(F.M.msg):find("NO ANSWER") then st.div = st.div or el end
  if el > 60 and F.M.phase == "PARKED" then st.park = st.park or el; S.duration = math.min(S.duration, el + 2) end
end
function S.report(F, SIM)
  local ok = st.park and not SIM.crashed
  return ("%s ZLOOP %d t=%s dest=%s n=%d hold=%s div=%s crashed=%s zones=%s msg=%s"):format(ok and "PASS" or "FAIL", seed, tostring(st.park and math.floor(st.park)), tostring(F.PLAN.dest), st.mx, tostring(st.h and math.floor(st.h)), tostring(st.div and math.floor(st.div)), tostring(SIM.crashed), table.concat(st.Z, "/"), tostring(F.M.msg)) end
return S
