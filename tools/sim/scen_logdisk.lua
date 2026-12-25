-- the recording: whole flights fit, the disk never gets full, and the settings are still saved. DISK=bytes left by the programs (needs MEMFS=1)
local S = dofile("tools/sim/scen_circ.lua"); local fin, ev = S.report, S.every
S.every = function(F, ...) if F then F.api.FR.set.log = true end; DISKSET(); return ev(F, ...) end
S.report = function(...)
  local r = { fin(...) }
  local function size(p) return fs.exists(p) and fs.getSize(p) or 0 end
  local n, tk, fl, bad = 0, 0, 0, 0
  for _, p in ipairs({ "/log.old", "/log.csv" }) do if fs.exists(p) then
    local f = fs.open(p, "r"); for l in (f.readAll()):gmatch("[^\n]+") do n = n + 1; local ph = l:match("^[^,]+,([^,]+)"); if ph == "TAKEOFF" then tk = tk + 1 elseif ph == "FLARE" then fl = fl + 1 end
      if select(2, l:gsub(",", "")) ~= 40 then bad = bad + 1 end end; f.close() end end
  local D = tonumber(os.getenv("DISK"))
  local ok = (DISKFULL or 0) == 0 and DISKTOP - DISKBASE < 0.97 * D and bad == 0 and fs.exists("/fms_learn.txt") and (D < 5e4 or fl > 20) and (D < 6e5 or tk > 30)
  print(("LOGDISK %s disk %d top %d full %d old %d new %d lines %d takeoff %d flare %d bad %d"):format(ok and "OK" or "WRONG", D, DISKTOP - DISKBASE, DISKFULL or 0, size("/log.old"), size("/log.csv"), n, tk, fl, bad))
  return table.unpack(r)
end
return S
