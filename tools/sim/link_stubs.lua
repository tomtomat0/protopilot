-- what the game has and the simulator's Lua has not, for scenarios with the radio (bit32, JSON, a wireless modem)
bit32 = bit32 or { band = function(a, b) return a & b end, bxor = function(a, b, c) return c and a ~ b ~ c or a ~ b end, rrotate = function(v, n) return ((v >> n) | (v << (32 - n))) & 0xffffffff end, rshift = function(v, n) return v >> n end }
os.getComputerID = os.getComputerID or function() return tonumber(os.getenv("LID") or 1) end
local function js(v)
  local t = type(v)
  if t == "table" then
    if next(v) == nil then return "{}" end; local o = {}
    if #v > 0 then for i = 1, #v do o[i] = js(v[i]) end; return "[" .. table.concat(o, ",") .. "]" end
    for k, x in pairs(v) do o[#o + 1] = js(tostring(k)) .. ":" .. js(x) end; return "{" .. table.concat(o, ",") .. "}"
  elseif t == "string" then return '"' .. v:gsub('[%c"\\\127-\255]', function(c) return "?" end) .. '"'
  elseif t == "number" then if v ~= v or v == math.huge or v == -math.huge then error("number") end; return v % 1 == 0 and ("%d"):format(v) or ("%.14g"):format(v)
  elseif t == "boolean" then return tostring(v) end
  error("cannot write " .. t)
end
textutils.serialiseJSON = js; textutils.unserialiseJSON = textutils.unserialiseJSON or textutils.unserializeJSON
-- the modem: what it sends goes to L.out; peripheral.find knows it
local L = { out = {} }
L.modem = { isWireless = function() return true end, open = function() L.open = true end, close = function() L.open = false end, isOpen = function() return L.open == true end,
  transmit = function(ch, re, p) if not L.dead then L.out[#L.out + 1] = p end end }
local pf = peripheral.find
peripheral.find = function(k, f) if k == "modem" then if L.gone then return nil end; if not f or f("top", L.modem) then return L.modem end return nil end return pf(k, f) end
return L
