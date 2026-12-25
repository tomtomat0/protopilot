-- the search bar of the lists: airports, waypoints, flight plans, further landings, no-fly zones; with taps on a monitor, with a keyboard, and in PRO
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot; local W = dofile("tools/sim/walklib.lua")
local S = { t0 = 1000, duration = 12, events = {} }; local done
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63") end }
local function type(s) for c in s:gmatch(".") do T.mc().event({ "char", c }) end; T.mc().dump() end
local function key(k) T.mc().event({ "key", keys[k], false }); T.mc().dump() end
local function has(s) return T.has(s) end
function S.every(F, SIM, P, el)
  if not F or done or el < 3 then return end; done = true; local MC = T.mc(); F.FUEL.hydOk = true
  local N = { "ALPHA", "BRAVO", "NORTH", "NORTH2", "SOUTH", "FARNOR", "MINE", "PORT", "BASE1", "BASE2", "BASE3", "CITY" }
  for i, n in ipairs(N) do F.cmd(("rwy ends %s %d %d %d %d 63"):format(n, i * 4000, 600, i * 4000, -2400)) end
  for i = 1, 14 do F.WPDB["PT" .. i] = { x = i * 1000, z = 500 } end; F.WPDB.TOWER = { x = 90000, z = 0 }; F.WPDB.HILLTOP = { x = 95000, z = 0 }
  for i = 1, 9 do F.ROUTES["MAIL" .. i] = { wps = {}, dest = "ALPHA" } end; F.ROUTES.HOLIDAY = { wps = {}, dest = "ALPHA" }
  MC.dump(); W.look(MC, "pick"); shot("pick"); chk("bar on the destination list", has("SEARCH")); chk("far one is not on page 1", not has("CITY"))
  type("city"); shot("typed"); chk("typing searches", has("CITY") and has("1 of ")); chk("others are gone", not has("<1 min")); W.look(MC, "pick typed")
  key("backspace"); key("backspace"); key("backspace"); key("backspace"); chk("deleted: all again", has("ALPHA"))
  type("nor"); local d = table.concat(MC.dump(), "\n"); chk("begins with it first", (d:find("NORTH", 1, true) or 1e9) < (d:find("FARNOR", 1, true) or 0), d:sub(1, 0)); chk("inside a name too", has("FARNOR"))
  type("xq"); chk("says nothing found", has("Nothing with NORXQ")); W.look(MC, "nothing"); shot("nothing"); tap("END SEARCH"); chk("X ends it", has("ALPHA") and not has("Nothing with"))
  type("mine"); key("enter"); T.click(5, 5); chk("the found one is chosen", F.PLAN.dest and F.AIRPORTS[F.PLAN.dest].apt == "MINE", F.PLAN.dest)
  -- the page of the airports, on a monitor
  tap("AIRPORTS"); chk("bar on AIRPORTS", has("SEARCH") and not has("MINE_")); MC.touch(5, 4); MC.dump(); shot("pad"); W.look(MC, "pad"); chk("keys on the monitor", has("CLOSE KEYS") and has("DELETE ALL"))
  MC.touch(28 + 21, 6); MC.dump(); MC.touch(28 + 18, 6); MC.dump(); chk("taps search", has("PO") and has("1 of 13"))      -- P, O
  MC.touch(41, 14); MC.dump(); chk("CLOSE KEYS closes them", not has("CLOSE KEYS") and has("1 of 13"))
  type("zz"); key("delete"); chk("DEL empties it", has("ALPHA"))
  -- add a waypoint
  tap("FPLN"); if MC.easyTap("+ WPT") or MC.easyTap("ADD WPT") or MC.easyTap("+ WAYPOINT") then MC.dump() end; if not has("ADD WAYPOINT") then print("BUTTONS", table.concat(MC.easyButtons(), "|")) end
  chk("waypoints", has("ADD WAYPOINT") and has("SEARCH")); chk("search was forgotten", not has("ZZ")); type("tow"); chk("waypoint found", has("TOWER") and not has("PT1")); shot("wpt"); W.look(MC, "wpt")
  T.click(5, 5); chk("waypoint added", F.PLAN.wps[#F.PLAN.wps] and F.PLAN.wps[#F.PLAN.wps].name == "TOWER")
  -- saved flight plans
  tap("MORE"); for _, b in ipairs(MC.easyButtons()) do if b:find("F%-PLNS") or b:find("F%-PLANS") or b:find("SAVED") then tap(b); break end end
  if not has("F-PLANS") then print("BUTTONS", table.concat(MC.easyButtons(), "|")) end
  type("hol"); chk("flight plan found", has("HOLIDAY") and not has("MAIL")); W.look(MC, "trips"); shot("trips")
  -- PRO: the scratchpad searches
  MC.setEasy(false); MC.dump(); MC.key("DATA"); MC.dump(); for i = 1, 6 do for _, s in ipairs({ "L", "R" }) do if MC.state().page == "DATA" and not S.pro then MC.key(s .. i); MC.dump(); if MC.state().page ~= "WPTS" then if MC.state().page ~= "DATA" then MC.key("DATA"); MC.dump() end else S.pro = true end end end end
  chk("PRO waypoints open", MC.state().page == "WPTS", MC.state().page); type("tow"); chk("PRO: found", has("TOWER") and not has("HILLTOP")); shot("pro")
  MC.key("L1"); chk("PRO: taken into the scratchpad", MC.state().sp == "TOWER", MC.state().sp)
  for _ = 1, 9 do key("backspace") end; if MC.state().sp == "CLR" then key("backspace") end; type("NEWONE"); chk("PRO: a new name shows the whole list", has("PT1")); MC.key("L6"); chk("PRO: a new name is still saved", F.WPDB.NEWONE ~= nil, MC.state().msg)
end
function S.report(F, SIM) chk("ran", done); chk("readable", #W.warn == 0, table.concat(W.warn, "|"):sub(1, 400)); return T.report(F, SIM) end
return S
