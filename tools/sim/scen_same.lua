-- THE AUTOPILOT, OLD AND NEW: a whole flight on the autopilot; writes the path at full precision and every tuned and learned value to OUT, so that two versions can be compared with cmp
local E = os.getenv; local S = { t0 = 1000, duration = 1500, events = {} }; local f = assert(io.open(E("OUT"), "w")); local n, last = 0, nil
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 3000 -32000 3000 -35000 63") end }
S.events[2] = { t = 3, fn = function(F) for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 150"); F.cmd("auto force") end }
local function dump(k, v, seen, d)
  if type(v) == "table" then if seen[v] or d > 5 then return end; seen[v] = true; local ks = {}; for q in pairs(v) do ks[#ks + 1] = q end; table.sort(ks, function(a, b) return tostring(a) < tostring(b) end); for _, q in ipairs(ks) do dump(k .. "." .. tostring(q), v[q], seen, d + 1) end
  elseif type(v) == "number" then f:write(k, " ", ("%.17g"):format(v), "\n") elseif type(v) ~= "function" then f:write(k, " ", tostring(v), "\n") end
end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s = F.M, F.S; n = n + 1
  f:write(("%.3f %.17g %.17g %.17g %.17g %.17g %.17g %.17g %.17g %s\n"):format(el, SIM.x, SIM.y, SIM.z, SIM.th, SIM.ph, SIM.psi, SIM.V or 0, F.api.FR.thrNow(), M.phase))
  if M.phase ~= last then last = M.phase; f:write("PHASE ", last, "\n") end
  if SIM.crashed or el > 100 and M.phase == "PARKED" then S.duration = math.min(S.duration, el + 1) end
end
function S.report(F, SIM)
  f:write("VALUES\n")
  local up = {}; local function look(fn, d) if d > 3 or up[fn] then return end; up[fn] = true; for i = 1, 255 do local k, v = debug.getupvalue(fn, i); if not k then break end; if (k == "G" or k == "I" or k == "CFG") and type(v) == "table" and not up[k] then up[k] = v elseif type(v) == "function" then look(v, d + 1) end end end
  for _, v in pairs(F) do if type(v) == "function" then look(v, 0) end end; for _, v in pairs(F.api.FR) do if type(v) == "function" then look(v, 0) end end; for _, k in ipairs({ "G", "I" }) do dump("gain " .. k, up[k], {}, 0) end
  for _, k in ipairs({ "CFG", "G", "LEARN", "LPERF", "I" }) do dump(k, F[k] or F.api[k], {}, 0) end; for _, k in ipairs({ "fl", "syT", "kD", "A0", "lp", "vD", "tuneR" }) do dump("FR." .. k, F.api.FR[k], {}, 0) end
  for _, p in ipairs({ "/fms_learn.txt", "/lperf.txt", "/fms_cfg.txt", "/tail.txt", "/profile.txt" }) do if fs and fs.exists and fs.exists(p) then local h = fs.open(p, "r"); f:write(p, " ", h.readAll() or "", "\n"); h.close() end end
  f:close(); return ("SAME %s end %s crashed=%s ticks %d"):format((E("PLANE") or "airliner"):match("[^/]+$"), F.M.phase, tostring(SIM.crashed), n)
end
return S
