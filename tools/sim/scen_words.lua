-- what the Easy screen says: messages that begin alike must not take each other's words, and other aircraft are a warning
local T = dofile("tools/sim/lib_taps.lua"); local chk = T.chk
local S = { t0 = 1000, duration = 20, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local W = {
  { "NO ROOM TO CIRCLE HERE: GOING ON", 2, "NO ROOM TO CIRCLE BETWEEN THESE PEAKS: STAYING ON THE WAY" }, { "NO ROOM ON THE DISK FOR THE TERRAIN MAP", 2, "NO STORAGE LEFT FOR THE TERRAIN MAP" },
  { "NO ROOM: at approach speed", 1, "TOO CLOSE TO INTERCEPT FINAL: FLYING A PATTERN" }, { "TRAFFIC PP-12: CLIMBING TO 240", 2, "TRAFFIC PP-12: CLIMBING TO 240" }, { "TRAFFIC PP-12: LEVEL AT 180", 2, "TRAFFIC PP-12: LEVEL AT 180" },
  { "TRAFFIC PP-12: DESCENDING TO 96", 2, "TRAFFIC PP-12: DESCENDING TO 96" }, { "TRAFFIC PP-12 CLOSE, 200 M", 2, "TRAFFIC PP-12 CLOSE, 200 M" }, { "TRAFFIC RULES ON", 1, "TRAFFIC RULES ON" }, { "TRAFFIC IS ONLY SHOWN. YOU KEEP APART", 1, "TRAFFIC IS ONLY SHOWN. YOU KEEP APART" },
  { "CLEAR OF TRAFFIC", 1, "CLEAR OF TRAFFIC" }, { "NO CLEAR CIRCLE THERE: HOLDING. WHERE TO?", 2, "NO ROOM FOR THAT CIRCLE: HOLDS HERE. OTHER RADIUS OR DIVERT" } }
S.events[1] = { t = 8, fn = function(F) local FR = F.api.FR
  for _, q in ipairs(W) do FR.notes = {}; FR.note(q[1]); local n = FR.notes[1] or {}; chk(q[1], n.lv == q[2] and n.w == q[3], tostring(n.lv) .. " " .. tostring(n.w)) end; FR.notes = {} end }
S.report = T.report
return S
