"""All files in one: a Lua program the player drags onto the ComputerCraft window. It carries the files packed (deflate) behind its own code, unpacks
them on the computer, forgets what an earlier aircraft left behind, and starts the autopilot."""
import re
import zlib

from ppimport import slim

LUA = r'''-- Protopilot for @NAME@. Drag this file onto the computer in the game, then type:  @FILE@
local LIST = { @LIST@ }
local FORGET = { @FORGET@ }
local me = shell and shell.getRunningProgram() or "@FILE@.lua"
local function say(c, t) if term.isColor and term.isColor() then term.setTextColor(c) end print(t) if term.isColor and term.isColor() then term.setTextColor(colors.white) end end
if not fs.exists(me) then me = me .. ".lua" end
local h = fs.open(me, "rb"); local all = h.readAll(); h.close()
local at = select(2, all:find("PROTOPILOT DATA >>", 1, true)) + 1
-- (the words above stand in this program as well, so the last place counts)
while true do local a, b = all:find("PROTOPILOT DATA >>", at, true); if not b then break end; at = b + 1 end
local data = all:sub(at, at + @SIZE@ - 1); all = nil

-- unpacking (RFC 1951)
local byte, char, floor = string.byte, string.char, math.floor
local pos, bits, nbit, steps = 1, 0, 0, 0
local P2 = {}; for i = 0, 40 do P2[i] = 2 ^ i end
local function need(n) while nbit < n do bits = bits + (byte(data, pos) or 0) * P2[nbit]; pos = pos + 1; nbit = nbit + 8 end end
local function get(n) if n == 0 then return 0 end need(n); local v = bits % P2[n]; bits = (bits - v) / P2[n]; nbit = nbit - n; return v end
local function tree(len, n)
  local count, next, code = {}, {}, 0; for i = 0, 15 do count[i] = 0 end
  for i = 0, n - 1 do count[len[i] or 0] = count[len[i] or 0] + 1 end; count[0] = 0
  for i = 1, 15 do code = (code + count[i - 1]) * 2; next[i] = code end
  local t = {}      -- [length] = { [code] = symbol }
  for i = 0, n - 1 do local l = len[i] or 0; if l > 0 then t[l] = t[l] or {}; t[l][next[l]] = i; next[l] = next[l] + 1 end end
  return t
end
local function sym(t)
  local c = 0
  for l = 1, 15 do
    if nbit < 1 then need(1) end
    local b = bits % 2; bits = (bits - b) / 2; nbit = nbit - 1; c = c * 2 + b
    local q = t[l]; if q and q[c] then return q[c] end
  end
  error("The file is damaged. Drag it onto the computer again.", 0)
end
local LB, LX, DB, DX = {}, {}, {}, {}
do local b, x = 3, 0; for i = 0, 27 do if i >= 8 and i % 4 == 0 then x = x + 1 end; LB[i], LX[i] = b, x; b = b + P2[x] end; LB[28], LX[28] = 258, 0
  b, x = 1, 0; for i = 0, 29 do if i >= 4 and i % 2 == 0 then x = x + 1 end; DB[i], DX[i] = b, x; b = b + P2[x] end end
local ORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }
local win, n, parts, buf, bn = {}, 0, {}, {}, 0
local function put(c) n = n + 1; win[(n - 1) % 32768] = c; bn = bn + 1; buf[bn] = char(c); if bn == 4096 then parts[#parts + 1] = table.concat(buf, "", 1, bn); bn = 0 end end
local function rest() steps = steps + 1; if steps % 4000 == 0 then os.queueEvent("pp"); os.pullEvent("pp"); if steps % 40000 == 0 then write(".") end end end
local fixL, fixD
write("Unpacking ")
repeat
  local last, kind = get(1), get(2)
  if kind == 0 then
    get(nbit % 8); local l = get(16); get(16); for _ = 1, l do put(get(8)); rest() end
  else
    local L, D
    if kind == 1 then
      if not fixL then local t = {}; for i = 0, 287 do t[i] = i < 144 and 8 or i < 256 and 9 or i < 280 and 7 or 8 end; fixL = tree(t, 288); t = {}; for i = 0, 29 do t[i] = 5 end; fixD = tree(t, 30) end
      L, D = fixL, fixD
    else
      local nl, nd, nc = get(5) + 257, get(5) + 1, get(4) + 4; local t = {}
      for i = 1, nc do t[ORDER[i]] = get(3) end
      local C = tree(t, 19); local len, i = {}, 0
      while i < nl + nd do
        local s = sym(C)
        if s < 16 then len[i] = s; i = i + 1
        else local v, r = 0, 0; if s == 16 then v, r = len[i - 1], 3 + get(2) elseif s == 17 then r = 3 + get(3) else r = 11 + get(7) end; for _ = 1, r do len[i] = v; i = i + 1 end end
      end
      local d = {}; for k = 0, nd - 1 do d[k] = len[nl + k] end
      for k = nl, nl + nd do len[k] = nil end
      L, D = tree(len, nl), tree(d, nd)
    end
    while true do
      local s = sym(L); rest()
      if s < 256 then put(s) elseif s == 256 then break
      else
        s = s - 257; local l = LB[s] + get(LX[s]); local q = sym(D); local back = DB[q] + get(DX[q])
        for _ = 1, l do put(win[(n - back) % 32768]) end
      end
    end
  end
until last == 1
parts[#parts + 1] = table.concat(buf, "", 1, bn); win, buf, data = nil, nil, nil
local text = table.concat(parts); parts = nil
print("")
local a, b = 1, 0; for i = 1, #text do a = (a + byte(text, i)) % 65521; b = (b + a) % 65521; if i % 60000 == 0 then os.queueEvent("pp"); os.pullEvent("pp") end end
if #text ~= @TOTAL@ or b * 65536 + a ~= @SUM@ then error("The file is damaged. Drag it onto the computer again.", 0) end

-- is there room? This file goes first, then old programs that are replaced anyway, then the old flight recording
local room = fs.getFreeSpace("/"); local want = 4000
for _, f in ipairs(LIST) do want = want + f[2] + 500; if fs.exists(f[1]) then room = room + fs.getSize(f[1]) end end
room = room + fs.getSize(me)
if room < want then local L = {}; for _, n in ipairs({ "/log.old", "/log.csv" }) do if room < want and fs.exists(n) then room = room + fs.getSize(n); L[#L + 1] = n end end; if room >= want then for _, n in ipairs(L) do fs.delete(n) end end end
if room < want then say(colors.red, ("This computer is too full: %d KB more are needed. Delete old files, then type  @FILE@  again."):format(math.ceil((want - room) / 1000))); return end
fs.delete(me)
local gone = 0
for _, p in ipairs(FORGET) do for _, f in ipairs(fs.find("/" .. p)) do if not fs.isReadOnly(f) then fs.delete(f); gone = gone + 1 end end end
local i = 1
for _, f in ipairs(LIST) do
  local d = fs.getDir(f[1]); if d ~= "" and not fs.exists(d) then fs.makeDir(d) end
  local o = fs.open(f[1], "wb"); if not o then say(colors.red, "I cannot write " .. f[1]); return end
  o.write(text:sub(i, i + f[2] - 1)); o.close(); i = i + f[2]; print("  " .. f[1])
end
if gone > 0 then print(gone .. " files of the aircraft before were removed.") end
say(colors.lime, "Protopilot for @NAME@ is ready. It starts in 3 seconds.")
sleep(3); os.reboot()
--[==[PROTOPILOT DATA >>'''


def make(name, files, forget, program="protopilot"):
    """files: {name: bytes} in the order they are written. -> bytes of the Lua file"""
    order = sorted(files, key=lambda n: (n == "startup.lua", n))
    raw = b"".join(files[n] for n in order)
    c = zlib.compressobj(9, zlib.DEFLATED, -15)
    data = c.compress(raw) + c.flush()
    q = lambda s: '"' + re.sub(r'[^\w ./*\-]', "", s) + '"'
    level = 2
    while b"]" + b"=" * level + b"]" in data or data.endswith(b"]"[:1]) and level < 1:
        level += 1
    t = LUA.replace("--[==[PROTOPILOT", "--[" + "=" * level + "[PROTOPILOT")
    for k, v in (("NAME", re.sub(r"[^\w .\-]", "", name)), ("FILE", program), ("SIZE", str(len(data))), ("TOTAL", str(len(raw))), ("SUM", str(zlib.adler32(raw))),
                 ("LIST", ", ".join("{ %s, %d }" % (q("/" + n), len(files[n])) for n in order)), ("FORGET", ", ".join(q(p) for p in forget))):
        t = t.replace("@" + k + "@", v)
    return t.encode("ascii") + data + b"\n]" + b"=" * level + b"]\n"


PARTS = ("pp_link.lua", "pp_airline.lua", "pp_hud.lua", "pp_voice.lua", "pp_radio.lua")      # loaded by the flight program
BOTH = ("mcdu.lua", "hover.lua", "pp_vert.lua")      # packed as well on aircraft that need the plane program and the hover core


def packed(name, text, say="Starting"):
    """A program that is seldom needed (setup.lua), stored packed: it unpacks itself in memory each time it is started. The computer has 1 MB for everything,
    and what the aircraft learns must still fit. The same for PARTS: they are small, so they unpack in one go, without a word and without waiting for an
    event (the flight program would miss its own). bytes -> bytes; as it was if that would save less than 1 KB"""
    c = zlib.compressobj(9, zlib.DEFLATED, -15)
    data = c.compress(text) + c.flush()
    head = LUA[LUA.index("local me = shell"):LUA.index("-- is there room?")]
    level = 2
    while b"]" + b"=" * level + b"]" in data:
        level += 1
    t = ("-- Protopilot: %s, packed. It unpacks itself when it is started\n" % name) + re.sub(r"(?m)^\s*--.*\n", "", head)
    t += 'local go, bad = load(text, "@%s", "t", _ENV); text = nil; if not go then error(bad, 0) end\nreturn go(...)\n--[%s[PROTOPILOT DATA >>' % (name, "=" * level)
    for k, v in (("FILE", name[:-4]), ("SIZE", str(len(data))), ("TOTAL", str(len(text))), ("SUM", str(zlib.adler32(text)))):
        t = t.replace("@" + k + "@", v)
    if name in PARTS + BOTH:
        for a, b in (('local me = shell and shell.getRunningProgram() or "%s.lua"' % name[:-4], 'local me = "/%s"' % name), ('write("Unpacking ")', ""), ('print("")', ""),
                     ('os.queueEvent("pp"); os.pullEvent("pp"); ', ""), ('if i % 60000 == 0 then os.queueEvent("pp"); os.pullEvent("pp") end ', ""), ('if steps % 40000 == 0 then write(".") end ', "")):
            if a not in t:
                raise ValueError("the unpacker has changed: " + a)
            t = t.replace(a, b)
    t = t.replace('write("Unpacking ")', 'write("%s ")' % say).encode("ascii")
    k = t.rindex(b"--[")      # the unpacker without its indents (the same code); the comment that holds the data stays as it is
    out = slim.slim(t[:k]) + t[k:] + data + b"\n]" + b"=" * level + b"]\n"
    return out if len(out) < len(text) - 1000 else text
