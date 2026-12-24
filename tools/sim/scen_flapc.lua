-- scen_circ (two circuits, GA=1: one go-around) with landing flaps: takeoff runs, flap levels, speeds at the touch. NOFL=1: flaps stay up. FLK="F1 F2 F3 F4 F5 L": measured before
local S = dofile(os.getenv("SIMDIR") .. "/scen_circ.lua"); local ev, rp = S.every, S.report; local z, o = {}, {}
function S.every(F, SIM, P, el)
  if F and os.getenv("FLK") and not z.k then z.k = true; local t = {}; for v in os.getenv("FLK"):gmatch("%S+") do t[#t + 1] = tonumber(v) end; local L = table.remove(t); F.api.LEARN.fl = { F = t, L = L } end
  if F and os.getenv("NOFL") and not z.n then z.n = true; F.cmd("flap ldg 0") end
  ev(F, SIM, P, el); if not F then return end
  local ph = F.M.phase; local V = math.sqrt(SIM.vx ^ 2 + SIM.vz ^ 2)
  if ph == "TAKEOFF" and z.ph ~= ph then z.x, z.z, z.w = SIM.x, SIM.z, true end
  if z.w and SIM.y - P.gearY > 2 then z.w = nil; o[#o + 1] = ("TO %.0fm V%.0f f%d th%.1f"):format(math.sqrt((SIM.x - z.x) ^ 2 + (SIM.z - z.z) ^ 2), V, F.api.FR.lfLv or -1, SIM.th) end
  if ph == "AIR" and z.ph == "APPROACH" then o[#o + 1] = ("GA f%d V%.0f"):format(F.api.FR.lfLv or -1, V); z.ga = SIM.y; z.gl = SIM.y end
  if z.gl then z.gl = math.min(z.gl, SIM.y); if ph ~= "AIR" or SIM.y > z.ga + 30 then o[#o + 1] = ("sank %.1f f%d"):format(z.ga - z.gl, F.api.FR.lfLv or -1); z.gl = nil end end
  if SIM.onGround and not z.g and ph ~= "TAKEOFF" and el > 20 then o[#o + 1] = ("TD V%.0f f%d"):format(V, F.api.FR.lfLv or -1) end
  z.g = SIM.onGround; z.ph = ph
end
function S.report(F, SIM, P) return "FLAP " .. rp(F, SIM, P):gsub("END CIRC ", "") .. " | " .. table.concat(o, ", ") end
return S
