-- the storage is full while settings are written (as CC does it: "w" empties the file at once, a write that does not fit raises an error and leaves what fitted):
-- nothing that was saved before may be lost, and a new terrain map that does not fit must not cost the old one
local S = { t0 = 1000, duration = 8, events = {} }; local st, done, bad = nil, nil, 0
local function map(n, name) return ("PPH1 128 -1280 -1280 %d %d %d %s\n"):format(n, n, 2 * n, name) .. ("\30" .. string.char(n)):rep(n) end
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.disk["/heights.dat"] = map(20, "old") end
function S.every(F, SIM, P, el)
  if not F or st or el < 4 then return end; st = true; local FR = F.api.FR; local MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS)
  local function ok(c, t) if not c then bad = bad + 1 end; print((c and "ok   " or "FAIL ") .. t) end
  FR.setGround(true); for i = 1, 40 do FR.map[i .. ",3"] = 80 + i end; FR.mapDirty = true; FR.mapSave(); MC.setEasy(true); F.cmd("bank 17")
  local M, o, L = SIM.disk, fs.open, { "/ground.txt", "/mcdu_cfg.txt", "/apset.txt", "/heights.dat" }; local was = {}; for _, p in ipairs(L) do was[p] = M[p] end
  local room = 9; fs.getFreeSpace = function() return room + (M["/log.old"] and 0 or 5) end
  fs.open = function(p, m) if m ~= "w" and m ~= "wb" and m ~= "a" then return o(p, m) end; if m ~= "a" then M[p] = "" end
    return { write = function(s) if #s > room then M[p] = M[p] .. s:sub(1, room); error("Out of space", 0) end; M[p] = M[p] .. s end, close = function() end } end
  FR.mapDirty = true; FR.mapSave(); MC.setEasy(false); MC.setEasy(true); F.cmd("bank 18"); FR.hmFile(map(180, "new"))
  for _, p in ipairs(L) do ok(M[p] == was[p], "disk full: " .. p .. " is still what it was (" .. #(M[p] or "") .. " bytes)"); ok(not M[p .. ".tmp"], "no half " .. p .. ".tmp left") end
  ok(FR.hm[1] and FR.hm[1].name:find("old"), "the old terrain map still counts"); ok(tostring(F.M.msg):find("NO ROOM ON THE DISK"), "and it says so: " .. tostring(F.M.msg)); ok(FR.stor() == "save", "marked as full")
  fs.open = o; fs.getFreeSpace = function() return 900000 end; F.cmd("bank 19"); FR.hmFile(map(30, "new")); ok(not FR.stor(), "room again: no mark"); ok(FR.hm[1] and FR.hm[1].name:find("new"), "room again: the new map is loaded")
  FR.hmFile("PPH1 128 0 0 9 9 999 broken\nxx"); ok(FR.hm[1] and FR.hm[1].name:find("new"), "a damaged map does not replace a good one: " .. tostring(F.M.msg)); done = true
end
function S.report() return bad == 0 and done and "ALL PASS" or "BAD " .. bad end
return S
