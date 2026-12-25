-- storage full: said on the log pages only (LOGBOOK, MESSAGES), never on a main screen, neither Easy nor PRO; and it goes away again
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot, has = T.tap, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 60, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local st, o, old = 0, nil, nil
local function none(F, where) shot(where); chk(where .. ": nothing about storage", not has("STORAGE") and not has("DISK") and not has("NOTHING CAN BE SAVED")); chk(where .. ": message line", not tostring(F.M.msg):find("DISK") and not tostring((F.api.FR.say())):find("STORAGE")) end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("flightlog on"); F.cmd("rwy ends HOME 0 0 0 -2000 63"); F.cmd("rwy ends FAR 3000 -26000 3000 -28000 63"); T.mc().setEasy(true)
  tap("MORE"); tap("LOGBOOK"); shot("log, room"); chk("log page says old logs go", has("Old logs are overwritten")); chk("no warning yet", not has("STORAGE")); tap("BACK"); tap("BACK") end }
function S.every(F, SIM, P, el)
  F.FUEL.hydOk = true; local FR = F.api.FR
  if st == 0 and el > 5 then st = 1; o = fs.open
    fs.open = function(p, m) if m == "w" or m == "a" then return { write = function() error("Out of space", 0) end, close = function() end } end; return o(p, m) end
    F.cmd("dest FAR/36") end
  if st == 1 and el > 12 then st = 2; chk("knows it", FR.stor() == "save", FR.stor()); none(F, "FLY page"); tap("FPLN"); none(F, "FPLN page"); T.mc().setEasy(false); none(F, "PRO"); T.mc().setEasy(true)
    tap("MORE"); none(F, "MORE page"); tap("LOGBOOK"); shot("log, full"); chk("log page: not saving", has("STORAGE FULL: NOT SAVING")); chk("log page: old logs", has("Old logs are overwritten")); tap("BACK")
    tap("MESSAGES"); shot("messages"); chk("messages tell it", has("STORAGE FULL") and has("OVERWRITTEN")); tap("BACK"); tap("BACK"); fs.open = o; F.cmd("dest HOME/36") end
  if st == 2 and el > 25 then st = 3; chk("gone after a save", FR.stor() ~= "save", FR.stor()); old = fs.getFreeSpace; fs.getFreeSpace = function() return 9000 end end
  if st == 3 and el > 45 then st = 4; chk("no room for logs", FR.stor() == "log", FR.stor()); none(F, "FLY page, low"); tap("MORE"); tap("LOGBOOK"); shot("log, low"); chk("log page: not logged", has("STORAGE FULL: NOT LOGGED")); fs.getFreeSpace = old end
end
function S.report(F, SIM) chk("finished", st == 4, st); return T.report(F, SIM) end
return S
