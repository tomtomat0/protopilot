-- What is heard when the pilot takes the plane from the autopilot in the air: 1 hold S for a second, 2 the switch.
-- With PP=voice the spoken words, without it the plain tones. SHORT presses (0.2 s) must stay silent.
local E = os.getenv; local S = { t0 = 1000, duration = 400, events = {} }; local keys, N, st, t1 = {}, {}, 0, 0
local pf = peripheral.find; local cnt = { tone = 0 }
local spk = { playNote = function(i) if i == "didgeridoo" then cnt.tone = cnt.tone + 1 end return true end, playAudio = function() return true end, stop = function() end }
peripheral.find = function(k, ...) if k == "speaker" then return spk end return pf(k, ...) end
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.x, SIM.z = 0, 0; SIM.onGround = true end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2900 63"); F.cmd("rwy ends CITY 0 -60000 0 -63000 63"); F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
S.events[2] = { t = 3, fn = function(F) for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 150"); F.cmd("auto force"); F.cmd("auto force") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR
  local function mark(n) N[#N + 1] = ("%s ap=%s tones=%d"):format(n, tostring(M.ap), cnt.tone); cnt.tone = 0 end
  if st == 0 and M.phase == "AIR" and s.ra > 60 and math.abs(s.vs) < 1 then st = 1; t1 = el; cnt.tone = 0; keys = { [83] = true } end
  if st == 1 and el > t1 + 0.2 then keys = {}; if el > t1 + 6 then mark("short"); st = 2; t1 = el; keys = { [83] = true } end end
  if st == 2 and el > t1 + 1 then keys = {}; if el > t1 + 6 then mark("held"); st = 3; t1 = el; F.cmd("man off") end end
  if st == 3 and el > t1 + 8 then mark("given back"); st = 4; t1 = el; F.cmd("man") end
  if st == 4 and el > t1 + 6 then mark("switch"); st = 5; S.duration = el + 1 end
end
function S.report() return "TAKESND " .. table.concat(N, " | ") .. "\n" end
return S
