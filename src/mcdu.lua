-- mcdu.lua : screens of Protopilot (easy touch screen + Airbus-style MCDU) (loaded by fms.lua, runs in the UI loop)
-- Left half of the terminal: 24x14 MCDU display with line-select keys (click a line: left half = L, right half = R)
-- plus page keys. Right half: FMA, flight data and a heading-up map.
-- Type on the keyboard to fill the scratchpad; Backspace = CLR, Delete = "CLR" (delete entry), arrows = slew/pages,
-- Enter on a scratchpad starting with "/" runs a raw FMS command (e.g. "/ap alt 150").
local MC = {}
local F, S, M, NAV, CFG, PLAN, APTS, WPDB, ROUTES, A
local floor, abs, max, min, sqrt = math.floor, math.abs, math.max, math.min, math.sqrt
local rad, deg, sin, cos, atan2 = math.rad, math.deg, math.sin, math.cos, math.atan2 or math.atan
local function round(v) return floor(v + 0.5) end
local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local function wrap180(a) return (a + 180) % 360 - 180 end
local fmt = string.format

-- Airbus colour code
local C = { title = colors.white, lbl = colors.lightGray, sel = colors.lightBlue, comp = colors.lime, cstr = colors.magenta,
  amber = colors.orange, bad = colors.red, tmpy = colors.yellow, act = colors.white, dim = colors.gray }

local W = 24
local page, sub = "FPLN", 1
local scroll = 0
local ctx = {}
local sp, spMsg = "", nil
local TMPY = nil
local confirm = nil
local mapRange = 10000
local RANGES = { 2000, 5000, 10000, 20000, 40000 }
local win
local model
local EASY = false

-- --------------------------------------------------------------- utils ---
local function deep(t)
  if type(t) ~= "table" then return t end
  local r = {}
  for k, v in pairs(t) do r[k] = deep(v) end
  return r
end
local function split(s, sep)
  local r = {}
  for f in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do r[#r + 1] = f end
  return r
end
local function sortedKeys(t, filter)
  local r = {}
  for k, v in pairs(t) do if not filter or filter(k, v) then r[#r + 1] = k end end
  table.sort(r)
  return r
end
local function flash(s, col) spMsg = { s, col or C.amber } end
local function ete(d)
  local gs = S.onGround and CFG.Vcrz or max(S.gs or S.V or 0, 20)
  local t = A.FR.rt(d / gs)
  if t >= 3600 then return fmt("%d:%02dh", floor(t / 3600), floor(t % 3600 / 60)) end
  return fmt("%d:%02d", floor(t / 60), floor(t % 60))
end
local function km(d) if d >= 10000 then return fmt("%4.0fk", d / 1000) end return fmt("%4.1fk", d / 1000) end
local function airborne() return not S.onGround end
local function go(p, s2, c) page = p; sub = s2 or 1; scroll = 0; ctx = c or {}; confirm = nil end

-- runways of an airport, sorted
local function rwysOf(apt) return sortedKeys(APTS, function(k, v) return v.apt == apt end) end
local function resolveRwy(s)
  if APTS[s] then return s end
  local l = rwysOf(s)
  if #l >= 1 then return l[1], #l > 1 end
  return nil
end
local function aptOf(id) return id and (APTS[id] and APTS[id].apt or id:match("^[^/]+")) or nil end

-- ---------------------------------------------------- temporary plan ---
local function editPlan() if not TMPY then TMPY = deep(PLAN); TMPY.name = nil end; return TMPY end
local function viewPlan() return TMPY or PLAN end
local function findId(P, id) for i, w in ipairs(P.wps) do if w.id == id then return i end end end
local function newWp(P, p)
  local w = { name = p.name, x = round(p.x), z = round(p.z), id = P.nid }
  P.nid = P.nid + 1
  return w
end
local activeId, approachItems
local function applyPlan(P)
  local oldIds = {}
  for _, w in ipairs(PLAN.wps) do oldIds[w.id] = true end
  local aid = activeId()
  for k in pairs(PLAN) do PLAN[k] = nil end
  for k, v in pairs(P) do PLAN[k] = v end
  A.savePlan()
  -- where guidance continues: the active TO waypoint, or a waypoint just inserted in front of it (becomes the new TO);
  -- a completely new route starts at its first waypoint
  local start
  if type(aid) == "number" then
    local i = findId(PLAN, aid)
    if i then
      while i > 1 and not oldIds[PLAN.wps[i - 1].id] do i = i - 1 end
      start = i
    else
      local any = false
      for _, w in ipairs(PLAN.wps) do if oldIds[w.id] then any = true end end
      if not any then
        -- a completely new route: join the leg nearest to the aircraft (fly to that leg's end point)
        local pts = {}
        for _, w in ipairs(PLAN.wps) do pts[#pts + 1] = w end
        local ap = approachItems(PLAN)
        if ap[1] then pts[#pts + 1] = ap[1] end
        local best, bi = sqrt((pts[1] and (pts[1].x - S.x) ^ 2 + (pts[1].z - S.z) ^ 2) or 0), 1
        for i = 2, #pts do
          local ax, az, bx, bz = pts[i - 1].x, pts[i - 1].z, pts[i].x, pts[i].z
          local lx, lz = bx - ax, bz - az
          local L2 = max(lx * lx + lz * lz, 1)
          local t = clamp(((S.x - ax) * lx + (S.z - az) * lz) / L2, 0, 1)
          local d = sqrt((ax + lx * t - S.x) ^ 2 + (az + lz * t - S.z) ^ 2)
          if d < best then best, bi = d, i end
        end
        start = bi
      end
    end
  end
  if not A.replan(start) then flash("APPR ACTIVE: NEXT APPR", C.tmpy) end
end
local function insertTmpy()
  if not TMPY then return end
  if TMPY.dest and not APTS[TMPY.dest] then flash("DEST RWY NOT IN DATA BASE", C.amber); return end
  if TMPY.dest ~= PLAN.dest and A.apprActive() then flash("APPR ACTIVE: DEST LOCKED"); return end
  local P = TMPY; TMPY = nil
  applyPlan(P)
  A.msg("F-PLN INSERTED")
end

-- unique generated name
local function genName(base)
  for n = 1, 99 do
    local nm = base .. n
    local used = WPDB[nm] ~= nil
    for _, w in ipairs(viewPlan().wps) do if w.name == nm then used = true end end
    if not used then return nm end
  end
  return base
end

-- scratchpad point entry:
--   NAME            waypoint, airport (first runway threshold) or PPOS
--   X/Z             coordinates (auto name)
--   APT/NN          runway threshold
--   NAME/BRG/DIST   place / bearing / distance (metres) from a known point
--   NAME/X/Z        new named point (also stored in the waypoint database)
local function parsePoint(s)
  local f = split(s, "/")
  if #f == 1 then
    local n = f[1]
    if n == "PPOS" then return { name = genName("PP"), x = S.x, z = S.z } end
    local w = WPDB[n]
    if w then return { name = n, x = w.x, z = w.z } end
    local id = resolveRwy(n)
    if id then local r = APTS[id]; return { name = n:sub(1, 7), x = r.x, z = r.z } end
    return nil, "NOT IN DATA BASE"
  elseif #f == 2 then
    local x, z = tonumber(f[1]), tonumber(f[2])
    if x and z then return { name = genName("WP"), x = x, z = z } end
    local r = APTS[s]
    if r then return { name = (f[1]:sub(1, 4) .. f[2]):sub(1, 7), x = r.x, z = r.z } end
    return nil, "FORMAT ERROR"
  elseif #f == 3 then
    local b, d = tonumber(f[2]), tonumber(f[3])
    local ref = WPDB[f[1]] or (f[1] == "PPOS" and { x = S.x, z = S.z })
    if not ref then local id = resolveRwy(f[1]); if id then ref = APTS[id] end end
    if ref and b and d then
      local r = rad(b)
      return { name = genName(f[1]:sub(1, 3)), x = ref.x + sin(r) * d, z = ref.z - cos(r) * d }
    end
    if b and d and not tonumber(f[1]) and #f[1] <= 7 then return { name = f[1], x = b, z = d, store = true } end
  end
  return nil, "FORMAT ERROR"
end
local function storePoint(p) if p.store then WPDB[p.name] = { x = round(p.x), z = round(p.z) }; A.saveWpdb() end end

-- a value outside the normal limits: refused, or with OVERRIDE a warning (the same entry again = go)
function MC.over(k, v, no, id) local e = A.FR.over(k, v, id, no); return e and e:find("AGAIN = GO", 1, true) and "DANGEROUS. AGAIN = GO" or e and e:sub(1, 24) or nil end
-- constraint entry: 140 | +140 | -140 | /90 | 90/140 | 90/+140 | CLR
local function parseCstr(s, w)
  if s == "CLR" then w.alt = nil; w.altType = nil; w.spd = nil; return true end
  local spd, alt = s:match("^(%d*)/([%+%-]?%d*)$")
  if not spd then alt = s; spd = "" end
  if spd ~= "" then
    local v = tonumber(spd); local lo, hi = A.FR.spdLo(), CFG.Vmo or 130; local e = not v and "FORMAT ERROR" or MC.over("spd", v, fmt("OUT OF RANGE: %d-%d", lo, hi)); if e then return e end
    w.spd = v
  end
  if alt and alt ~= "" then
    local sg, num = alt:match("^([%+%-]?)(%d+)$")
    local v = tonumber(num or "")
    if not v then return "FORMAT ERROR" end
    if v < min(70, S.y - CFG.gearOffset - (S.ra or 0) + 7) or v > max(230, (A.AIR and A.AIR.ceil or CFG.ceiling or 230) - 10) then return "ENTRY OUT OF RANGE" end
    w.alt = v; w.altType = (sg == "+") and "A" or ((sg == "-") and "B" or "@")
  end
  return true
end
local function cstrText(w)
  local t = ""
  if w.spd then t = tostring(w.spd) .. "/" end
  if w.alt then t = t .. ((w.altType == "A") and "+" or ((w.altType == "B") and "-" or "@")) .. w.alt
  elseif w.spd then t = t .. "---" end
  return t
end

-- approach items for display (mirrors buildRoute)
function approachItems(P)
  local rw = P.dest and APTS[P.dest]
  if not rw then return {} end
  local Ap = A.APP(rw); local dx, dz = A.rwyDir(rw)
  local r = {}
  if Ap.via == "L" or Ap.via == "R" then
    local sd = (Ap.via == "L") and -1 or 1; local rx, rz = -dz, dx
    r[#r + 1] = { name = "DWND", x = rw.x + dx * 2000 + rx * Ap.patW * sd, z = rw.z + dz * 2000 + rz * Ap.patW * sd, alt = Ap.fafAlt, kind = "pat" }
    r[#r + 1] = { name = "BASE", x = rw.x - dx * Ap.ifDist + rx * Ap.patW * sd, z = rw.z - dz * Ap.ifDist + rz * Ap.patW * sd, alt = Ap.fafAlt, kind = "pat" }
  end
  local ix, iz = A.FR.cvP(rw, Ap, Ap.ifDist); local fx, fz = A.FR.cvP(rw, Ap, Ap.fafDist)      -- (a curved final: round the bend)
  r[#r + 1] = { name = "IF", x = ix, z = iz, alt = Ap.fafAlt, kind = "if", cd = Ap.vr and Ap.ifDist }
  r[#r + 1] = { name = "FAF", x = fx, z = fz, alt = Ap.fafAlt, kind = "faf", cd = Ap.vr and Ap.fafDist, cv = Ap.vr and Ap }
  r[#r + 1] = { name = P.dest, x = rw.x, z = rw.z, alt = rw.elev, kind = "rwy", cd = Ap.vr and 0, cv = Ap.vr and Ap }
  return r
end

-- along-route remaining distance (active guidance route)
local function routeRemaining()
  local R, li = F.ROUTE()
  if not R or #R < 2 or M.lat ~= "LNAV" and M.lat ~= "LOC" then return nil end
  local d, lx, lz = 0, S.x, S.z
  for k = li, #R do d = d + sqrt((R[k].x - lx) ^ 2 + (R[k].z - lz) ^ 2); lx, lz = R[k].x, R[k].z end
  return d
end
function activeId()
  local R, li = F.ROUTE()
  if M.lat ~= "LNAV" and M.lat ~= "LOC" then return nil end
  local cur = R and R[li]
  if cur and cur.kind == "hold" then cur = R[li + 1] or cur end   -- "circle here" stands in front of the active leg
  if not cur then return nil end
  return cur.id or cur.kind
end

-- number entry helper
-- heights that make sense here: above the ground where the plane stands, below the plane's ceiling
local function CLO() return round(S.y - CFG.gearOffset - (S.ra or 0) + 27) end
local function CHI() return round((A.AIR and A.AIR.ceil or CFG.ceiling or 230) - 10) end
local function numEntry(s, lo, hi, set)
  if s == "" then return nil end
  local v = tonumber(s)
  if not v then return "FORMAT ERROR" end
  if v < lo or v > hi then return "ENTRY OUT OF RANGE" end
  set(v)
  return true
end
local function confirmed(key)
  if confirm and confirm.k == key and os.clock() - confirm.t < 6 then confirm = nil; return true end
  confirm = { k = key, t = os.clock() }
  return false
end
local function conf(key, text) return (confirm and confirm.k == key) and { { text .. "*", C.amber } } or text end

-- --------------------------------------------------------------- pages ---
local P = {}

function P.INIT()
  local pl = PLAN
  local destApt = aptOf(pl.dest)
  return { title = "INIT", rows = {
    { ll = "CO RTE", dl = pl.name and { { pl.name, C.sel } } or { { "__________", C.amber } },
      onL = function(s)
        if s == "" then go("RTES"); return end
        if not ROUTES[s] then return "NOT IN DATA BASE" end
        MC.loadRoute(s); return true
      end,
      lr = "FROM/TO", dr = { { (pl.orig or "____") .. "/" .. (destApt or "____"), (pl.orig and destApt) and C.sel or C.amber } },
      onR = function(s)
        local o, d = s:match("^([%w]*)/([%w/]*)$")
        if not o then return "FORMAT ERROR" end
        local tp = airborne() and editPlan() or pl
        if o ~= "" then tp.orig = o end
        if d ~= "" then
          local id, many = resolveRwy(d)
          if not id then return "NOT IN DATA BASE" end
          tp.dest = id
          if many then go("ARR", 1, { apt = aptOf(id) }); flash("SELECT ARR RWY", C.comp) end
        end
        if tp == pl then A.savePlan() end
        return true
      end },
    { lr = "DEST RWY", dr = { { pl.dest or "---", pl.dest and C.comp or C.dim } },
      onR = function(s)
        if s == "" then if destApt then go("ARR", 1, { apt = destApt }) end; return end
        local id = APTS[s] and s or (destApt and APTS[destApt .. "/" .. s] and destApt .. "/" .. s)
        if not id then return "NOT IN DATA BASE" end
        local tp = airborne() and editPlan() or pl
        tp.dest = id; if tp == pl then A.savePlan() end
        return true
      end },
    { ll = "CRZ ALT", dl = { { tostring(pl.crz or CFG.crzAlt), C.sel } },
      onL = function(s) return numEntry(s, CLO(), CHI(), function(v) pl.crz = v; A.savePlan() end) end,
      lr = "CRZ SPD", dr = { { MC.perf("Vcrz"), C.sel } }, onR = function(s) return MC.perfSet("Vcrz", s) end },
    { ll = "WPTS / DIST", dl = { { fmt("%d  %s", #pl.wps, km(MC.planLength(pl))), C.comp } } },
    { ll = "PPOS  X / Z", dl = { { fmt("%d / %d", round(S.x), round(S.z)), C.comp } },
      lr = "ALT / RA", dr = { { fmt("%d / %d", round(S.y), round(S.ra)), C.comp } } },
    { dl = "<ROUTES", onL = function() go("RTES") end, dr = "F-PLN>", onR = function() go("FPLN") end },
  } }
end

function MC.planLength(pl)
  local d, lx, lz = 0, nil, nil
  local pts = {}
  if pl.orig then local id = resolveRwy(pl.orig); if id then pts[1] = APTS[id] end end
  for _, w in ipairs(pl.wps) do pts[#pts + 1] = w end
  for _, w in ipairs(approachItems(pl)) do pts[#pts + 1] = w end
  for _, p in ipairs(pts) do
    if lx then d = d + sqrt((p.x - lx) ^ 2 + (p.z - lz) ^ 2) end
    lx, lz = p.x, p.z
  end
  return d
end

function P.FPLN()
  local pl = viewPlan()
  local tm = TMPY ~= nil
  local items = {}
  local aid = (not tm) and activeId() or nil
  local actIdx = nil
  if aid then
    if type(aid) == "number" then actIdx = findId(pl, aid) elseif aid ~= "ppos" and aid ~= "dep" then actIdx = #pl.wps + 1 end
  end
  -- leg reference point
  local px, pz = S.x, S.z
  local oname = "PPOS"
  if S.onGround then
    -- on the ground: the airport we are standing at (nearest runway within 3 km), else the entered origin
    local bd, bid = 3000, nil
    for id, r in pairs(APTS) do local d = sqrt((r.x - S.x) ^ 2 + (r.z - S.z) ^ 2); if d < bd then bd, bid = d, id end end
    if bid then oname = APTS[bid].apt or bid elseif pl.orig then oname = pl.orig end
  end
  items[#items + 1] = { kind = "orig", name = oname, x = px, z = pz }
  for i, w in ipairs(pl.wps) do items[#items + 1] = { kind = "wp", i = i, w = w, name = w.name, x = w.x, z = w.z } end
  local appIdx = #items + 1
  for _, a in ipairs(approachItems(pl)) do items[#items + 1] = { kind = "app", a = a, name = a.name, x = a.x, z = a.z } end
  items[#items + 1] = { kind = "end" }
  scroll = clamp(scroll, 0, max(0, #items - 5))
  local rows = {}
  for r = 1, 5 do
    local it = items[scroll + r]
    local prev = items[scroll + r - 1]
    local row = {}
    if it then
      if it.kind == "end" then
        row.dl = { { "----- END OF F-PLN -----", C.comp } }
      else
        local col = tm and C.tmpy or C.comp
        local seq = false
        if it.kind == "wp" and actIdx then
          if it.i < actIdx then seq = true elseif it.i == actIdx then col = C.act end
        elseif it.kind == "app" and actIdx and actIdx == #pl.wps + 1 and type(aid) == "string" and it.a.kind == aid then col = C.act end
        if it.kind == "orig" then col = C.title end
        if seq then col = C.dim end
        if prev and prev.x and it.x then
          local dx, dz = it.x - prev.x, it.z - prev.z
          local d = sqrt(dx * dx + dz * dz)
          local c = (deg(atan2(dx, -dz)) % 360)
          row.ll = fmt("C%03d %s", round(c) % 360, km(d))
        elseif it.kind == "orig" then row.ll = "FROM" end
        row.dl = { { it.name or "", col } }
        if it.kind == "wp" and it.w.hold then row.dl[2] = { " H" .. (it.w.hold.turn == "L" and "L" or "R"), C.cstr } end
        if it.kind == "wp" then
          local t = cstrText(it.w)
          row.dr = { { t ~= "" and t or "-----", t ~= "" and C.cstr or C.dim } }
        elseif it.kind == "app" then
          row.dr = { { (it.a.kind == "rwy") and fmt("%4d", it.a.alt) or ("@" .. round(it.a.alt)), C.cstr } }
          if it.a.kind == "if" then row.lr = "APPR" end
        end
      end
      row.onL = function(s)
        if it.kind == "wp" then
          if s == "" then go("LATREV", 1, { id = it.w.id }); return end
          local ep = editPlan()
          local idx = findId(ep, it.w.id)
          if s == "CLR" then if idx then table.remove(ep.wps, idx) end; return true end
          local p, e = parsePoint(s); if not p then return e end
          storePoint(p)
          table.insert(ep.wps, idx or (#ep.wps + 1), newWp(ep, p))
          return true
        elseif it.kind == "app" or it.kind == "end" then
          if s == "" then if it.kind == "app" then go("ARR", 1, { apt = aptOf(pl.dest) }) end; return end
          if s == "CLR" then return "NOT ALLOWED" end
          local ep = editPlan()
          local p, e = parsePoint(s); if not p then return e end
          storePoint(p)
          ep.wps[#ep.wps + 1] = newWp(ep, p)
          return true
        elseif it.kind == "orig" then
          if s == "" then return end
          if s == "CLR" then return "NOT ALLOWED" end
          local ep = editPlan()
          local p, e = parsePoint(s); if not p then return e end
          storePoint(p)
          table.insert(ep.wps, 1, newWp(ep, p))
          return true
        end
      end
      row.onR = function(s)
        if it.kind ~= "wp" then return (s == "") and nil or "NOT ALLOWED" end
        if s == "" then go("LATREV", 1, { id = it.w.id }); return end
        local ep = editPlan()
        local w = ep.wps[findId(ep, it.w.id) or 0]
        if not w then return "NOT ALLOWED" end
        return parseCstr(s, w)
      end
    end
    rows[r] = row
  end
  if tm then
    rows[6] = { dl = { { "<ERASE", C.amber } }, onL = function() TMPY = nil end,
      dr = { { "INSERT*", C.amber } }, onR = function() insertTmpy() end, ll = "", lr = "" }
  else
    local rem = routeRemaining() or MC.planLength(pl)
    rows[6] = { ll = "DEST", dl = { { pl.dest or "----", pl.dest and C.comp or C.amber } }, lr = "DIST   TIME",
      dr = { { pl.dest and fmt("%s %s", km(rem), ete(rem)) or "", C.comp } },
      onL = function(s)
        if s == "" then if pl.dest then go("ARR", 1, { apt = aptOf(pl.dest) }) end; return end
        local id, many = resolveRwy(s); if not id then return "NOT IN DATA BASE" end
        editPlan().dest = id
        if many then go("ARR", 1, { apt = aptOf(id) }) end
        return true
      end }
  end
  return { title = (tm and "TMPY " or "") .. "F-PLN" .. (pl.name and ("  " .. pl.name) or ""), tcol = tm and C.tmpy or C.title,
    rows = rows, scroll = #items > 5 }
end

function P.LATREV()
  local pl = viewPlan()
  local idx = findId(pl, ctx.id)
  if not idx then go("FPLN"); return P.FPLN() end
  local w = pl.wps[idx]
  return { title = "LAT REV FROM " .. w.name, rows = {
    { dl = airborne() and "<DIR TO" or { { "<DIR TO", C.dim } }, onL = function() return MC.dirTo(ctx.id) end,
      lr = "NEXT WPT", dr = { { "[      ]", C.sel } },
      onR = function(s)
        if s == "" then return end
        local p, e = parsePoint(s); if not p then return e end
        storePoint(p)
        local ep = editPlan(); local i = findId(ep, ctx.id)
        table.insert(ep.wps, (i or #ep.wps) + 1, newWp(ep, p)); go("FPLN"); return true
      end },
    { dl = "<DELETE", onL = function()
        local ep = editPlan(); local i = findId(ep, ctx.id); if i then table.remove(ep.wps, i) end; go("FPLN")
      end,
      lr = "NEW DEST", dr = { { "[      ]", C.sel } },
      onR = function(s)
        if s == "" then return end
        local id, many = resolveRwy(s); if not id then return "NOT IN DATA BASE" end
        local ep = editPlan(); local i = findId(ep, ctx.id)
        for k = #ep.wps, (i or 0) + 1, -1 do table.remove(ep.wps, k) end
        ep.dest = id
        if many then go("ARR", 1, { apt = aptOf(id) }) else go("FPLN") end
        return true
      end },
    { lr = "CONSTRAINT", dr = { { cstrText(w) ~= "" and cstrText(w) or "[   ]/[   ]", C.cstr } },
      onR = function(s)
        if s == "" then return end
        local ep = editPlan(); local ww = ep.wps[findId(ep, ctx.id) or 0]
        if not ww then return "NOT ALLOWED" end
        return parseCstr(s, ww)
      end },
    { dl = w.hold and { { "<HOLD", C.cstr } } or "<HOLD", onL = function() go("HOLD", 1, { id = ctx.id }) end,
      ll = w.hold and fmt("%03d %s", w.hold.crs, w.hold.turn == "L" and "LEFT" or "RIGHT") or nil },
    { ll = "STORE WPT", dl = { { "[      ]", C.sel } },
      onL = function(s)
        if s == "" or #s > 7 or s:find("/") then return (s == "") and nil or "FORMAT ERROR" end
        WPDB[s] = { x = w.x, z = w.z }; A.saveWpdb(); flash("STORED " .. s, C.comp); return true
      end },
    { dl = "<RETURN", onL = function() go("FPLN") end,
      lr = "BRG / DIST", dr = { { fmt("%03d / %s", round(deg(atan2(w.x - S.x, -(w.z - S.z)))) % 360, km(sqrt((w.x - S.x) ^ 2 + (w.z - S.z) ^ 2))), C.comp } } },
  } }
end

function P.HOLD()
  local pl = viewPlan()
  local idx = findId(pl, ctx.id)
  if not idx then go("FPLN"); return P.FPLN() end
  local w = pl.wps[idx]
  local h = w.hold
  local prev = pl.wps[idx - 1] or { x = S.x, z = S.z }
  local arr = (abs(prev.x - w.x) + abs(prev.z - w.z) < 1) and round(S.trk or S.hdg) or round(deg(atan2(w.x - prev.x, -(w.z - prev.z))))
  arr = arr % 360
  local function edit(fn)
    local ep = editPlan(); local ww = ep.wps[findId(ep, ctx.id) or 0]
    if not ww then return "NOT ALLOWED" end
    ww.hold = ww.hold or { crs = arr, turn = "R", legT = 60 }
    return fn(ww.hold)
  end
  local active = M.hold and M.hold.id == w.id and TMPY == nil
  local entry = "---"
  if h then
    local xs = wrap180(arr - h.crs) * ((h.turn == "L") and -1 or 1)
    entry = (xs >= -70 and xs <= 110) and "DIRECT" or ((xs > 110) and "TEARDROP" or "PARALLEL")
  end
  local rows = {
    { ll = "INB CRS", dl = h and { { fmt("%03d", h.crs), C.sel } } or { { "[   ]", C.amber } },
      onL = function(s2)
        if s2 == "" then return edit(function() return true end) end
        return numEntry(s2, 0, 360, function(v) edit(function(hh) hh.crs = round(v) % 360 end) end)
      end,
      lr = "TURN", dr = h and { { (h.turn == "L") and "LEFT" or "RIGHT", C.sel } } or nil,
      onR = function(s2)
        if s2 ~= "" and s2 ~= "L" and s2 ~= "R" then return "FORMAT ERROR" end
        return edit(function(hh) hh.turn = (s2 ~= "" and s2) or ((hh.turn == "L") and "R" or "L"); return true end)
      end },
    { ll = "LEG", dl = h and { { h.legD and fmt("%d M", h.legD) or fmt("%.1f MIN", (h.legT or 60) / 60), C.sel } } or nil,
      onL = function(s2)
        if s2 == "" then return end
        local d = s2:match("^/(%d+)$")
        if d then return numEntry(d, 2000, 20000, function(v) edit(function(hh) hh.legD = round(v); hh.legT = nil end) end) end
        return numEntry(s2, 0.5, 5, function(v) edit(function(hh) hh.legT = round(v * 60); hh.legD = nil end) end)
      end,
      lr = "LAPS", dr = h and { { h.laps and tostring(h.laps) or "MAN EXIT", C.sel } } or nil,
      onR = function(s2)
        if s2 == "CLR" then return edit(function(hh) hh.laps = nil; return true end) end
        return numEntry(s2, 1, 20, function(v) edit(function(hh) hh.laps = round(v) end) end)
      end },
    h and h.area and { ll = "AREA W/L/GAP", dl = { { fmt("%d/%d/%d", h.area.w, h.area.l, h.area.s), C.sel } } } or { ll = "HOLD ALT", dl = h and { { h.alt and tostring(h.alt) or "-----", h.alt and C.sel or C.dim } } or nil,
      onL = function(s2)
        if s2 == "CLR" then return edit(function(hh) hh.alt = nil; return true end) end
        return numEntry(s2, CLO(), CHI(), function(v) edit(function(hh) hh.alt = round(v) end) end)
      end,
      lr = h and h.orb and "RADIUS M" or "ENTRY", dr = { { h and h.orb and tostring(h.orb) or entry, h and h.orb and C.sel or C.comp } }, onR = h and function(s2)      -- (a radius: round the waypoint instead of over it; CLR = over it)
        if s2 == "" then return end
        if s2 == "CLR" then return edit(function(hh) hh.orb = nil; hh.turn = hh.turn or "R"; hh.legT = hh.legT or 60; return true end) end
        return numEntry(s2, 50, 30000, function(v) edit(function(hh) hh.orb = round(v) end) end) end },
    active and { ll = "STATUS", dl = { { fmt("%s LAP %d", M.hold.st, M.hold.lap + 1), C.act } },
      lr = M.holdExit and "EXITING" or "", dr = { { M.holdExit and "RESUME*" or "IMM EXIT*", C.amber } },
      onR = function() F.cmd(M.holdExit and "hold resume" or "hold exit") end } or {},
    h and { dl = "<DELETE HOLD", onL = function() return edit(function(hh) local ep = editPlan(); ep.wps[findId(ep, ctx.id)].hold = nil; return true end) end } or
      { ll = "L1 = CREATE HOLD" },
    { dl = "<RETURN", onL = function() go("FPLN") end },
  }
  if TMPY then rows[6].dr = { { "INSERT*", C.amber } }; rows[6].onR = function() insertTmpy() end end
  return { title = "HOLD AT " .. w.name, tcol = TMPY and C.tmpy or C.title, rows = rows }
end

function MC.dirTo(id)
  if not airborne() then return "NOT IN FLIGHT" end
  TMPY = nil
  local back = "FPLN"
  if id == "FAF" then F.cmd("dir FAF"); go(back); return end
  local i = findId(PLAN, id)
  if not i then return "NOT ALLOWED" end
  F.cmd("dir " .. i); go(back)
end

function P.DIR()
  local rows = {}
  rows[1] = { ll = "DIR TO", dl = { { "[      ]", C.sel } },
    onL = function(s)
      if s == "" then return end
      if not airborne() then return "NOT IN FLIGHT" end
      for _, w in ipairs(PLAN.wps) do if w.name == s then MC.dirTo(w.id); return true end end
      if s == "FAF" then MC.dirTo("FAF"); return true end
      local p, e = parsePoint(s); if not p then return e end
      storePoint(p)
      -- not in the plan: becomes the new TO waypoint ahead of the active one
      TMPY = nil
      local cur = activeId()
      local idx = (type(cur) == "number") and findId(PLAN, cur) or (#PLAN.wps + 1)
      local nw = newWp(PLAN, p)
      table.insert(PLAN.wps, idx, nw); A.savePlan()
      MC.dirTo(nw.id)
      return true
    end }
  local list = {}
  local aid = activeId()
  local start = (type(aid) == "number") and (findId(PLAN, aid) or 1) or 1
  for i = start, #PLAN.wps do list[#list + 1] = { name = PLAN.wps[i].name, id = PLAN.wps[i].id } end
  if PLAN.dest then list[#list + 1] = { name = "FAF", id = "FAF" } end
  scroll = clamp(scroll, 0, max(0, #list - 4))
  for r = 2, 5 do
    local it = list[scroll + r - 1]
    if it then rows[r] = { dl = { { "<" .. it.name, C.comp } }, onL = function() return MC.dirTo(it.id) end } end
  end
  rows[6] = { ll = airborne() and "" or "NOT IN FLIGHT" }
  return { title = "DIR TO", rows = rows, scroll = #list > 4 }
end

function P.PROG()
  local ph = M.phase
  if ph == "AIR" then ph = (M.vph or "CRZ") end
  local rem = routeRemaining()
  local hT, op = NAV.hTgt, A.FR.fastCrz()
  local rows = {
    { ll = op and fmt("CRZ OPT%d", op.y) or "CRZ", dl = { { tostring(PLAN.crz or CFG.crzAlt), C.sel } },      -- OPT = where it flies fastest; typing OPT takes it
      onL = function(s) if tostring(s):upper() == "OPT" and op then F.cmd("crz fast"); return true end return numEntry(s, CLO(), CHI(), function(v) F.cmd("crz " .. v) end) end,
      lr = "VNAV TGT", dr = { { hT and tostring(round(hT)) or "---", C.comp } } },
    { ll = "TO", dl = { { NAV.wpName ~= "" and NAV.wpName or "---", C.act } }, lr = "DIST   ETE",
      dr = { { (M.lat == "LNAV" or M.lat == "LOC") and fmt("%s %s", km(NAV.wpDist or 0), ete(NAV.wpDist or 0)) or "", C.comp } } },
    { ll = "DEST", dl = { { PLAN.dest or "---", C.comp } }, lr = "DIST   ETE",
      dr = { { rem and fmt("%s %s", km(rem), ete(rem)) or "", C.comp } } },
    { ll = "XTK", dl = { { (M.lat == "LNAV" or M.lat == "LOC") and fmt("%+dm", round(NAV.xtk or 0)) or "---", C.comp } },
      lr = "VDEV", dr = { { hT and fmt("%+dm", round(S.y - hT)) or "---", C.comp } } },
    { ll = (M.vert == "GS") and "GS DEV" or "TOD IN", dl = { { (M.vert == "GS") and fmt("%+.1fm", NAV.gsDev or 0)
      or ((NAV.todDist and rem and rem - NAV.todDist > 0) and km(rem - NAV.todDist) or "---"), C.comp } },
      lr = "SPD TGT", dr = { { tostring(round(M.spdSel or 0)) .. (M.spdSelMode and " SEL" or ""), C.comp } } },
    { ll = "LIFT K/PRES", dl = { { fmt("%d / %.2f", round(CFG.liftN or 0), S.press or 0), C.comp } },
      lr = "HYD / FLAP", dr = { { (F.FUEL.hydOk and "OK" or "FAIL") .. " / " .. tostring(A.flap()), F.FUEL.hydOk and C.comp or C.amber } } },
  }
  return { title = "PROG " .. ph, tcol = C.comp, rows = rows }
end

local PERF1 = { { "VR", "Vr" }, { "V2", "V2" }, { "CLB SPD", "Vclb" }, { "CRZ SPD", "Vcrz" }, { "DES SPD", "Vdes" } }
local PERF1R = { { "CLB FPA", "climbFpa" }, { "DES FPA", "descFpa" }, { "MAX BANK", "maxBank" }, { "DEF CRZ ALT", "crzAlt" }, { "APPR SPD", "Vapp" } }
MC.PF = { Vclb = "vClb", Vcrz = "vCrz", Vdes = "vDes" }
function MC.perf(k)      -- the value in use, as text
  local FR = A.FR; local w = MC.PF[k]; if w then return tostring(round(FR.spdOf(w) or CFG[k])) end
  if k == "Vapp" then return tostring(round(FR.nrm.Vapp + (FR.set.dVapp or 0) - (FR.lfSub or 0))) end
  return tostring(CFG[k])
end
function MC.perfCol(k)      -- red: only OVERRIDE allows it
  local FR, w = A.FR, MC.PF[k]; if k == "crzAlt" then return C.sel end
  local v; if k == "Vapp" then w, v = "dVapp", FR.set.dVapp elseif w then v = FR.set[w] elseif k == "maxBank" then v = CFG.maxBank else v = FR.set[k] end
  return MC.bad(w or k, v) and C.bad or C.sel
end
function MC.perfLim(k)      -- what this aircraft can fly, not what the first one could
  local FR = A.FR; if MC.PF[k] then return FR.spdLo(), round(CFG.Vmo or 130) end
  local q = FR.TOS[k]; if q then return round(FR.nrm[k] * q[2]), round(FR.nrm[k] * q[3]) end
  q = FR.ANG[k]; if q then return q[2], q[3] end
  if k == "maxBank" then return min(15, FR.nrm.bank), FR.bankTop() elseif k == "crzAlt" then return CLO(), max(CHI(), CLO()) end
  local lo, hi = FR.vapLim(); local n = round(FR.nrm.Vapp - (FR.lfSub or 0)); return n + lo, n + hi
end
function MC.perfSet(k, s)      -- the same settings as in Easy mode; CLR = automatic
  if s == "" then return nil end
  local FR = A.FR; local v = tonumber(s); if s ~= "CLR" and not v then return "FORMAT ERROR" end
  if v and FR.first and (MC.PF[k] or k == "Vapp") then return "FIRST FLIGHT: AUTOMATIC" end      -- (how fast it must be is not known yet: 77 was taken for one that flies at 16)
  if v then local lo, hi = MC.perfLim(k); local no = fmt("OUT OF RANGE: %g-%g", lo, hi)
    if k == "crzAlt" then if v < lo or v > hi then return no end
    elseif v < lo or v > hi then local e = MC.over(k == "Vapp" and "dVapp" or MC.PF[k] or k, k == "Vapp" and v - round(FR.nrm.Vapp - (FR.lfSub or 0)) or v, no); if e then return e end end end
  if k == "maxBank" then F.cmd("bank " .. (v or "auto"))
  elseif k == "crzAlt" then if not v then return "NOT ALLOWED" end; CFG.crzAlt = v; A.savePerf()
  elseif k == "Vapp" then local d = v and v - round(FR.nrm.Vapp - (FR.lfSub or 0)); if d == 0 then d = nil end; local m = FR.setFly("dVapp", d); if FR.set.dVapp ~= d then return FR.late() and "TOO LATE: ON FINAL" or tostring(m):sub(1, 24) end
  else local w = MC.PF[k] or k; if v and FR.TOS[k] then v = round(v) end; local m = tostring(FR.setFly(w, v)); if m:find("^ONLY BEFORE") then return "ONLY BEFORE THE TAKEOFF" elseif m:find("^FIRST FLIGHT") then return "FIRST FLIGHT: AUTOMATIC" end end
  return true
end
function MC.sk(k) if k ~= "crzAlt" then return k == "Vapp" and "dVapp" or MC.PF[k] or k end end
function P.PERF()
  if sub == 2 then return P.PERFAPPR() end
  local rows = {}
  for i = 1, 5 do
    local l, r = PERF1[i], PERF1R[i]
    rows[i] = { ll = l[1], dl = MC.sd({ { MC.perf(l[2]), MC.perfCol(l[2]) } }, MC.sk(l[2])), onL = function(s) return MC.perfSet(l[2], s) end,
      lr = r[1], dr = MC.sd({ { MC.perf(r[2]), MC.perfCol(r[2]) } }, MC.sk(r[2]), nil, true), onR = function(s) return MC.perfSet(r[2], s) end }
  end
  local m, thin = A.FR.msa(); local top = (A.FR.terr or {}).top      -- the terrain line: no ground on this server is higher; CLR = flat
  rows[6] = { ll = "TERRAIN LINE", dl = { { top and tostring(top) or ((A.FR.terr or {}).kind == "flat" and "FLAT" or "[   ]"), top and C.sel or C.amber }, { m and " MSA" .. m or "", thin and C.amber or C.comp } },
    onL = function(s) if s == "CLR" then F.cmd("terrain off"); return true end; return numEntry(s, -64, 2000, function(v) F.cmd("terrain " .. v) end) end,
    dr = "APPR>", onR = function() sub = 2 end }
  return { title = "PERF SPEEDS", rows = rows, pages = "1/2" }
end

function P.PERFAPPR()
  local id = ctx.rwy or PLAN.dest
  local rw = id and APTS[id]
  if not rw then return { title = "PERF APPR", rows = { {}, { dl = { { "NO DEST RUNWAY", C.amber } } }, {}, {}, {}, { dl = "<SPEEDS", onL = function() sub = 1 end } }, pages = "2/2" } end
  local Ap = A.APP(rw)
  rw.app = rw.app or {}
  local locked = (id == PLAN.dest) and A.apprActive()
  local function setp(k, s, lo, hi)
    if s == "" then return end
    if locked then return "APPR ACTIVE: LOCKED" end
    if s == "CLR" then rw.app[k] = nil; A.saveApts(); if id == PLAN.dest then A.replan() end; return true end
    local lim = A.APPLIM[k] or { lo, hi }; local n = tonumber(s)
    if n and A.FR.RKA[k] and (A.FR.ov(k) or k == "ifDist") then lim = { A.FR.lim(k, id) } end
    if n and A.FR.RKA[k] and (n < lim[1] or n > lim[2]) then local e = MC.over(k, n, "ENTRY OUT OF RANGE", id); if e then return e end; lim = { n, n } end
    return numEntry(s, lim[1], lim[2], function(v)
      rw.app[k] = v
      A.saveApts(); if id == PLAN.dest then A.replan() end
    end)
  end
  local function v(k, f, right) return MC.sd({ { fmt(f or "%s", f == "%d" and tonumber(Ap[k]) and round(Ap[k]) or Ap[k]), rw.app[k] and (MC.bad(k, rw.app[k], id) and C.bad or C.sel) or C.comp } }, k, id, right) end
  local viaTxt = ({ STR = "STRAIGHT IN", L = "LEFT PATTERN", R = "RIGHT PATTERN" })[Ap.via] or Ap.via
  return { title = "PERF APPR " .. id, tcol = locked and C.amber or C.title, pages = "2/2", rows = {
    { ll = "GS ANGLE", dl = v("gs", "%.1f"), onL = function(s) return setp("gs", s) end,
      lr = "ARRIVAL VIA", dr = { { viaTxt, C.sel } },
      onR = function(s)
        if locked then return "APPR ACTIVE: LOCKED" end
        local nxt = ({ STR = "L", L = "R", R = "STR" })[Ap.via] or "STR"
        if s == "L" or s == "R" or s == "STR" then nxt = s elseif s ~= "" then return "FORMAT ERROR" end
        rw.app.via = (nxt ~= "STR") and nxt or nil; A.saveApts()
        if id == PLAN.dest and not A.replan() then flash("APPR ACTIVE: NEXT APPR", C.tmpy) end
        return s ~= "" or nil
      end },
    { ll = "FAF HT AGL", dl = v("fafAgl", "%d"), onL = function(s) return setp("fafAgl", s) end,
      lr = "PATT WIDTH", dr = v("patW", "%d", true), onR = function(s) return setp("patW", s) end },
    { ll = "IF DISTANCE", dl = v("ifDist", "%d"), onL = function(s) return setp("ifDist", s) end,
      lr = "MISSED APPR", dr = { { (Ap.side == "L" and "LEFT" or "RIGHT") .. " TURN", C.sel } },
      onR = function(s)
        if s ~= "" and s ~= "L" and s ~= "R" then return "FORMAT ERROR" end
        rw.app.side = (s ~= "" and s) or ((Ap.side == "L") and "R" or "L"); A.saveApts(); return s ~= "" or nil
      end },
    { ll = "TCH", dl = v("tch", "%d"), onL = function(s) return setp("tch", s) end,
      lr = "MA ALT", dr = { { rw.app.maAlt and tostring(rw.app.maAlt) or "AUTO", rw.app.maAlt and C.sel or C.comp } },
      onR = function(s) return setp("maAlt", s) end },
    { ll = "AIM POINT", dl = MC.sd({ { fmt("%d", A.FR.tdOf(Ap)), rw.app.aim and (MC.bad("aim", rw.app.aim, id) and C.bad or C.sel) or C.comp } }, "aim", id), onL = function(s) return setp("aim", s) end,
      lr = "ELEV / CRS", dr = { { fmt("%d / %.1f", rw.elev, rw.crs), C.sel } },
      onR = function(s)
        if locked and s ~= "" then return "APPR ACTIVE: LOCKED" end
        local e, c = s:match("^(%d*)/?([%d%.]*)$")
        if not e or s == "" then return (s == "") and nil or "FORMAT ERROR" end
        if e ~= "" then local ev = tonumber(e); if ev < -64 or ev > 2000 then return "ENTRY OUT OF RANGE" end; rw.elev = ev end
        if c ~= "" then local cv = tonumber(c); if not cv or cv < 0 or cv >= 360 then return "ENTRY OUT OF RANGE" end; rw.crs = cv end
        A.saveApts(); if id == PLAN.dest then A.replan() end; return true
      end },
    { ll = "FAF ALT/DST", dl = { { fmt("%d / %s", round(Ap.fafAlt), km(Ap.fafDist)), C.comp } },
      lr = "MA HOLD", dr = { { (not rw.app.maHold or rw.app.maHold == 0) and "OFF" or ((rw.app.maHold == "H") and "MAN EXIT" or (rw.app.maHold .. " LAP")), C.sel } },
      onR = function(s)
        local v
        if s == "" then v = ({ [0] = 1, [1] = "H", H = 0 })[rw.app.maHold or 0] or 0
        elseif s == "H" then v = "H" elseif s == "CLR" then v = 0
        else v = tonumber(s); if not v or v < 0 or v > 9 then return "ENTRY OUT OF RANGE" end; v = floor(v) end
        rw.app.maHold = (v ~= 0) and v or nil; A.saveApts(); return s ~= "" or nil
      end },
  } }
end

function P.DATA()
  return { title = "DATA INDEX", rows = {
    { dl = "<WAYPOINTS", onL = function() go("WPTS") end, dr = "POSITION>", onR = function() go("POS") end },
    { dl = "<RUNWAYS", onL = function() go("RWYS") end },
    { dl = "<STORED ROUTES", onL = function() go("RTES") end },
    { dl = "<APPR (DEST RWY)", onL = function() go("PERF", 2) end },
    { dr = { { "EASY MODE>", C.sel } }, onR = function() MC.setEasy(true) end },
    { ll = "FMS " .. A.VERSION, dl = { { fmt("%d WPT %d RWY %d RTE", #sortedKeys(WPDB), #sortedKeys(APTS), #sortedKeys(ROUTES)), C.comp } } },
  } }
end

function P.POS()
  return { title = "POSITION MONITOR", rows = {
    { ll = "X / Z", dl = { { fmt("%d / %d", round(S.x), round(S.z)), C.comp } } },
    { ll = "ALT / RA", dl = { { fmt("%d / %d", round(S.y), round(S.ra)), C.comp } }, lr = "HDG / TRK",
      dr = { { fmt("%03d / %03d", round(S.hdg) % 360, round(S.trk) % 360), C.comp } } },
    { ll = "GS / AIR P", dl = { { fmt("%.1f / %.2f", S.gs or 0, S.press or 0), C.comp } } },
    { ll = "STORE PPOS", dl = { { "[      ]", C.sel } },
      onL = function(s)
        if s == "" then return end
        if #s > 7 or s:find("/") then return "FORMAT ERROR" end
        WPDB[s] = { x = round(S.x), z = round(S.z) }; A.saveWpdb(); flash("STORED " .. s, C.comp); return true
      end },
    { ll = "RWY AT PPOS", dl = { { "[APT]", C.sel } }, onL = function(s) return MC.newRwy(s) end },
    { dl = "<RETURN", onL = function() go("DATA") end },
  } }
end

function MC.newRwy(s)
  if s == "" then return end
  local f = split(s, "/")
  if #f >= 5 then   -- APT/X1/Z1/X2/Z2[/ELEV]: both runway ends -> both directions, with length
    local ok, id = A.saveRwyEnds(f[1], tonumber(f[2]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5]), tonumber(f[6] or ""))
    if not ok then return id end
    local Ap = A.APP(APTS[id])
    flash(Ap.tooShort and fmt("TOO SHORT: LDG NEEDS %dM", Ap.needS) or ok:sub(1, 24), Ap.tooShort and C.amber or C.comp)
    return true
  end
  if not S.onGround then return "ON GROUND ONLY" end
  if #f > 2 or #f[1] == 0 or #f[1] > 6 then return "FORMAT ERROR" end
  F.cmd("rwy set " .. s); return true
end

-- the search of every list: what contains q, names that begin with it first; otherwise the order stays
function MC.match(q, L, name)
  if q == "" then return L end
  local a, b = {}, {}; q = q:upper()
  for _, v in ipairs(L) do local i = tostring(name and name(v) or v):upper():find(q, 1, true); if i == 1 then a[#a + 1] = v elseif i then b[#b + 1] = v end end
  for _, v in ipairs(b) do a[#a + 1] = v end
  return a
end
local function listPage(title, keys, rowFn, row6)
  -- what stands in the scratchpad searches the list. Nothing found: the whole list, so that a new name can be typed as before
  local q = not spMsg and sp:match("^[%w%-]+$") and sp ~= "CLR" and sp or ""
  local hit = q ~= "" and MC.match(q, keys) or {}
  if q ~= MC.lq then scroll = q ~= "" and 0 or scroll; MC.lq = q end
  if #hit > 0 then
    title = fmt("%s %d/%d", title, #hit, #keys); keys = hit; local fn0 = rowFn
    rowFn = function(k) local r = fn0(k); for _, o in ipairs({ "onL", "onR" }) do local f = r[o]; if f then r[o] = function(s) if s == q then sp = ""; s = "" end; return f(s) end end end; return r end
  end
  scroll = clamp(scroll, 0, max(0, #keys - 5))
  local rows = {}
  for r = 1, 5 do
    local k = keys[scroll + r]
    if k then rows[r] = rowFn(k) end
  end
  rows[6] = row6
  return { title = title, rows = rows, scroll = #keys > 5 }
end

function P.WPTS()
  return listPage("WAYPOINTS", sortedKeys(WPDB), function(k)
    local w = WPDB[k]
    local function on(s)
      if s == "" then sp = k; spMsg = nil; return end
      if s == "CLR" then WPDB[k] = nil; A.saveWpdb(); return true end
      return "NOT ALLOWED"
    end
    return { dl = { { k, C.comp } }, dr = { { fmt("%d/%d", w.x, w.z), C.comp } }, onL = on, onR = on }
  end, { ll = "NEW WPT", dl = { { "[NAME/X/Z]", C.sel } },
    onL = function(s)
      if s == "" then return end
      local f = split(s, "/")
      if #f == 1 and #s <= 7 then WPDB[s] = { x = round(S.x), z = round(S.z) }; A.saveWpdb(); return true end
      local x, z = tonumber(f[2] or ""), tonumber(f[3] or "")
      if #f ~= 3 or not x or not z or #f[1] > 7 or tonumber(f[1]) then return "FORMAT ERROR" end
      WPDB[f[1]] = { x = round(x), z = round(z) }; A.saveWpdb(); return true
    end, dr = "RETURN>", onR = function() go("DATA") end })
end

function P.RWYS()
  return listPage("RUNWAYS", sortedKeys(APTS), function(k)
    local r = APTS[k]
    return { dl = { { k, C.comp } }, dr = { { fmt("%03d %s %s", round(r.crs) % 360, r.len and (r.len .. "M") or "---", (r.app and r.app.via and r.app.via ~= "STR") and r.app.via or ""),
        (r.len and A.APP(r).tooShort) and C.amber or C.comp } },
      onL = function(s)
        if s == "" then sp = k; spMsg = nil; return end
        if s == "CLR" then
          if PLAN.dest == k or (TMPY and TMPY.dest == k) then return "DEST RWY - NOT ALLOWED" end
          APTS[k] = nil; A.saveApts(); A.FR.rwyNames(aptOf(k)); return true
        end
        return "NOT ALLOWED"
      end,
      onR = function(s) if s == "" then go("PERF", 2, { rwy = k }) end end }
  end, { ll = "NEW: APT/X1/Z1/X2/Z2", dl = { { "[APT=AT PPOS]", C.sel } }, onL = function(s) return MC.newRwy(s) end,
    dr = "RETURN>", onR = function() go("DATA") end })
end

function MC.loadRoute(name)
  local r = ROUTES[name]
  if not r then return "NOT IN DATA BASE" end
  local np = { wps = {}, nid = PLAN.nid or 1, dest = r.dest, orig = r.orig, crz = r.crz or PLAN.crz, name = name, legs = deep(r.legs) }
  for _, w in ipairs(r.wps or {}) do
    local c = deep(w); c.id = np.nid; np.nid = np.nid + 1; np.wps[#np.wps + 1] = c
  end
  if np.dest and not APTS[np.dest] then flash("DEST NOT IN DATA BASE") ; np.dest = nil end
  if S.onGround and M.lat ~= "LNAV" then applyPlan(np); A.msg("ROUTE " .. name .. " LOADED")
  else TMPY = np end
  go("FPLN")
end

function P.RTES()
  return listPage("STORED ROUTES", sortedKeys(ROUTES), function(k)
    local r = ROUTES[k]
    return { dl = { { "<" .. k, C.comp } }, dr = { { fmt("%s %dWPT", r.dest or "-", #(r.wps or {})), C.comp } },
      onL = function(s)
        if s == "CLR" then ROUTES[k] = nil; A.saveRoutes(); return true end
        if s ~= "" then return "NOT ALLOWED" end
        return MC.loadRoute(k)
      end }
  end, { ll = "SAVE RTE AS", dl = { { "[NAME]", C.sel } },
    onL = function(s)
      if s == "" then return end
      if #s > 10 or s:find("/") then return "FORMAT ERROR" end
      local wps = {}
      for _, w in ipairs(PLAN.wps) do local c = deep(w); c.id = nil; wps[#wps + 1] = c end
      ROUTES[s] = { wps = wps, dest = PLAN.dest, orig = PLAN.orig, crz = PLAN.crz, legs = #A.FR.legs() > 0 and deep(PLAN.legs) or nil }
      A.saveRoutes(); PLAN.name = s; A.savePlan(); flash("ROUTE " .. s .. " SAVED", C.comp); return true
    end, dr = "RETURN>", onR = function() go("DATA") end })
end

function P.ARR()
  local apt = ctx.apt or aptOf(PLAN.dest)
  local l = apt and rwysOf(apt) or {}
  local pl = viewPlan()
  return listPage("ARRIVAL TO " .. (apt or "?"), l, function(k)
    local r = APTS[k]
    local via = (r.app and r.app.via) or "STR"
    return { dl = { { "<" .. k:match("/(.*)$") .. fmt("  %03d", round(r.crs) % 360), (pl.dest == k) and C.act or C.comp } },
      lr = (pl.dest == k) and "SELECTED" or nil,
      dr = { { "VIA " .. via .. ">", C.sel } },
      onL = function() editPlan().dest = k; go("FPLN") end,
      onR = function() go("PERF", 2, { rwy = k }) end }
  end, { dl = "<RETURN", onL = function() go("FPLN") end })
end

function MC.vsSet(k, s)      -- V/S or FPA typed in: inside what is safe, with OVERRIDE also steeper
  if s == "" then return nil end; local v = tonumber(s); if not v then return "FORMAT ERROR" end
  local lo, hi = A.FR.lim(k); local e = MC.over(k, v, fmt("SAFE: %.1f TO %+.1f", lo, hi)); if e then return e end; F.cmd("ap " .. k .. " " .. v); return true
end
function P.FCU()
  if sub == 2 then return P.PHASE() end
  local lat, vert = M.lat, M.vert
  local function st(on, txt) return { { txt, on and C.comp or C.sel } } end
  return { title = "FCU / AUTOFLIGHT", pages = "1/2", rows = {
    { ll = "SPD", dl = MC.sd(M.spdSelMode and { { "SEL " .. round(M.spdSel or 0), MC.bad("spd", M.spdSel) and C.bad or C.sel } } or { { "MANAGED", C.cstr } }, "spd"),
      onL = function(s)
        if s == "" then F.cmd("spd managed"); return end
        local v = tonumber(s); if not v then return "FORMAT ERROR" end; local lo, hi = MC.perfLim("Vcrz"); local e = MC.over("spd", v, fmt("OUT OF RANGE: %d-%d", lo, hi)); if e then return e end; F.cmd("spd " .. v); return true
      end,
      lr = "A/THR", dr = st(M.athr ~= "OFF", M.athr),
      onR = function() F.cmd((M.athr == "OFF") and "athr on" or "athr off") end },
    { ll = "HDG", dl = (lat == "HDG") and { { fmt("%03d", M.hdgSel), C.comp } } or { { fmt("%03d", M.hdgSel or 0), C.sel } },
      onL = function(s)
        if s == "" then F.cmd("ap hdg"); return end
        return numEntry(s, 0, 360, function(v) F.cmd("ap hdg " .. (v % 360)) end)
      end,
      lr = "LNAV", dr = st(lat == "LNAV", (lat == "LNAV") and "ENGAGED" or "PUSH>"), onR = function() F.cmd("lnav") end },
    { ll = "ALT", dl = { { tostring(round(M.altSel or 0)), (vert == "ALT") and (MC.badAlt(M.altSel) and C.bad or C.comp) or C.sel } },
      onL = function(s) return numEntry(s, CLO() - 20, CHI() + 10, function(v) F.cmd("ap alt " .. v) end) end,
      lr = "VNAV", dr = st(vert == "VNAV" or vert == "GS", (vert == "VNAV" or vert == "GS") and "ENGAGED" or "PUSH>"),
      onR = function() F.cmd("vnav") end },
    { ll = "V/S", dl = MC.sd({ { fmt("%+.1f", M.vsSel or 0), (vert == "VS") and (MC.bad("vs", M.vsSel) and C.bad or C.comp) or C.sel } }, "vs"),
      onL = function(s) return MC.vsSet("vs", s) end,
      lr = "FPA", dr = MC.sd({ { fmt("%+.1f", M.fpaSel or 0), (vert == "FPA") and (MC.bad("fpa", M.fpaSel) and C.bad or C.comp) or C.sel } }, "fpa", nil, true),
      onR = function(s) return MC.vsSet("fpa", s) end },
    { ll = "AP1", dl = M.ap and { { "ON", C.comp } } or { { "OFF", C.amber } },
      onL = function()
        if M.ap then F.cmd("man") else F.cmd("ap hdg"); F.cmd("ap alt " .. round(S.y)) end
      end,
      lr = "APPR", dr = (lat == "LOC") and { { "LOC/GS", C.comp } } or (M.apprArmed and { { "ARMED", C.sel } } or "PUSH>"),
      onR = function() F.cmd("appr") end },
    { dl = "<FLT PHASE", onL = function() sub = 2 end,
      lr = "AUTO FLIGHT", dr = M.auto and { { "ON", C.comp } } or conf("auto", "ENGAGE"),
      onR = function()
        if M.auto then return end
        if S.onGround and not confirmed("auto") then return end
        F.cmd("auto")
      end },
  } }
end

function P.PHASE()
  local function act(key, label, c)
    return conf(key, label), function()
      if not confirmed(key) then return end
      F.cmd(c)
    end
  end
  local r1d, r1f = act("to", "<TAKEOFF", "to")
  local r2d, r2f = act("ga", "<GO AROUND", "ga")
  local r3d, r3f = act("man", "<MANUAL", "man")
  local r5d, r5f = act("park", "<PARK", "park")
  return { title = "FLIGHT PHASE  " .. M.phase, pages = "2/2", rows = {
    { dl = r1d, onL = r1f, lr = "FLAPS", dr = { { M.flapOvr and tostring(M.flapOvr) or "AUTO", C.sel } },
      onR = function(s)
        if s == "CLR" or s == "AUTO" then F.cmd("flap"); return true end
        return numEntry(s, 0, 15, function(v) F.cmd("flap " .. round(v)) end)
      end },
    { dl = r2d, onL = r2f, lr = "MAN THR %", dr = { { tostring(round((F.thr() or 0) * 100)), C.sel } },
      onR = function(s) return numEntry(s, 0, 100, function(v) F.cmd("thr " .. (v / 100)) end) end },
    { dl = r3d, onL = r3f, lr = "T/O THRUST", dr = { { M.flex and "FLEX " .. A.FR.toPct(M.toX) .. "%" or (A.FR.set.toThr == "flex") and "FLEX" or "TOGA", (M.phase == "TAKEOFF") and C.comp or C.sel } },
      onR = function() F.cmd((M.phase == "TAKEOFF") and "toga" or (A.FR.set.toThr == "flex") and "flex off" or "flex on") end },
    { dl = "<TAXI", onL = function() F.cmd("taxi") end },
    { dl = r5d, onL = r5f },
    { dl = "<RETURN", onL = function() sub = 1 end },
  } }
end

-- ---------------------------------------------------------- easy mode ---
-- plain-language pages; every change applies at once (no temporary plan)
local function easyEdit(fn)
  -- (on the takeoff roll the route is made already: it flew to the old place and wanted to land at the new one)
  if S.onGround and (M.phase == "TAKEOFF" or M.phase == "ROLLOUT") then return "NOT WHILE IT IS ROLLING. TRY AGAIN IN A MOMENT" end
  TMPY = nil
  local P2 = deep(PLAN); P2.name = nil
  local r = fn(P2)
  if r ~= nil and r ~= true then return r end
  applyPlan(P2)
  return true
end
local function bestRwy(apt) return A.FR.bestRwy(apt) end
local function statusText()
  if M.hold then return "CIRCLING AT " .. (NAV.wpName or "") .. (M.holdExit and " (LEAVING)" or "") end
  local ph = M.phase
  local t = ({ PARKED = "PARKED", TAKEOFF = "TAKING OFF", APPROACH = "LANDING " .. (PLAN.dest or ""), FLARE = "TOUCHING DOWN",
    ROLLOUT = "BRAKING", TAXI = "TAXIING", MANUAL = "MANUAL ON GROUND" })[ph]
  if t then return t end
  if M.lat == "LNAV" then return "FLYING TO " .. (NAV.wpName or "") end
  if M.lat == "MAN" then return "MANUAL FLIGHT" end
  return "HEADING " .. fmt("%03d", M.hdgSel or 0) .. " ALT " .. round(M.altSel or 0)
end
function MC.holdHere()
  if not airborne() then return "NOT IN FLIGHT" end
  if M.phase == "APPROACH" or M.phase == "FLARE" then return "LANDING - ABORT FIRST" end
  local t = rad(S.trk or S.hdg)
  local x, z = S.x + sin(t) * 800, S.z - cos(t) * 800
  local nm = genName("HLD")
  local id
  easyEdit(function(P2)
    local cur = activeId()
    local idx = (type(cur) == "number") and findId(P2, cur) or (#P2.wps + 1)
    local w = newWp(P2, { name = nm, x = x, z = z })
    w.hold = { crs = round(S.trk or S.hdg) % 360, turn = "R", legT = 60 }
    table.insert(P2.wps, idx, w); id = w.id
  end)
  local i = findId(PLAN, id)
  F.cmd("reroute " .. i)
  if not M.auto then F.cmd("auto") end
  return true
end

function MC.setEasy(on)
  EASY = on and true or false
  if MC.ezReset then MC.ezReset() end
  MC.keepCfg(); go("FPLN")
end

-- ---------------------------------------------------------- rendering ---
local function segs(x) if type(x) == "string" then return { { x, C.title } } end return x or {} end
local function segLen(t) local n = 0; for _, s in ipairs(t) do n = n + #s[1] end return n end
local function wrs(t, x, y, list)
  t.setCursorPos(x, y)
  for _, s in ipairs(list) do t.setTextColor(s[2]); t.write(s[1]) end
end

local BTN = {
  { y = 15, { "DIR", "DIR" }, { "PROG", "PROG" }, { "PERF", "PERF" }, { "INIT", "INIT" } },
  { y = 16, { "DATA", "DATA" }, { "F-PLN", "FPLN" }, { "FCU", "FCU" }, { "ARPT", "ARPT" } },
  { y = 17, { "<PAGE", "PREV" }, { " UP", "UP" }, { " DN", "DN" }, { "PAGE>", "NEXT" } },
  { y = 18, { "CLR", "CLR" }, { "DEL", "DEL" }, { "/", "SLASH" }, { "ENTR", "ENTER" } },
}
local function btns() return BTN end
local BTNX = { 1, 7, 13, 19 }

local function buildModel()
  local ok, m = pcall(P[page] or P.FPLN)
  if not ok then m = { title = "PAGE ERROR", rows = { { dl = { { tostring(m):sub(1, 24), C.amber } } } } } end
  model = m
  return m
end
local function renderMcdu(t)
  local m = buildModel()
  t.setBackgroundColor(colors.black)
  -- title
  local title = m.title or ""
  local tx = max(2, 2 + floor((W - #title) / 2))
  t.setCursorPos(tx, 1); t.setTextColor(m.tcol or C.title); t.write(title:sub(1, W))
  if m.pages then t.setCursorPos(26 - #m.pages, 1); t.setTextColor(C.lbl); t.write(m.pages) end
  if m.scroll then t.setCursorPos(2, 1); t.setTextColor(C.lbl); t.write("\18") end
  for i = 1, 6 do
    local r = m.rows and m.rows[i] or {}
    local yl, yd = 2 * i, 2 * i + 1
    local hasR = r.lr and r.lr ~= ""
    if r.ll and r.ll ~= "" then t.setCursorPos(2, yl); t.setTextColor(C.lbl); t.write(r.ll:sub(1, hasR and 11 or 24)) end
    if hasR then local s = r.lr:sub(1, 11); t.setCursorPos(26 - #s, yl); t.setTextColor(C.lbl); t.write(s) end
    local dl, dr = segs(r.dl), segs(r.dr)
    if #dl > 0 then wrs(t, 2, yd, dl) end
    if #dr > 0 then wrs(t, 26 - segLen(dr), yd, dr) end
    -- line select key markers
    t.setTextColor(colors.gray)
    if r.onL then t.setCursorPos(1, yd); t.write("\16") end
    if r.onR then t.setCursorPos(26, yd); t.write("\17") end
  end
  -- scratchpad
  t.setCursorPos(1, 14); t.setBackgroundColor(colors.gray); t.write(string.rep(" ", 26))
  t.setCursorPos(2, 14)
  if spMsg then t.setTextColor(spMsg[2]); t.write(spMsg[1]:sub(1, 24))
  else t.setTextColor(colors.white); t.write((sp .. "_"):sub(-24)) end
  t.setBackgroundColor(colors.black)
  -- keys
  for _, row in ipairs(btns()) do
    for j = 1, 4 do
      local b = row[j]
      local on = (b[2] == page) or (b[2] == "FPLN" and (page == "LATREV" or page == "ARR")) or
        (b[2] == "DATA" and (page == "WPTS" or page == "RWYS" or page == "RTES" or page == "POS")) or (b[2] == "FCU" and page == "PHASE")
      t.setCursorPos(BTNX[j], row.y)
      t.setBackgroundColor(on and colors.lightGray or colors.gray)
      t.setTextColor(on and colors.black or colors.white)
      t.write((b[1] .. "     "):sub(1, 5))
    end
  end
  t.setBackgroundColor(colors.black)
  t.setCursorPos(1, 19); t.setTextColor(colors.gray)
  t.write(TMPY and "TMPY: INSERT* to apply" or "type -> scratchpad, click")
end

-- right panel: FMA, flight data and map (x 28..51)
local drawMap
local function mapPlot(cx, cy, rowM, x, z)
  local h = rad(S.hdg)
  local dx, dz = x - S.x, z - S.z
  local fwd = dx * sin(h) - dz * cos(h)
  local rt = dx * cos(h) + dz * sin(h)
  return cx + rt / (rowM / 1.5), cy - fwd / rowM
end
local function renderPanel(t)
  local x0 = 28
  local function line(y, list) wrs(t, x0, y, list) end
  local athr = (M.athr == "OFF") and "" or M.athr
  t.setBackgroundColor(colors.black)
  line(1, { { fmt("%-5s", athr), C.comp }, { "|", C.dim }, { fmt("%-4s", M.lat), C.comp }, { "|", C.dim },
    { fmt("%-5s", M.vert), C.comp }, { "|", C.dim }, { M.ap and "AP1" or "", C.act }, { M.auto and " AUT" or "", C.sel } })
  local armed = {}
  if M.apprArmed then armed[#armed + 1] = "LOC GS" end
  if M.athr ~= "OFF" then armed[#armed + 1] = "A/THR" end
  local low = A.FR.lowNow and A.FR.lowNow()
  line(2, { { table.concat(armed, " "), C.sel }, { "  " .. M.phase, colors.magenta }, { low and " BELOW MSA" or "", C.amber } })
  line(3, { { "SPD ", C.lbl }, { fmt("%5.1f", S.V), C.comp }, { fmt(" >%3d", round((F.T and F.T.spd) or M.spdSel or 0)), C.sel },
    { fmt("  THR%3d", round((F.thr() or 0) * 100)), colors.orange } })
  line(4, { { "ALT ", C.lbl }, { fmt("%5.1f", S.y), C.comp }, { NAV.hTgt and fmt(" >%3d", round(NAV.hTgt)) or fmt(" >%3d", round(M.altSel or 0)), C.sel },
    { fmt("  RA%4d", round(S.ra)), colors.yellow } })
  line(5, { { "V/S ", C.lbl }, { fmt("%+5.1f", S.vs), C.comp }, { "  FPA ", C.lbl }, { fmt("%+4.1f", S.fpa or 0), C.comp } })
  line(6, { { "HDG ", C.lbl }, { fmt("%03d", round(S.hdg) % 360), C.comp }, { "   TRK ", C.lbl }, { fmt("%03d", round(S.trk or 0) % 360), C.comp } })
  line(7, { { "PIT ", C.lbl }, { fmt("%+5.1f", S.pitch), C.comp }, { "  ROL ", C.lbl }, { fmt("%+5.1f", S.roll), C.comp } })
  -- map
  t.setCursorPos(x0, 8); t.setTextColor(C.dim)
  t.write(fmt("-- MAP %s %s", (mapRange >= 1000) and (round(mapRange / 1000) .. "k") or tostring(mapRange), string.rep("-", 14)):sub(1, 24))
  drawMap(t, x0, 51, 9, 17, x0 + 11, 16)
  -- messages
  local msgAge = A.now() - (M.msgT or 0)
  t.setCursorPos(x0, 18); t.setTextColor(msgAge < 20 and colors.orange or colors.gray); t.write((M.msg or ""):sub(1, 24))
  t.setCursorPos(x0, 19); t.setTextColor(F.FUEL.hydOk and colors.gray or colors.red)
  t.write(fmt("HYD %s  P%.2f  N%d", F.FUEL.hydOk and "OK" or "FAIL", S.press or 0, round(CFG.liftN or 0)):sub(1, 24))
end

drawMap = function(t, x0, x1, top, bot, cx, cy)
  local rowM = mapRange / (cy - top)
  local grid = {}
  local function put(px, py, ch, col)
    px, py = round(px), round(py)
    if px < x0 or px > x1 or py < top or py > bot then return end
    grid[py * 100 + px] = { ch, col }
  end
  local R, li = F.ROUTE()
  local pts = {}
  if (M.lat == "LNAV" or M.lat == "LOC") and R and #R >= 2 then
    for k = max(1, li - 1), #R do pts[#pts + 1] = { x = R[k].x, z = R[k].z, name = R[k].name, act = (k == li), app = R[k].kind ~= "wp" and R[k].kind ~= "ppos" and R[k].kind ~= "avd" } end
  else
    local pl = viewPlan()
    pts[1] = { x = S.x, z = S.z, name = "" }
    for _, w in ipairs(pl.wps) do pts[#pts + 1] = { x = w.x, z = w.z, name = w.name } end
    for _, a in ipairs(approachItems(pl)) do pts[#pts + 1] = { x = a.x, z = a.z, name = a.name, app = true } end
  end
  for k = 2, #pts do
    local a, b = pts[k - 1], pts[k]
    local ax, ay = mapPlot(cx, cy, rowM, a.x, a.z)
    local bx, by = mapPlot(cx, cy, rowM, b.x, b.z)
    local n = clamp(floor(max(abs(bx - ax), abs(by - ay)) * 2), 1, 400)
    for s = 0, n do
      local f = s / n
      put(ax + (bx - ax) * f, ay + (by - ay) * f, "\7", b.app and colors.cyan or (TMPY and C.tmpy or C.comp))
    end
  end
  for k = 2, #pts do
    local p = pts[k]
    local px, py = mapPlot(cx, cy, rowM, p.x, p.z)
    local col = p.act and C.act or (p.app and colors.cyan or C.comp)
    put(px, py, "*", col)
    local nm = (p.name or ""):sub(1, 5)
    for i = 1, #nm do put(px + i, py, nm:sub(i, i), col) end
  end
  -- holding patterns
  for _, w in ipairs(viewPlan().wps) do
    local h = w.hold
    if h then
      local c = rad(h.crs); local sd = (h.turn == "L") and -1 or 1
      local ux, uz = sin(c), -cos(c); local nx, nz = -uz * sd, ux * sd
      local Rr = 1900; local L = h.legD or (h.legT or 60) * 85
      local function W2(u, v) return w.x + ux * u + nx * v, w.z + uz * u + nz * v end
      local pts2 = {}
      for k = 0, 12 do local a = math.pi * k / 12; pts2[#pts2 + 1] = { Rr * sin(a), Rr - Rr * cos(a) } end
      for k = 0, 12 do local a = math.pi * k / 12; pts2[#pts2 + 1] = { -L - Rr * sin(a), Rr + Rr * cos(a) } end
      pts2[#pts2 + 1] = pts2[1]
      for k = 2, #pts2 do
        local ax, az = W2(pts2[k - 1][1], pts2[k - 1][2]); local bx, bz = W2(pts2[k][1], pts2[k][2])
        local a1, b1 = mapPlot(cx, cy, rowM, ax, az); local a2, b2 = mapPlot(cx, cy, rowM, bx, bz)
        local n = clamp(floor(max(abs(a2 - a1), abs(b2 - b1)) * 2), 1, 200)
        for t = 0, n do put(a1 + (a2 - a1) * t / n, b1 + (b2 - b1) * t / n, "\7", C.cstr) end
      end
    end
  end
  -- destination runway
  local rw = PLAN.dest and APTS[PLAN.dest]
  if rw then
    local dx, dz = A.rwyDir(rw)
    for d = 0, 1500, mapRange / 40 do local px, py = mapPlot(cx, cy, rowM, rw.x + dx * d, rw.z + dz * d); put(px, py, "=", C.act) end
  end
  put(cx, cy, "^", colors.yellow)
  for y = top, bot do
    t.setCursorPos(x0, y)
    for x = x0, x1 do
      local g = grid[y * 100 + x]
      if g then t.setTextColor(g[2]); t.write(g[1]) else t.write(" ") end
    end
  end
end

-- ======================================================= easy mode: touch display ===
-- No aviation knowledge needed: pick a place, press TAKE OFF. Runway, height, route and arrival are chosen automatically.
local EZ = { scr = nil, pg = 0, arm = nil, armT = 0, name = "", hits = {}, toast = nil, toastT = 0, pal = false }
local EZPAL = {   -- dark "glass cockpit" palette, only while easy mode is shown
  [colors.black] = 0x060a14, [colors.gray] = 0x14213a, [colors.lightGray] = 0x7f93b3, [colors.white] = 0xe8f2ff,
  [colors.cyan] = 0x22d3ee, [colors.blue] = 0x1d3f8f, [colors.lime] = 0x34d399, [colors.green] = 0x0f6b4f,
  [colors.orange] = 0xfbbf24, [colors.red] = 0xf43f5e, [colors.purple] = 0xa78bfa, [colors.lightBlue] = 0x7dd3fc,
  [colors.brown] = 0x7a1d33,
}
local function ezNow() return A.now() end
local function ezToast(s) EZ.toast = s; EZ.toastT = ezNow() end
local function ezArmed(k) return EZ.arm == k and ezNow() - EZ.armT < 10 end      -- (as long as its message stands there)
local function ezArm(k)          -- important buttons need a second tap
  if ezArmed(k) then EZ.arm = nil; return true end
  EZ.arm = k; EZ.armT = ezNow(); EZ.armN = (EZ.armN or 0) + 1; return false
end
local function dist(x, z) return sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2) end
local function aptList()
  local best, l = {}, {}
  for id, r in pairs(APTS) do
    local a = r.apt or id
    local d = dist(r.x, r.z)
    if not best[a] or d < best[a].d then best[a] = { apt = a, d = d, x = r.x, z = r.z } end
  end
  for _, v in pairs(best) do l[#l + 1] = v end
  table.sort(l, function(a, b) return a.d < b.d end)
  return l
end
local function hereApt()          -- airport we are parked at (if any)
  local l = aptList()
  if S.onGround and l[1] and l[1].d < 3000 then return l[1].apt end
end
function MC.keepCfg() local p = "/mcdu_cfg.txt"; if not pcall(function() local f = fs.open(p .. ".tmp", "w"); f.write(textutils.serialize({ easy = EASY, icon = EZ.icon })); f.close(); if fs.exists(p) then fs.delete(p) end; fs.move(p .. ".tmp", p) end) then pcall(fs.delete, p .. ".tmp") end end      -- (a full disk: the old one stays)
function EZ.go(p) EZ.bk = EZ.scr or nil; EZ.scr = p end      -- opens a page that several others lead to; its BACK goes back there
local function rwyNm(id) return id and (id:match("/(.*)$") or id) or "" end
local function autoCrz(d, r) return A.FR.autoCrz(d, r) end
local function mins(d, L, i)      -- L: the way with its planned circles, from place i on (they take 4 to 6 minutes a round and were left out). "+" = one without an end
  local c, e = 0, nil; if L then c, e = A.FR.circT(L, i) end
  local m = A.FR.rt(A.FR.timeTo(d) + c) / 60; return ((m < 1) and "<1 min" or fmt("%d min", round(m))) .. (e and "+" or "")
end
local function kmTxt(d) return (d >= 10000) and fmt("%.0f km", d / 1000) or fmt("%.1f km", d / 1000) end

-- flights without a place to land, circles round a place, areas flown in lanes
function EZ.lst() return not PLAN.dest and PLAN.wps[#PLAN.wps] or nil end      -- the place it goes to when nobody has chosen a runway
function EZ.nice(v) local n = 10 ^ floor(math.log(max(v, 1), 10)); for _, k in ipairs({ 1, 1.5, 2, 3, 4, 5, 6, 8, 10 }) do if v <= k * n * 1.001 then return round(k * n) end end return round(v) end
function EZ.stp(v, d, lo, hi) local q = d > 0 and v or v - 1; local s = q < 200 and 10 or q < 1000 and 50 or q < 3000 and 250 or q < 10000 and 500 or q < 30000 and 1000 or 5000; return clamp((d > 0 and floor(v / s) + 1 or math.ceil(v / s) - 1) * s, lo, hi) end
function EZ.mTx(v) return v < 1000 and v .. " m" or fmt(v % 100 > 0 and "%.2fk" or v < 10000 and "%.1f km" or "%.0f km", v / 1000) end
function EZ.newPat(w, k)      -- k: ORB round the place, AREA lanes over it, nil the usual hold over it; sizes that suit this plane
  local _, R = A.FR.patV(w); if k == "ORB" then return { crs = 0, orb = EZ.nice(1.25 * R) } end
  if k == "AREA" then local l = EZ.nice(1.9 * R); return { crs = 0, area = { w = l, l = l, s = max(EZ.nice(l / 6), 10) } } end
end
function EZ.patTx(w)      -- what it does there, in a few words
  local h = w and w.hold; if h and h.area then return "sweeps " .. kmTxt(h.area.w):gsub(" km", "") .. " x " .. kmTxt(h.area.l) end
  if h and h.orb then return "circles it, " .. kmTxt(A.FR.orbR(w)) .. " away" .. (h.laps and " " .. h.laps .. "x" or "") end
  return (h or w and w == EZ.lst()) and "circles there" or nil
end
function EZ.goFree() EZ.anyP = true; EZ.scr = "stops"; EZ.pg = 0; return "CHOOSE A PLACE. THE RUNWAY COMES LATER" end
function EZ.addWp(q)      -- a place from the list or typed in: one more waypoint, or (EZ.anyP) the only place of a trip without a destination
  local free, id = EZ.anyP, nil
  local e = easyEdit(function(P2) if free then P2.dest = nil; P2.wps = {}; P2.legs = nil; P2.crz = A.FR.autoCrz(sqrt((q.x - S.x) ^ 2 + (q.z - S.z) ^ 2)) end
    local w = newWp(P2, q); if free then w.hold = EZ.newPat(w, "ORB") end; P2.wps[#P2.wps + 1] = w; id = w.id end)
  if type(e) == "string" then return e end
  EZ.anyP = nil; if not free then EZ.scr = nil; return "WPT " .. q.name .. " ADDED" end
  A.FR.lg = nil; EZ.tripLen = nil; EZ.tab = "fly"; EZ.scr = "circ"; EZ.circ = id
  if not S.onGround then M.hold, M.holdExit = nil, false; F.cmd("reroute 1"); F.cmd("auto"); return "FLYING TO " .. q.name end
  return "WHAT SHALL IT DO AT " .. q.name .. "?"
end
-- why the plane cannot land there in either direction (nil = it can)
function EZ.way(apt, d)      -- in the air: with the turn onto the final (the straight line said "<1 min" for a runway behind the tail)
  if not S.onGround and PLAN.dest and aptOf(PLAN.dest) == apt and M.lat ~= "HDG" and not M.hold then local r = routeRemaining(); if r then return mins(r, F.ROUTE()) end end
  local id = not S.onGround and bestRwy(apt); return mins(id and APTS[id].len and max(A.FR.wayTo(id), d) or d)
end
function EZ.rwBad(id)      -- the same for one runway, in a word or two
  local r = APTS[id]; local Ap = A.APP(r)
  return (CFG.ceiling and CFG.ceiling - (r.elev or CFG.groundY or 63) - CFG.gearOffset < 70 and "thin air") or (Ap.tooShort and "too short") or (r.app and r.app.noLdg and "no landing") or (Ap.nfBad and "no-fly zone") or (Ap.obsBad and "hill") or nil
end
local function aptBad(apt)
  local why
  for _, id in ipairs(rwysOf(apt)) do
    local w = EZ.rwBad(id)
    if not w then return nil end
    why = why or w
  end
  return why or "no runway"
end
local function ezGo(apt, near, rw)      -- near: LAND NEAREST keeps the further landings, but asks before it flies on
  if not near and apt == hereApt() then local e = EZ.goHere(apt, rw); if e then ezToast(e) end; return end
  local id = rw or bestRwy(apt)      -- rw: this runway and no other
  if not id then return end
  local r = APTS[id]
  local Ap = A.APP(r)
  local anyway; if A.FR.ov("land") and not A.FR.rkOn(r) and not ((M.phase == "TAKEOFF" or M.phase == "ROLLOUT") and S.onGround) then      -- OVERRIDE: said once, the second tap goes
    local w = A.FR.noUse(id); if w and (rw or aptBad(apt)) then local e = A.FR.ask("land" .. id, w); if e then ezToast(e); return end; anyway = true end end
  if anyway then A.FR.rkAdd(id) elseif Ap.tooShort then ezToast(fmt("%s RUNWAY TOO SHORT: %d m, NEEDS %d m", apt, r.len, Ap.needS)); return end
  local bad = not anyway and not rw and aptBad(apt) or nil; if rw and not anyway and A.FR.noUse(rw) then ezToast(A.FR.noUse(rw)); return end
  if bad == "no landing" then ezToast("NO LANDING ALLOWED AT " .. apt .. " (OPEN > EDIT > RULES)"); return end
  if bad == "thin air" then ezToast("THE AIR IS TOO THIN FOR THIS PLANE AT " .. apt); return end
  if bad == "no-fly zone" then ezToast((A.FR.noUse(id) or "NO-FLY ZONE BEFORE " .. apt) .. ". CHANGE IT: MAP > ZONES"); return end
  if bad == "hill" then ezToast("THE HILL BEFORE " .. apt .. " IS TOO HIGH TO LAND"); return end
  if S.onGround and (M.phase == "TAKEOFF" or M.phase == "ROLLOUT") then ezToast("NOT WHILE IT IS ROLLING. TRY AGAIN IN A MOMENT"); return end
  local kw = EZ.keepW and S.onGround and #PLAN.wps > 0; EZ.keepW = nil      -- (from the page of a trip without a runway: its places stay)
  local landing = M.phase == "APPROACH" or M.phase == "FLARE"
  local legs = #A.FR.legs() > 0
  if near then A.FR.legKeep(id, "YOU CHOSE LAND NEAREST") else A.FR.lg = nil end
  local lost = legs and not near and " (FURTHER LANDINGS REMOVED)" or not kw and #PLAN.wps > 0 and " (WAYPOINTS REMOVED)" or ""
  if landing then F.cmd("ga") end
  easyEdit(function(P2) P2.dest = id; if not kw then P2.wps = {} end; P2.crz = autoCrz(dist(r.x, r.z), r); if not near then P2.legs = nil end end)
  if not S.onGround then
    F.cmd("reroute 1"); F.cmd("auto")
    ezToast(legs and near and "LANDING AT " .. apt .. ". THEN IT ASKS BEFORE FLYING ON" or "NOW FLYING TO " .. apt .. lost)
  elseif lost ~= "" then ezToast("NEW FLIGHT PLAN TO " .. apt .. lost) end
  if Ap.short then ezToast("SHORT RUNWAY AT " .. apt .. " - EXPECT A FIRM LANDING") end
  EZ.scr = nil; EZ.tripLen = nil
end
function EZ.goRound(id)
  local r = APTS[id]; A.FR.lg = nil; local kw = EZ.keepW and #PLAN.wps > 0; EZ.keepW = nil
  easyEdit(function(P2) P2.dest = id; if not kw then P2.wps = {} end; P2.legs = nil; P2.crz = round(max(autoCrz(0, r), (r.elev or CFG.groundY or 63) + 95, kw and PLAN.crz or 0)) end)
  EZ.round = id; EZ.scr = nil; EZ.tripLen = nil
  if r.len and A.APP(r).tooShort then return fmt("RUNWAY %d m, PLANNED NEED %d m", r.len, A.APP(r).needS) end
end
-- the airport it stands at as the destination: off, round and back. On the runway its nose points along, or the best one if it is not lined up yet (the page before the takeoff says that)
function EZ.hereRw(apt)
  local own, bd = A.rwyUnder(40, 40), 40; if own and aptOf(own) ~= apt then own = nil end      -- (of several: the one it stands on)
  if not own then for k, r in pairs(APTS) do local d = abs((r.crs - S.hdg + 180) % 360 - 180); if aptOf(k) == apt and d < bd then own, bd = k, d end end end
  local b = bestRwy(apt); if own and b and A.FR.noUse(own) and not A.FR.noUse(b) then return b, own end
  return own or b, own
end
function EZ.goHere(apt, rw)
  if M.phase == "TAKEOFF" or M.phase == "ROLLOUT" then return "NOT WHILE IT IS ROLLING. TRY AGAIN IN A MOMENT" end
  local id = rw or EZ.hereRw(apt); if not id then return "NO RUNWAY AT " .. apt end
  local w = A.FR.noUse(id); if w and not A.APP(APTS[id]).tooShort then local e = A.FR.ask("land" .. id, w); if e then return e end; A.FR.rkAdd(id) end
  return EZ.goRound(id)
end
local function ezNearest()      -- the runway the plane can be on soonest and safely; a second tap, because it ends the trip
  local id, w = A.FR.pick()
  if not id then return "NO RUNWAY THIS PLANE CAN LAND ON: SEE AIRPORTS" end
  local apt = aptOf(id)
  if (M.phase == "APPROACH" or M.phase == "FLARE") and PLAN.dest and aptOf(PLAN.dest) == apt then return "ALREADY LANDING AT " .. apt end
  if not ezArm("near") then return "LAND AT " .. apt .. ", " .. mins(w) .. "? TAP AGAIN" end
  ezGo(apt, true)
end
local function ezLoadRoute(k)
  if S.onGround and (M.phase == "TAKEOFF" or M.phase == "ROLLOUT") then return "NOT WHILE IT IS ROLLING. TRY AGAIN IN A MOMENT" end
  local r = ROUTES[k]
  local np = { wps = {}, nid = PLAN.nid or 1, dest = r.dest, orig = r.orig, crz = r.crz or PLAN.crz }
  for _, w in ipairs(r.wps or {}) do local c = deep(w); c.id = np.nid; np.nid = np.nid + 1; np.wps[#np.wps + 1] = c end
  -- the runway may have been renamed, turned, deleted or forbidden since the trip was saved: never fly off without a place to land
  if np.dest then
    local apt = np.dest:match("^[^/]+"); if not APTS[np.dest] or A.FR.noUse(np.dest) then np.dest = bestRwy(apt) end
    if not np.dest then return "F-PLN " .. k .. " NOT LOADED: NO RUNWAY AT " .. apt end
    local bad = A.FR.noUse(np.dest); if bad then local e = A.FR.ask("land" .. np.dest, bad); if e then return e end; A.FR.rkAdd(np.dest) end
  end
  local gone
  if type(r.legs) == "table" and np.dest then np.legs = deep(r.legs); np.legs.at = aptOf(np.dest)
    for _, l in ipairs(np.legs) do if not bestRwy(l) then gone = gone or l end end end
  A.FR.lg = nil; TMPY = nil; applyPlan(np)
  if not S.onGround then F.cmd("reroute 1"); F.cmd("auto") end
  ezToast("F-PLN " .. k .. " LOADED" .. (gone and ". NO RUNWAY AT " .. gone .. " ANY MORE" or "")); EZ.scr = nil
end

-- drawing helpers ----------------------------------------------------------
local function fill(t, x1, y1, x2, y2, bg)
  t.setBackgroundColor(bg)
  for y = y1, y2 do t.setCursorPos(x1, y); t.write(string.rep(" ", x2 - x1 + 1)) end
end
local function tx(t, x, y, s, fg, bg)
  if bg then t.setBackgroundColor(bg) end
  t.setTextColor(fg); t.setCursorPos(x, y); t.write(s)
end
local function btn(t, x1, y1, x2, y2, label, bg, fg, fn)
  if bg == colors.orange or bg == colors.purple then fg = colors.black end      -- white on these two cannot be read
  fill(t, x1, y1, x2, y2, bg)
  local w = x2 - x1 + 1
  label = label:sub(1, w)
  tx(t, x1 + floor((w - #label) / 2), floor((y1 + y2) / 2), label, fg or colors.white, bg)
  EZ.hits[#EZ.hits + 1] = { x1, y1, x2, y2, fn, label }
end
function EZ.lamp(label, on, w) return (on and #label < w) and "\7" .. label or label end
function EZ.sw(t, x1, y, x2, label, on, fn, off)
  btn(t, x1, y, x2, y, EZ.lamp(label, on, x2 - x1 + 1), on and colors.green or off or colors.gray, (on or off) and colors.white or colors.lightGray, fn); EZ.hits[#EZ.hits][6] = label
end
local function bar(t, x, y, w, f, on, off)
  f = clamp(f, 0, 1)
  local n = round(w * f)
  t.setCursorPos(x, y)
  t.setBackgroundColor(on); t.write(string.rep(" ", n))
  t.setBackgroundColor(off); t.write(string.rep(" ", w - n))
end
-- a row of equal buttons across the bottom of the screen
local function bottom(t, list)
  local n = #list
  local w = floor((51 - (n - 1)) / n)
  local x = 1
  for i, b in ipairs(list) do
    local x2 = (i == n) and 51 or (x + w - 1)
    btn(t, x, 17, x2, 19, EZ.lamp(b[1], b[5], x2 - x + 1), b[2] or colors.blue, b[3] or colors.white, b[4]); if b[5] then EZ.hits[#EZ.hits][6] = b[1] end      -- (b[5] = chosen)
    x = x2 + 2
  end
end

-- "circle here" was tapped and the plane is on its way to the circle
local function holdAhead()
  local Rt, li = F.ROUTE(); local cur = Rt and Rt[li]
  return not M.hold and M.lat == "LNAV" and cur and cur.kind == "hold" and cur.name == "CIRCLE"
end
local function flyStatus()
  local ph = M.phase
  local dest = aptOf(PLAN.dest)
  if A.FR and A.FR.em and not S.onGround then return "FORCED LANDING AHEAD", colors.red end
  if ph == "TAKEOFF" then return "TAKEOFF ROLL", colors.cyan end
  if ph == "APPROACH" then return "FINAL APPROACH " .. (dest or ""), colors.lime end
  if ph == "FLARE" then return "FLARE", colors.lime end
  if M.hold then local R, li = F.ROUTE(); local h = R and R[li]; return M.holdExit and "LEAVING HOLD" or h and h.hold and h.hold.orb and not h.own and ("CIRCLING " .. tostring(h.name)) or "HOLDING", colors.purple end
  if not M.ap then return "MANUAL FLIGHT", colors.orange end
  if holdAhead() then return "HOLD AHEAD", colors.purple end
  local L = A.FR.arCur(); if L then return fmt("AREA %s: %d %% DONE", tostring(L.name):sub(1, 7), floor((L.ar - 1) / max(L.arN, 1) * 100)), colors.cyan end
  if M.lat == "LNAV" and EZ.lst() then return ("EN ROUTE TO " .. tostring(EZ.lst().name)):sub(1, 24), colors.cyan end
  if M.lat == "LNAV" and dest then return "EN ROUTE TO " .. dest, colors.cyan end
  if M.lat == "LNAV" then return "EN ROUTE", colors.cyan end
  if M.lat == "RWY" then return "INITIAL CLIMB", colors.cyan end
  return "HEADING MODE", colors.cyan
end
-- what stays wrong is said as long as it is wrong (a message is gone after some seconds)
local function flyAlert()
  local FR = A.FR or {}
  local U = FR.fuel or {}
  if not F.FUEL.hydOk then return CFG.steam and "! NO STEAM: CAN'T STEER" or "! NO POWER: CAN'T STEER" end
  if (FR.deadN or 0) > 0 then
    if FR.deadN >= #(CFG.engines or { 1, 2 }) then return "! NO ENGINE IS RUNNING" end
    for i in pairs(FR.dead or {}) do return FR.prNo and "! " .. (FR.prNo == true and "A PROPELLER" or FR.prNo) .. " STOPPED" or "! ENGINE " .. i .. " STOPPED" end
  end
  if U.low and U.endur then return fmt("! FUEL FOR %d MIN ONLY", max(0, floor(A.FR.rt(U.endur) / 60))) end
  if U.said then return "! FUEL MAY NOT REACH" end
  if PLAN.dest and M.phase == "AIR" and M.lat == "LNAV" and M.vert == "ALT" and not M.auto then return "! NO DESCENT: ALT AUTO" end
  local m = FR.lowNow and FR.lowNow(); if m then return "BELOW MSA " .. m, colors.orange end
end

-- screens ------------------------------------------------------------------
-- ===== main screen: tabs, autopilot panel, trip list, places and the runway form =====
local EZDIR = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
-- heights are shown as the game's Y (the same number as in F3): "above 63" means nothing where the land is not flat
local function hgt(y) return "Y " .. round(y) end
-- the one question about the world: how high is the land here?
local LAND = { flat = "FLAT", hills = "HILLS", mountains = "MOUNTAINS" }
-- autopilot panel: three rows like a real one. AUTO lit = the computer decides; - / + set your own value
function EZ.bad(k, v, id)      -- a value that only OVERRIDE allows
  if not A.FR.ov(k) or not tonumber(v) then return false end
  local lo, hi = A.FR.lim(k, id); return lo ~= nil and (v < lo - 0.01 or v > hi + 0.01)
end
function EZ.badAlt(v) return A.FR.ov("alt") and v and (v > CHI() + 1 or v < min(CLO(), CHI()) - 1) or false end
MC.bad, MC.badAlt = EZ.bad, EZ.badAlt
function EZ.badRate() return EZ.bad("rate", M.rate) or EZ.bad("rfpa", M.rateA) end
-- with OVERRIDE on every value still says what is safe: "45-130"; nil without OVERRIDE (then nothing else can be set)
function EZ.safe(k, id)
  local FR = A.FR; if not FR.ov(k) then return nil end
  local c = EZ.sfC or {}; EZ.sfC = c; local q, t = c[k .. (id or "")], os.clock(); if q and t >= q.t and t - q.t < 1 then return q.s end
  local lo, hi = FR.lim(k, id); if not lo then return nil end; local s
  if k == "ifDist" then s = fmt("%.1f-%g", lo / 1000, floor(hi / 100) / 10)
  elseif k == "dVapp" then s = fmt("%d-%d", round(FR.nrm.Vapp + lo), round(FR.nrm.Vapp + hi))
  elseif k == "dV" then local P = A.APP(APTS[id]); s = fmt("%d-%d", round(P.vapp - (P.dV or 0) + lo), round(P.vapp - (P.dV or 0) + hi))
  elseif k == "vs" or k == "fpa" then s = fmt("%.1f/%+.1f", lo, hi)
  else s = fmt("%g-%g", floor(lo * 10 + 0.5) / 10, floor(hi * 10 + 0.001) / 10) end
  c[k .. (id or "")] = { t = t, s = s }; return s
end
function EZ.safeAt(t, y, k, id, unit, more)      -- a line of its own under the value
  local s = EZ.safe(k, id); if s then tx(t, 2, y, ("safe " .. s .. (unit or "") .. (more or "")):sub(1, 24), colors.lime, colors.black); return true end
end
function EZ.safeLb(l, short, k, id) local s = EZ.safe(k, id); return s and (short .. " " .. s):sub(1, 12) or l end      -- no line free: in the name
MC.safeTxt = EZ.safe
function MC.sd(d, k, id, right)      -- PRO: the same beside the value (the page is 26 wide)
  local s = k and EZ.safe(k, id); if not s then return d end
  if k == "vs" or k == "fpa" then s = s:gsub("%.%d", "") elseif k == "ifDist" then s = s .. "km" end; if right then table.insert(d, 1, { s .. " ", C.lbl }) else d[#d + 1] = { " " .. s, C.lbl } end; return d
end
local function apPanel(t)
  local function row(y, label, now, val, auto, autoLbl, lo, hi, fLo, fHi, fAuto, bad)
    tx(t, 2, y, label, colors.lightGray, colors.black)
    tx(t, 10, y, now, colors.white)
    btn(t, 2, y + 1, 5, y + 1, lo, colors.gray, colors.white, fLo)
    if label == "THRUST" then tx(t, 7, y + 1, fmt("%-6s", val), colors.yellow, colors.black)
    else btn(t, 7, y + 1, 12, y + 1, val, bad and colors.red or colors.gray, auto and colors.cyan or bad and colors.white or colors.yellow, function() EZ.scr = "dial"; EZ.dial = label; EZ.dl = nil end); EZ.hits[#EZ.hits][6] = label end      -- the number: big steps
    btn(t, 14, y + 1, 17, y + 1, hi, colors.gray, colors.white, fHi)
    EZ.sw(t, 19, y + 1, 25, autoLbl, auto, function() return fAuto() or auto and label .. " IS AUTOMATIC ALREADY" or nil end)
  end
  local function spd(d)
    local lo, hi = A.FR.spdLo(), CFG.Vmo or 130; local st = (CFG.Vcrz or 80) < 50 and 2 or 5
    local b = M.spdSelMode and M.spdSel or floor(((F.T and F.T.spd and F.T.spd > 5) and F.T.spd or S.V) / st + 0.5) * st
    if A.FR.ov("spd") then local e = A.FR.over("spd", b + d * st); if e then return e end; F.cmd("spd " .. b + d * st); return end
    if d > 0 and b >= hi then return hi .. " IS VMO: THE FASTEST FOR THIS PLANE" end
    if d < 0 and b <= lo then return lo .. " IS THE SLOWEST FOR THIS PLANE" end
    F.cmd("spd " .. clamp(b + d * st, lo, hi))
  end
  local sAuto = not M.spdSelMode
  local climbOut = M.lat == "RWY"      -- the first seconds after takeoff: still all automatic
  local hAuto = (M.lat == "LNAV" or M.lat == "LOC" or climbOut)
  local vAuto = (M.vert == "VNAV" or M.vert == "GS" or (climbOut and M.vert ~= "ALT"))
  local h = round(S.hdg or 0) % 360
  local tgtV = (F.T and F.T.spd and F.T.spd > 5) and F.T.spd or S.V
  -- - and + start from the number shown on the panel
  local hdg0 = (M.lat == "LNAV" or M.lat == "LOC") and NAV.crs or S.hdg
  local function hdg(d) local b = (M.lat == "HDG") and M.hdgSel or floor(hdg0 / 10 + 0.5) * 10; F.cmd("ap hdg " .. ((b + d) % 360)) end
  local function alt(d)
    local here = floor(S.y / 10 + 0.5) * 10
    local b = (M.vert == "ALT") and M.altSel or (vAuto and NAV.hTgt and floor(NAV.hTgt / 10 + 0.5) * 10) or here
    local lo, hi = min(CLO(), CHI(), (M.vert == "ALT") and b or here), CHI()
    if A.FR.ov("alt") and M.vert == "ALT" and (d > 0 and b >= hi or d < 0 and b <= lo) then local e = EZ.dialAsk(true, b + d, lo, hi); if e then return e end; F.cmd("ap alt " .. b + d); return "SELECTED ALTITUDE " .. hgt(M.altSel) end
    if M.vert == "ALT" and d > 0 and b >= hi then return "Y " .. hi .. " IS THE CEILING: THE AIR IS TOO THIN ABOVE" end
    if M.vert == "ALT" and d < 0 and b <= lo then return "NOT LOWER HERE: TOO CLOSE TO THE GROUND" end
    F.cmd("ap alt " .. clamp(b + d, lo, hi)); return A.FR.lowSay(M.altSel) or vAuto and M.vert == "ALT" and PLAN.dest and "STAYS AT " .. hgt(M.altSel) .. " UNTIL YOU TAP AUTO" or nil
  end
  if M.athr == "OFF" then
    -- the pilot has the thrust (moved the lever): show it, let - / + nudge it one lever notch, AUTO hands it back
    local n = round((M.thrMan or 0) * 15)
    row(8, "THRUST", fmt("%d m/s BY HAND", round(S.V)), fmt("%d%%", round(n / 15 * 100)), false, "AUTO", "-", "+",
      function() F.cmd("thr " .. clamp(n - 1, 0, 15) / 15) end, function() F.cmd("thr " .. clamp(n + 1, 0, 15) / 15) end,
      function() F.cmd("spd managed") end)
  else
    row(8, "SPEED", fmt("now %d m/s", round(S.V)), tostring(round(sAuto and tgtV or M.spdSel)), sAuto, "AUTO", "-", "+",
      function() return spd(-1) end, function() return spd(1) end, function() F.cmd("spd managed") end, not sAuto and EZ.bad("spd", M.spdSel))
  end
  row(11, "HDG", fmt("now %03d %s", h, EZDIR[floor((h + 22.5) / 45) % 8 + 1]),
    fmt("%03d", round((climbOut and h) or (hAuto and (NAV.crs or h)) or (M.hdgSel or h)) % 360), hAuto, "AUTO", "\17", "\16",
    function() hdg(-10) end, function() hdg(10) end,
    function() if PLAN.dest or #PLAN.wps > 0 then F.cmd("lnav") else return "NO DESTINATION YET - PICK ONE IN AIRPORTS" end end)
  row(14, "ALT", "now " .. hgt(S.y), hgt(vAuto and (NAV.hTgt or S.y) or (M.altSel or S.y)), vAuto, "AUTO", "\31", "\30",
    function() return alt(-10) end, function() return alt(10) end, function() F.cmd("ap vnav") end, M.vert == "ALT" and EZ.badAlt(M.altSel))
  if M.vert == "ALT" then      -- how fast it may climb or sink to that height: each tap the next one, then automatic again
    btn(t, 19, 14, 25, 14, M.rate and (M.rate .. " m/s") or M.rateA and fmt("%.1f\176", M.rateA) or "V/S", EZ.badRate() and colors.red or colors.gray, EZ.badRate() and colors.white or (M.rate or M.rateA) and colors.yellow or colors.white, function()
      if M.rateA then F.cmd("rate auto"); return "VERTICAL SPEED: AUTO" end
      local nx; local _, top = A.FR.lim("rate"); for _, r in ipairs({ 1, 2, 3, 5, 8 }) do if not nx and r > (M.rate or 0) and r <= top then nx = r end end
      F.cmd("rate " .. (nx or "auto")); return nx and "VERTICAL SPEED " .. nx .. " m/s" or "VERTICAL SPEED: AUTO" end)
  end
end

-- the number on the panel was tapped: directions and big steps (with - and + a turn round took 18 taps)
-- one setting on one line:  label  [-] value [+]
local function stepRow(t, y, label, val, dn, up, c)
  tx(t, 2, y, label, colors.lightGray, colors.black)
  btn(t, 14, y, 16, y, "-", colors.gray, colors.white, dn)
  local v = tostring(val); tx(t, 17 + floor((6 - #v) / 2), y, v:sub(1, 6), c or colors.white, colors.black)
  btn(t, 23, y, 25, y, "+", colors.gray, colors.white, up); t.setBackgroundColor(colors.black)      -- (what is written next stood on grey)
end
-- a number typed in: field + SET
function EZ.exact(t, y, lbl, put)
  EZ.dl = EZ.dl or { v = "" }; local f = EZ.dl
  tx(t, 2, y, lbl, colors.lightGray, colors.black); EZ.fld(t, f, "v", 13, y, 6)
  btn(t, 20, y, 25, y, "SET", colors.blue, colors.white, function()
    local v = tonumber(f.v); if not v then f.focus = "v"; EZ.padOff = nil; return "TAP THE FIELD, TYPE THE NUMBER, THEN SET" end
    f.v = ""; local s, no = put(v); if no then f.focus = "v" else f.focus = nil end; return s end)
end
-- the terrain line: "no ground on this server is higher than Y n". One tap on a number, - and +, or typed in
function EZ.scrLine(t)
  local FR = A.FR; local terr = FR.terr or {}; local top = terr.top
  local function done() return tostring(M.msg):sub(1, 49) end
  tx(t, 2, 3, "TERRAIN LINE", colors.cyan, colors.black)
  tx(t, 2, 4, "The highest mountain on", colors.lightGray, colors.black); tx(t, 2, 5, "this server reaches Y:", colors.lightGray, colors.black)
  for i, v in ipairs({ "FLAT", 100, 150, 200, 256, 320, 350, 400, 500 }) do
    local x, y = 2 + (i - 1) % 3 * 8, 6 + floor((i - 1) / 3) * 2; local on = (i == 1) and terr.kind == "flat" or top == v
    EZ.sw(t, x, y, x + ((x == 18) and 7 or 6), tostring(v), on, function() F.cmd("terrain " .. (i == 1 and "off" or v)); EZ.scr = nil; return done() end, colors.blue); EZ.hits[#EZ.hits][6] = "LINE " .. v
  end
  stepRow(t, 12, "Line", top and hgt(top) or (terr.kind and "FLAT" or "?"), function() if not top then return "NO TERRAIN LINE YET" end; F.cmd("terrain " .. top - 10); return done() end,
    function() F.cmd("terrain " .. (top or CFG.groundY or 63) + 10); return done() end, top and colors.yellow or colors.white)
  EZ.exact(t, 13, "or type it", function(v) if v < -64 or v > 2000 then return "THE LINE: FROM Y -64 TO Y 2000", true end; F.cmd("terrain " .. round(v)); return done() end)
  local m, thin = FR.msa()
  if m then tx(t, 2, 14, fmt("MSA Y %d: 40 m above it", m), thin and colors.red or colors.lime, colors.black); if thin then tx(t, 2, 15, "too high for this air", colors.red, colors.black) end end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil end } })
end
function EZ.toFinal(y)
  return y, ezArmed("fin") and "TAP AGAIN" or "DIRECT TO FINAL", ezArmed("fin") and colors.orange or colors.blue, colors.white, function()
    if S.onGround or M.phase ~= "AIR" or not M.ap then return "ONLY WHILE FLYING" end
    if not PLAN.dest then return "NO DESTINATION YET: TAP DIVERT" end
    if M.liftT or M.depHill or A.FR.gaAt and S.clk - A.FR.gaAt < 20 then return "WAIT: STILL CLIMBING OUT" end
    if not ezArm("fin") then return (#PLAN.wps > 0 and "SKIPS WAYPOINTS, " or "") .. "FLIES TO THE FINAL. TAP AGAIN" end
    F.cmd("dir FAF"); F.cmd("auto"); EZ.scr = nil; EZ.tab = "fly"      -- (auto: a height or speed set by hand would keep it from landing)
    return "FLIES TO THE FINAL OF " .. aptOf(PLAN.dest) .. " AND LANDS" end
end
function EZ.dialAsk(up, v, lo, hi)      -- OVERRIDE on the pages SELECT ALTITUDE and SELECT SPEED: a warning first, or nil
  if not up then return A.FR.over("spd", v) end
  local g = S.y - (S.ra or 0); if v < round(lo) then if v < g + CFG.gearOffset + 5 then return "THAT IS IN THE GROUND" end; return A.FR.ask("alt-", "SO LOW IT MAY HIT THE GROUND") end
  if v > round(hi) then if v > 2000 then return "NOT EVEN WITH OVERRIDE: UP TO Y 2000" end; return A.FR.ask("alt+", "ABOVE ITS CEILING: MAY STALL") end
end
function EZ.scrDial(t)
  local k = EZ.dial
  if not (M.ap and M.phase == "AIR" and not M.hold and not A.FR.em) or M.athr == "OFF" and k == "SPEED" then EZ.scr = nil; return end
  local function back(s) EZ.scr = nil; return s end
  if k == "HDG" then
    local tg = (M.lat == "HDG" and M.hdgSel) or round(S.hdg)
    tx(t, 2, 3, "SELECT HEADING", colors.cyan, colors.black); tx(t, 2, 4, fmt("now %03d %s", round(S.hdg) % 360, EZDIR[floor((S.hdg % 360 + 22.5) / 45) % 8 + 1]), colors.lightGray)
    for i, d in ipairs(EZDIR) do
      local x, y = 2 + ((i - 1) % 4) * 6, 6 + floor((i - 1) / 4) * 2; local on = M.lat == "HDG" and M.hdgSel == (i - 1) * 45
      EZ.sw(t, x, y, x + 5 - ((i % 4 == 0) and 0 or 1), d, on, function() F.cmd("ap hdg " .. (i - 1) * 45); return back("TURNING TO " .. d .. fmt(" (%03d)", (i - 1) * 45)) end, colors.blue)
    end
    for i, q in ipairs({ { "\17 90", -90 }, { "\17 30", -30 }, { "30 \16", 30 }, { "90 \16", 90 } }) do
      local x = 2 + (i - 1) * 6; btn(t, x, 11, x + 4 + floor(i / 4), 11, q[1], colors.gray, colors.white, function() local v = (tg + q[2]) % 360; F.cmd("ap hdg " .. v); return fmt("TURNING TO %03d", v) end) end
    tx(t, 2, 10, "or turn by degrees:", colors.lightGray, colors.black)
    if M.lat == "HDG" then tx(t, 2, 5, fmt("selected %03d", round(M.hdgSel)), colors.yellow, colors.black) end
    EZ.exact(t, 13, "or type it", function(v) if v < 0 or v > 360 then return "A HEADING IS 0 TO 360", true end; v = round(v) % 360; F.cmd("ap hdg " .. v); return back(fmt("TURNING TO %03d", v)) end)
    if PLAN.dest then local y, l, c, fg, fn = EZ.toFinal(15); btn(t, 2, y, 25, y, l, c, fg, fn) end
    bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil end }, { "LNAV (AUTO)", M.lat ~= "HDG" and colors.green or colors.blue, nil, function()
      if PLAN.dest or #PLAN.wps > 0 then F.cmd("lnav"); return back() end; return "NO DESTINATION YET: TAP DIVERT" end, M.lat ~= "HDG" } })
    return
  end
  local up = k == "ALT"
  tx(t, 2, 3, up and "SELECT ALTITUDE" or "SELECT SPEED", colors.cyan, colors.black)
  tx(t, 2, 4, up and "now " .. hgt(S.y) or fmt("now %d m/s", round(S.V)), colors.lightGray)
  local own = up and M.vert == "ALT" or not up and M.spdSelMode
  local at = (up and (own and M.altSel or NAV.hTgt or S.y)) or (not up and (own and M.spdSel or F.T and F.T.spd and F.T.spd > 5 and F.T.spd or S.V))
  tx(t, 2, 5, (own and "selected " or "managed ") .. (up and hgt(at) or round(at) .. " m/s"), own and ((up and EZ.badAlt(at) or not up and EZ.bad("spd", at)) and colors.red or colors.yellow) or colors.lightGray)
  local lo, hi = up and min(CLO(), CHI(), own and at or S.y) or A.FR.spdLo(), up and CHI() or CFG.Vmo or 130
  local function to(v) if A.FR.ov(up and "alt" or "spd") then local e = EZ.dialAsk(up, v, lo, hi); if e then return e end; v = up and round(v) or round(A.FR.rkClamp("spd", v)) else v = round(clamp(v, lo, hi)) end; F.cmd((up and "ap alt " or "spd ") .. v)
    if up and A.FR.lowSay(v) then return A.FR.lowSay(v) end
    return (up and "SELECTED ALTITUDE " .. hgt(v) or "FLIES " .. v .. " m/s") .. ((v >= round(hi)) and (up and ": THE CEILING" or ": THE FASTEST") or (v <= round(lo)) and (up and ": NOT LOWER HERE" or ": THE SLOWEST") or "") end
  for i, d in ipairs(up and { -100, -50, 50, 100 } or { -20, -10, 10, 20 }) do
    local x = 2 + (i - 1) * 6; btn(t, x, 7, x + 4 + floor(i / 4), 8, fmt("%+d", d), colors.gray, colors.white, function() return to((up and floor(at / 10 + 0.5) * 10 or at) + d) end) end
  -- (a slip of the finger, 18 for 180, sent it down to 35 m above the ground: a typed number out of range is refused)
  EZ.exact(t, 15, "or type it", function(v)
    if not A.FR.ov(up and "alt" or "spd") and (v < floor(lo) or v > math.ceil(hi)) then return fmt(up and "ALTITUDE: FROM Y %d TO Y %d" or "SPEED: FROM %d TO %d m/s", math.ceil(lo), floor(hi)), true end
    return to(v) end)
  if not up then EZ.safeAt(t, 9, "spd") end
  if not up then btn(t, 2, 13, 25, 13, "THRUST BY HAND", colors.gray, colors.white, function() F.cmd("athr off"); return back("YOU SET THE THRUST NOW. AUTO GIVES IT BACK") end)
  else      -- how it gets there: metres per second, or the angle of the path; - below the lowest = automatic
    local vs, an = M.rate, M.rateA; local function need() if M.vert ~= "ALT" then return "FIRST SELECT AN ALTITUDE" end end
    stepRow(t, 12, EZ.safeLb("V/S m/s", "V/S", "rate"), vs or "auto", function() local e = need(); if e then return e end; F.cmd("rate " .. ((vs and vs > 1) and max(vs - (vs > 11 and 2 or 1), 1) or "auto")) end,
      function() local e = need(); if e then return e end; local n = floor(vs or 0) + ((vs or 0) >= 10 and 2 or 1); e = A.FR.over("rate", n, nil, "FASTER IS NOT SAFE FOR THIS PLANE"); if e then return e end; F.cmd("rate " .. n) end, vs and (EZ.bad("rate", vs) and colors.red or colors.yellow) or colors.cyan)
    stepRow(t, 13, EZ.safeLb("FPA", "FPA", "rfpa"), an and fmt("%.1f\176", an) or "auto", function() local e = need(); if e then return e end; F.cmd((an and an > 0.5) and "rate fpa " .. an - 0.5 or "rate auto") end,
      function() local e = need(); if e then return e end; local n = (an or 0.5) + 0.5; e = A.FR.over("rfpa", n, nil, "STEEPER IS NOT SAFE FOR THIS PLANE"); if e then return e end; F.cmd("rate fpa " .. n) end, an and (EZ.bad("rfpa", an) and colors.red or colors.yellow) or colors.cyan)
    if A.FR.ov("alt") then tx(t, 2, 9, fmt("safe Y %d-%d", math.ceil(min(CLO(), CHI())), floor(CHI())), colors.lime, colors.black) end
  end
  if up and PLAN.dest and not own then EZ.crzRow(t, 14) end
  if up then btn(t, 2, 10, 25, 10, "LEVEL OFF", colors.blue, colors.white, function() F.cmd("level"); return back("LEVELS OFF AT " .. hgt(M.altSel)) end)
  else for i, q in ipairs({ { "SLOWEST", lo }, { "NORMAL", CFG.Vcrz }, { "FASTEST", hi } }) do local x = 2 + (i - 1) * 8
    btn(t, x, 10, x + 6 + floor(i / 3), 11, q[1], colors.blue, colors.white, function() return to(q[2]) end) end end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil end }, { "AUTO", own and colors.blue or colors.green, nil, function() F.cmd(up and "ap vnav" or "spd managed"); return back() end, not own } })
end

-- page buttons for lists that do not fit on one screen (same place on every list)
local function pager(t, count, per)
  local pages = max(1, math.ceil(count / per))
  EZ.pg = clamp(EZ.pg, 0, pages - 1)
  if pages > 1 then
    local n = fmt("%d/%d", EZ.pg + 1, pages); tx(t, 17 - #n, 3, n, colors.lightGray, colors.black)
    btn(t, 18, 3, 20, 3, "\30", colors.gray, colors.white, function() EZ.pg = (EZ.pg - 1) % pages end)      -- (round and round)
    btn(t, 22, 3, 24, 3, "\31", colors.gray, colors.white, function() EZ.pg = (EZ.pg + 1) % pages end)
  end
end
function EZ.toLand(t, y)      -- this line is a button: the landing page
  tx(t, 25, y, "\16", colors.cyan); EZ.hits[#EZ.hits + 1] = { 2, y, 25, y, function() EZ.scr = "land"; EZ.pg = 0 end, "LANDING" }
end
-- the search bar of a list, in row 4 (id = which list, name = the word of an entry that is searched): gives back what fits.
-- A tap opens the keys, on a real keyboard one just types
function EZ.find(t, id, L, name)
  local f = EZ.fnd; if f and f.id ~= id then f = nil end
  if #L < 2 and not (f and f.name ~= "") then EZ.fnd = nil; return L end
  f = f or { id = id, name = "", max = 9, focus = "name", find = true, t = 0 }; EZ.fnd = f; EZ.fndS = true
  if f.on and ezNow() - f.t > 30 then f.on = nil end      -- (forgotten keys must not hold up the next takeoff)
  local r = MC.match(f.name, L, name); local bg, fg = f.on and colors.white or colors.lightGray, colors.black      -- (a light field: something to type into)
  fill(t, 2, 4, 25, 4, bg)
  if f.name == "" and not f.on then tx(t, 3, 4, "SEARCH", fg, bg)
  else tx(t, 3, 4, f.name .. (f.on and floor(ezNow() * 2) % 2 == 0 and "_" or ""), fg, bg) end
  EZ.hits[#EZ.hits + 1] = { 2, 4, 25, 4, function() f.on = true; f.t = ezNow(); EZ.padOff = nil end, "SEARCH" }
  if f.name ~= "" then
    local n = fmt("%d of %d", #r, #L); tx(t, 22 - #n, 4, n, #r == 0 and colors.red or colors.gray, bg)
    btn(t, 23, 4, 25, 4, "X", colors.red, colors.white, function() f.name = ""; f.on = nil; EZ.pg = 0 end); EZ.hits[#EZ.hits][6] = "END SEARCH"
    if #r == 0 then tx(t, 2, 6, "Nothing with " .. f.name .. ".", colors.lightGray, colors.black) end
  end
  return r
end
-- the trip as a list: every stop can be moved or removed with one tap (also in flight)
local function scrRoute(t)
  tx(t, 2, 3, "F-PLAN", colors.cyan, colors.black)
  local n = #PLAN.wps
  local aid = activeId()
  -- the stops before the one it flies to are behind it (all of them once it flies to the airport)
  local ahead = S.onGround and 1 or aid and ((type(aid) == "number") and findId(PLAN, aid) or n + 1) or 1
  local per = 9
  pager(t, n, per)
  local function edit(fn) local e = easyEdit(fn); if type(e) == "string" then return e end end
  local y = 4
  for k = 1, per do
    local i = EZ.pg * per + k; local w = PLAN.wps[i]
    if w then
      local act = (aid == w.id)
      btn(t, 2, y, 16, y, "", colors.black, colors.white, function() EZ.scr = "stop"; EZ.stop = w.id end)      -- the name: fly there now, circle there
      tx(t, 2, y, (act and "\16" or " ") .. fmt("%-7s", tostring(w.name or "?"):sub(1, 7)) .. (w.hold and "\7" or " "), act and colors.cyan or i < ahead and colors.lightGray or colors.white, colors.black)
      tx(t, 11, y, i < ahead and "  done" or fmt("%6s", (kmTxt(dist(w.x, w.z)):gsub(" km", "k"))), colors.lightGray)
      btn(t, 18, y, 19, y, "\30", colors.gray, colors.white, function()
        if i > 1 then return edit(function(P2) P2.wps[i], P2.wps[i - 1] = P2.wps[i - 1], P2.wps[i] end) end; return "THAT IS THE FIRST ONE ALREADY" end)
      btn(t, 21, y, 22, y, "\31", colors.gray, colors.white, function()
        if i < n then return edit(function(P2) P2.wps[i], P2.wps[i + 1] = P2.wps[i + 1], P2.wps[i] end) end; return "THAT IS THE LAST ONE ALREADY" end)
      btn(t, 24, y, 25, y, "X", colors.red, colors.white, function()
        local nm = w.name; return edit(function(P2) table.remove(P2.wps, i) end) or ("REMOVED " .. tostring(nm)) end)
      y = y + 1
    end
  end
  if n == 0 then tx(t, 2, y, "no waypoints: direct", colors.lightGray, colors.black); y = y + 1 end
  tx(t, 2, y, PLAN.dest and ("\4 LAND " .. aptOf(PLAN.dest) .. " rwy " .. rwyNm(PLAN.dest)) or n > 0 and "\4 no runway: it circles" or "\4 no destination yet",
    PLAN.dest and colors.lime or n > 0 and colors.lightGray or colors.orange, colors.black)
  if not PLAN.dest then tx(t, 25, y, "\16", colors.cyan); EZ.hits[#EZ.hits + 1] = { 2, y, 25, y, function() EZ.tab = "fly"; EZ.scr = "pick"; EZ.pg = 0 end, "PICK DESTINATION" } end
  if PLAN.dest then EZ.toLand(t, y); y = y + 1
    local L = A.FR.legs()
    btn(t, 2, y, 25, y, #L == 0 and "+ THEN FLY ON TO" or "", #L == 0 and colors.gray or colors.black, colors.white, function() EZ.scr = "legs"; EZ.pg = 0 end)
    if #L > 0 then EZ.hits[#EZ.hits][6] = "FURTHER LANDINGS"; tx(t, 2, y, "\4 " .. EZ.thenTo(22), colors.lime, colors.black); tx(t, 25, y, "\16", colors.cyan) end
  end
  if n > 0 and y < 14 then tx(t, 2, 14, "tap a waypoint: edit it", colors.lightGray, colors.black) end
  if y < 15 then tx(t, 2, 15, "MAP: tap a place to add", colors.lightGray, colors.black) end
  bottom(t, {
    { "+ WAYPOINT", colors.blue, nil, function() EZ.anyP = nil; EZ.scr = "stops"; EZ.pg = 0 end },
    { ezArmed("clr") and "TAP AGAIN" or "CLEAR WPTS", ezArmed("clr") and colors.orange or colors.gray, nil,
      function() if n == 0 then return "THERE ARE NO WAYPOINTS" end; if ezArm("clr") then return edit(function(P2) P2.wps = {} end) or "ALL WAYPOINTS REMOVED" end end },
    { "SAVE F-PLN", colors.blue, nil, function()
        if not PLAN.dest and n == 0 then return "FIRST PICK A DESTINATION" end
        local nm, k = PLAN.dest and aptOf(PLAN.dest) or tostring(PLAN.wps[n].name):sub(1, 6), 1; while ROUTES[nm .. " " .. k] do k = k + 1 end; nm = nm .. " " .. k
        EZ.keep(nm); return "F-PLN SAVED AS " .. nm .. " (SEE MORE)" end },
  })
end
function EZ.keep(nm)
  local wps = {}; for i2, w in ipairs(PLAN.wps) do wps[i2] = deep(w); wps[i2].id = nil end
  ROUTES[nm] = { wps = wps, dest = PLAN.dest, orig = PLAN.orig, crz = PLAN.crz, legs = #A.FR.legs() > 0 and deep(PLAN.legs) or nil }; A.saveRoutes()
end
-- several landings: where it flies on to by itself after the destination
function EZ.thenTo(w)      -- "then HOME, FAR", as many as fit
  local L = A.FR.legs(); if #L == 0 then return end
  local s = "then " .. L[1]
  for i = 2, #L do
    local more = (i < #L) and " +" .. #L - i or ""
    if #s + #L[i] + 2 + #more > w then return s .. " +" .. #L - i + 1 end
    s = s .. ", " .. L[i]
  end
  return s
end
function EZ.legDo(...) local e = A.FR.leg(...); return e and (e:gsub("^LEG: ", "")) or nil end
function EZ.scrLegs(t)
  local L = A.FR.legs(); local from = aptOf(PLAN.dest); if not from then EZ.scr = nil; return end
  tx(t, 2, 3, "AFTER " .. from .. " FLY ON TO", colors.cyan, colors.black)
  local lx, lz = APTS[PLAN.dest].x, APTS[PLAN.dest].z
  for i, a in ipairs(L) do
    local y = 3 + i * 2 - 1; local id = bestRwy(a); local r = id and APTS[id]; local bad = aptBad(a)
    tx(t, 2, y, i .. " " .. fmt("%-7s", a), colors.white, colors.black)
    local d = bad or r and kmTxt(sqrt((r.x - lx) ^ 2 + (r.z - lz) ^ 2)) or ""; tx(t, 21 - #d, y, d, bad and colors.red or colors.lightGray)
    btn(t, 23, y, 25, y, "X", colors.red, colors.white, function() return EZ.legDo("del", i) or ("REMOVED " .. a) end)
    if r then lx, lz = r.x, r.z end
  end
  if #L == 0 then
    tx(t, 2, 5, "Nothing yet: it stays", colors.lightGray, colors.black); tx(t, 2, 6, "at " .. from .. ".", colors.lightGray)
    tx(t, 2, 8, "Add a place: it lands at", colors.lightGray); tx(t, 2, 9, from .. ", waits 30 seconds", colors.lightGray); tx(t, 2, 10, "and takes off again.", colors.lightGray)
  else tx(t, 2, 14, "It waits 30 s after each", colors.lightGray, colors.black); tx(t, 2, 15, "landing, then takes off.", colors.lightGray) end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil end },
    { "+ ADD LANDING", colors.blue, nil, function() if #L >= 5 then return "FIVE FURTHER LANDINGS ARE THE MOST" end; EZ.scr = "legadd"; EZ.pg = 0 end } })
end
function EZ.scrLegAdd(t)
  tx(t, 2, 3, "FLY ON TO", colors.cyan, colors.black)
  local L = A.FR.legs(); local last = L[#L] or aptOf(PLAN.dest); if not last then EZ.scr = nil; return end
  local p = APTS[bestRwy(last) or PLAN.dest] or S
  local l = {}; for _, a in ipairs(aptList()) do if a.apt ~= last then a.d = sqrt((a.x - p.x) ^ 2 + (a.z - p.z) ^ 2); l[#l + 1] = a end end
  table.sort(l, function(a, b) return a.d < b.d end)
  local all = #l; l = EZ.find(t, "legadd", l, function(a) return a.apt end)
  local per = 5; pager(t, #l, per)
  for i = 1, per do
    local a = l[EZ.pg * per + i]; local y = 3 + i * 2
    if a then
      local bad = aptBad(a.apt)
      btn(t, 2, y, 25, y, "", colors.gray, colors.white, function()
        if bad then local id = bestRwy(a.apt); local e = not id and "NO RUNWAY AT " .. a.apt or A.FR.ask("land" .. id, "IT CANNOT LAND AT " .. a.apt .. ": " .. bad:upper()); if e then return A.FR.ov("land") and e or "IT CANNOT LAND AT " .. a.apt end; A.FR.rkAdd(id) end
        local e = EZ.legDo("add", a.apt); if e then return e end
        EZ.scr = "legs"; return "AFTER " .. last .. " IT FLIES ON TO " .. a.apt end)
      EZ.hits[#EZ.hits][6] = "TO " .. a.apt
      tx(t, 3, y, a.apt, colors.white, colors.gray); local d = bad or kmTxt(a.d); tx(t, 25 - #d, y, d, bad and colors.red or colors.lightGray)
    end
  end
  if all == 0 then tx(t, 2, 5, "No other airport saved.", colors.lightGray, colors.black); tx(t, 2, 6, "AIRPORTS > + NEW RUNWAY", colors.lightGray) end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "legs" end } })
end
function EZ.arr(i)      -- the direction in which the plane arrives at stop i
  local w, v = PLAN.wps[i], PLAN.wps[i - 1] or { x = S.x, z = S.z }
  return ((abs(v.x - w.x) + abs(v.z - w.z) < 1) and round(S.trk or S.hdg) or round(deg(atan2(w.x - v.x, -(w.z - v.z))))) % 360
end
-- one stop of the trip: skip to it, or circle over it (the "direct to" and the hold of an airliner)
local function scrStop(t)
  local i, w; for k, q in ipairs(PLAN.wps) do if q.id == EZ.stop then i, w = k, q end end
  if not w then EZ.scr = nil; return end      -- flown over or removed meanwhile
  local nm = tostring(w.name or "?")
  tx(t, 2, 3, ("WPT " .. nm):sub(1, 24), colors.cyan, colors.black)
  tx(t, 2, 4, "wpt " .. i .. " of " .. #PLAN.wps .. ", " .. kmTxt(dist(w.x, w.z)) .. " away", colors.lightGray)
  local here = M.hold and M.hold.id == w.id
  btn(t, 2, 5, 25, 5, ezArmed("dir") and "TAP AGAIN" or "DIRECT TO", ezArmed("dir") and colors.orange or colors.blue, colors.white, function()
    if S.onGround or (M.phase ~= "AIR" and M.phase ~= "APPROACH") then return "ONLY WHILE FLYING" end
    if not ezArm("dir") then return i > 1 and "SKIPS THE WAYPOINTS BEFORE IT. TAP AGAIN" or "TAP AGAIN: DIRECT TO " .. nm end
    F.cmd("dir " .. i); EZ.scr = nil; EZ.tab = "fly"; return "DIRECT TO " .. nm end)
  local pt = EZ.patTx(w)
  btn(t, 2, 7, 25, 7, w.hold and (w.hold.area and "SWEEP AN AREA: YES" or w.hold.orb and "CIRCLE ROUND IT: YES" or "HOLD THERE: YES") or "HOLD THERE: NO", w.hold and colors.purple or colors.gray, colors.white, function()
    if here then return "IT IS HOLDING THERE NOW: TAP EXIT HOLD ON FLY" end
    local arr = EZ.arr(i)
    local e = easyEdit(function(P2) local q = P2.wps[i]; if q.hold then q.hold = nil else q.hold = { crs = arr, turn = "R", legT = 10 } end end)
    if type(e) == "string" then return e end
    return w.hold and (w == EZ.lst() and "NO RUNWAY CHOSEN: IT CIRCLES THERE UNTIL YOU PICK ONE" or "NO HOLD AT " .. nm) or "IT WILL HOLD AT " .. nm end)
  if w.hold then btn(t, 2, 8, 25, 8, w.hold.area and "AREA: SIZE, LANES" or w.hold.orb and "CIRCLE: SIZE, ROUNDS" or "HOLD PATTERN", colors.blue, colors.white, function() EZ.scr = "circ"; EZ.circ = w.id end)
  else tx(t, 2, 8, pt or "it flies on to the next", colors.lightGray, colors.black) end
  -- the height to have there: climbs to it in good time, or is down to it by then. Lower than the cruise height it stays
  -- that low afterwards (a descent never climbs again), higher it goes back to the cruise height
  tx(t, 2, 10, "Altitude", colors.lightGray, colors.black); tx(t, 16, 10, w.alt and hgt(w.alt) or "as cruise", w.alt and colors.yellow or colors.white)
  local ty = w.altType or "@"
  if w.alt then btn(t, 2, 11, 25, 11, ({ ["@"] = "AT THIS ALTITUDE", A = "AT OR ABOVE THIS", B = "AT OR BELOW THIS" })[ty], colors.blue, colors.white, function()
    local nx = ({ ["@"] = "A", A = "B", B = "@" })[ty]
    local e = easyEdit(function(P2) P2.wps[i].altType = nx end); if type(e) == "string" then return e end
    return ({ ["@"] = "AT ", A = "AT OR ABOVE ", B = "AT OR BELOW " })[nx] .. hgt(w.alt) .. " AT " .. nm end) end
  local function high(d) return function()
    local rw = PLAN.dest and APTS[PLAN.dest]; local lo = min(max(CLO(), rw and rw.elev and round(rw.elev + 80 + CFG.gearOffset) or 0), CHI())
    local cz = round(PLAN.crz or CFG.crzAlt); local v = clamp((floor((w.alt or cz) / 10) + d) * 10, lo, CHI())
    if v == w.alt then return (d > 0) and "THE CEILING FOR THIS PLANE" or "NOT LOWER HERE: IT KEEPS CLEAR OF THE GROUND" end
    local e = easyEdit(function(P2) local q = P2.wps[i]; q.alt = v; q.altType = ty end); if type(e) == "string" then return e end
    return "AT " .. nm .. ": " .. hgt(v) .. ((ty ~= "A" and v < cz) and ", AND IT STAYS SO LOW AFTERWARDS" or "") end end
  btn(t, 2, 12, 6, 12, "-", colors.gray, colors.white, high(-1)); btn(t, 8, 12, 12, 12, "+", colors.gray, colors.white, high(1))
  -- the speed on the way to this stop; safe limits as on the panel
  local st = (CFG.Vcrz or 80) < 50 and 2 or 5
  local function spd(d) return function()
    local lo, hi = A.FR.spdLo(), CFG.Vmo or 130; local v = clamp((w.spd or floor(CFG.Vcrz / st + 0.5) * st) + d * st, lo, hi)
    if v == w.spd then return v .. ((d > 0) and " IS VMO: THE FASTEST FOR THIS PLANE" or " IS THE SLOWEST FOR THIS PLANE") end
    local e = easyEdit(function(P2) P2.wps[i].spd = v end); if type(e) == "string" then return e end
    return "ON THE WAY TO " .. nm .. ": " .. v .. " m/s" end end
  stepRow(t, 14, "Speed to it", w.spd or "auto", spd(-1), spd(1), w.spd and colors.yellow or colors.white)
  if w.spd then tx(t, 2, 15, "m/s on the way", colors.lightGray, colors.black); btn(t, 19, 15, 25, 15, "AUTO", colors.gray, colors.white, function()
    local e = easyEdit(function(P2) P2.wps[i].spd = nil end); return type(e) == "string" and e or "NORMAL SPEED TO " .. nm end) end
  EZ.sw(t, 14, 12, 25, "AS CRUISE", not w.alt, function()
    local e = easyEdit(function(P2) local q = P2.wps[i]; q.alt = nil; q.altType = nil end); return type(e) == "string" and e or "NO ALTITUDE LIMIT AT " .. nm end)
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil end }, { "SAVE THIS WPT", colors.blue, nil, function()
    local n = nm:upper():gsub("[^%w]", ""):sub(1, 6); if n == "" or WPDB[n] then n = genName("PT") end
    EZ.spot = { name = n, x = tostring(round(w.x)), z = tostring(round(w.z)), focus = "name", fresh = "name", spot = true, from = "stop" }; EZ.scr = "spot" end } })
end
-- how it circles: the circle being flown (EZ.circ = nil), or the one at a stop of the trip
function EZ.scrCirc(t)
  local i, w; for k, q in ipairs(PLAN.wps) do if EZ.circ and q.id == EZ.circ then i, w = k, q end end
  local live = M.hold and (not EZ.circ or M.hold.id == EZ.circ); if live and not i then for k, q in ipairs(PLAN.wps) do if q.id == M.hold.id then i, w = k, q end end end
  local R, li = F.ROUTE(); local h = live and R and R[li] and R[li].hold or (w and w.hold)
  if not h then EZ.scr = nil; return end      -- the circle is over
  tx(t, 2, 3, live and "THIS HOLD" or ("AT " .. tostring(w.name or "?") .. ": DO WHAT?"):sub(1, 24), colors.cyan, colors.black)
  local orb, ar = h.orb, h.area
  if i then local orb = w.hold and w.hold.orb      -- what it does there. While it circles there, too: a near place is reached before anybody can choose
    for n, q in ipairs({ { "OVER IT", 2, 8, not orb and not ar }, { "ROUND IT", 10, 17, orb, "ORB" }, { "AREA", 19, 25, ar, "AREA" } }) do
      EZ.sw(t, q[2], 4, q[3], q[1], q[4] and true or false, function() if q[4] then return "THAT IS CHOSEN ALREADY" end; EZ.circ = w.id
        local e = easyEdit(function(P2) local w2 = P2.wps[i]; local al = h.alt; w2.hold = EZ.newPat(w2, q[5]) or { crs = EZ.arr(i), turn = "R", legT = 10 }; w2.hold.alt = q[5] ~= "AREA" and al or nil end)
        return type(e) == "string" and e or ({ "HOLDS OVER THE PLACE", "CIRCLES ROUND THE PLACE", "FLIES OVER THE WHOLE AREA, LANE BY LANE" })[n] end) end end
  local function set(k, v, k2)      -- k = word of the command for the circle being flown, k2 = the same in the plan
    if live and not ar then F.cmd("hold " .. k .. " " .. tostring(v)); return end
    local e = easyEdit(function(P2) local q = P2.wps[i].hold; q[k2] = v; if k2 == "legT" then q.legD = nil end end)
    if type(e) == "string" then return e end
  end
  if ar then return EZ.arPage(t, i, w) end
  tx(t, 2, 5, "Turns", colors.lightGray, colors.black)
  for n, d in ipairs({ "L", "R" }) do
    local on = (h.turn or (orb and "-" or "R")) == d
    EZ.sw(t, n * 9 + 1, 5, n * 9 + 7, (d == "L") and "LEFT" or "RIGHT", on, function()
      if on then return "THAT IS CHOSEN ALREADY" end
      return set("turn", d, "turn") or (live and (orb and "TURNS ROUND IN A WIDE ARC" or "TURNS THE OTHER WAY FROM THE NEXT ROUND ON")) or ("IT WILL TURN " .. ((d == "L") and "LEFT" or "RIGHT")) end)
  end
  if orb then local o = { x = 0, z = 0, alt = w and w.alt, spd = w and w.spd, hold = h }; local r = A.FR.orbR(o)
    stepRow(t, 7, "Radius", EZ.mTx(orb), function() return set("orb", EZ.stp(orb, -1, 50, 30000), "orb") end, function() return set("orb", EZ.stp(orb, 1, 50, 30000), "orb") end, colors.yellow)
    tx(t, 2, 8, (r > orb * 1.03 and "tightest here: " .. kmTxt(r) or "one round: " .. max(1, round(A.FR.rt(6.28 * r / max((A.FR.patV(o)), 5)) / 60)) .. " min"), r > orb * 1.03 and colors.orange or colors.lightGray, colors.black)
  else
  -- the bends stay as they are, the straight pieces between them get longer
  local lt = h.legD and 999 or h.legT or 60; local sz = (lt < 30 and 1) or (lt < 90 and 2) or 3
  tx(t, 2, 7, "Size", colors.lightGray, colors.black)
  for n, q in ipairs({ { "SMALL", 12 }, { "MID", 60 }, { "BIG", 120 } }) do
    local x = ({ 8, 15, 20 })[n]; local on = sz == n
    EZ.sw(t, x, 7, x + ({ 5, 3, 5 })[n], q[1], on, function()
      return set("leg", q[2], "legT") or ({ "SMALL: ROUND", "LONGER: 1 MINUTE STRAIGHT ON EACH SIDE", "BIG: 2 MINUTES STRAIGHT ON EACH SIDE" })[n] end)
  end
  do local m = (h.legD and h.legD / max(S.gs > 20 and S.gs or CFG.Vcrz, 10) or h.legT or 60) / 60
    local function leg(d) return function() local v = clamp((floor(m * 4 + 0.5) + d) * 15, 15, 300); return set("leg", v, "legT") or fmt("%.1f MIN STRAIGHT ON EACH SIDE", v / 60) end end
    stepRow(t, 8, "Leg (min)", fmt("%.1f", m), leg(-1), leg(1)) end
  end
  local left = h.laps and max(1, h.laps - (live and M.hold.lap or 0))
  stepRow(t, 9, "Rounds", left or "-", function() if left then return set("laps", left > 1 and left - 1 or nil, "laps") end end,
    function() return set("laps", min((left or 0) + 1, 20), "laps") end, left and colors.yellow or colors.white)
  tx(t, 2, 10, left and ((live and A.FR.holdLast() or not live and w and w == EZ.lst()) and "then it waits there" or "then it flies on") or (live and A.FR.holdLast() or not live and w and w == EZ.lst()) and "until you pick a runway" or "until you tap EXIT HOLD", colors.lightGray, colors.black)
  if live then
    local hd = M.vert == "ALT"; local at = (hd and M.altSel) or h.alt or NAV.hTgt or S.y
    local function high(d) return function()
      local v = clamp((floor(at / 10 + 0.5) + d) * 10, min(CLO(), CHI(), S.y), CHI()); v = round(v)
      F.cmd((hd and "ap alt " or "hold alt ") .. v); return A.FR.lowSay(v) and tostring(M.msg) or "HOLDS AT " .. hgt(v) end end
    stepRow(t, 12, "Height", hgt(at), high(-1), high(1))
  elseif i and orb then local at = h.alt or w.alt or PLAN.crz or CFG.crzAlt
    local function high(d) return function() local v = clamp((floor(at / 10 + 0.5) + d) * 10, CLO(), CHI()); return set("", round(v), "alt") or "CIRCLES AT " .. hgt(v) end end
    stepRow(t, 12, "Altitude", hgt(at), high(-1), high(1), h.alt and colors.yellow or colors.cyan)
    if select(2, A.FR.orbTop(w, A.FR.orbR(w))) then tx(t, 2, 14, "! HILL OR ZONE IN IT:", colors.red, colors.black); tx(t, 2, 15, "  take another radius", colors.red) end
  elseif i then      -- the straight piece that ends over the stop: which way it is flown (the course of a hold)
    local arr = EZ.arr(i)
    local function crs(d) return function() local c = (floor((h.crs or 0) / 10 + 0.5) * 10 + d) % 360; return set("", c, "crs") or fmt("IT COMES OVER %s FLYING %03d", tostring(w.name or "?"), c) end end
    local own = h.crs ~= arr
    stepRow(t, 12, "Passes it", fmt("%03d %s", round(h.crs or 0), EZDIR[floor(((h.crs or 0) + 22.5) / 45) % 8 + 1]), crs(-10), crs(10), own and colors.yellow or colors.white)
    tx(t, 2, 13, "in this direction", colors.lightGray, colors.black)
    if own then btn(t, 19, 13, 25, 13, "AUTO", colors.gray, colors.white, function() return set("", arr, "crs") or "THE WAY IT ARRIVES THERE" end) end
    local at = h.alt or w.alt or PLAN.crz or CFG.crzAlt
    local function high(d) return function() local v = clamp((floor(at / 10 + 0.5) + d) * 10, CLO(), CHI()); return set("", round(v), "alt") or "HOLDS AT " .. hgt(v) end end
    stepRow(t, 15, "Hold alt", hgt(at), high(-1), high(1), h.alt and colors.yellow or colors.cyan)
    EZ.hits[#EZ.hits + 1] = { 17, 15, 22, 15, function() if not h.alt then return "AUTOMATIC ALREADY" end; return set("", nil, "alt") or "HOLDS AT THE ALTITUDE IT ARRIVES WITH" end, "Hold alt AUTO" }
  end
  EZ.circEnd(t, live, w)
end
function EZ.circEnd(t, live, w)
  local b = { { "BACK", colors.gray, nil, function() EZ.stop = w and w.id; EZ.scr = (not live or EZ.circ) and w and "stop" or nil end } }
  if w and w == EZ.lst() then b[2] = { S.onGround and "OK, NEXT: TAKE OFF" or "OK", colors.green, nil, function() EZ.scr = nil; EZ.tab = "fly" end }; if w.hold and w.hold.area then b[1] = { "MAP", colors.blue, nil, function() EZ.tab = "map"; EZ.scr = nil; EZ.mz, EZ.mc = nil, nil end } end end
  bottom(t, b)
end
-- an area flown in lanes: how wide, how long, how far apart, which way
function EZ.arPage(t, i, w)
  local a, h = w.hold.area, w.hold
  local L = not S.onGround and A.FR.arCur(); L = L and L.id == w.id and L.ar > 1
  local function set(f, k) local e = easyEdit(function(P2) f(P2.wps[i].hold, P2.wps[i]) end); if type(e) == "string" then return e end; return L and not k and "THE AREA BEGINS AGAIN WITH THIS" or nil end
  local function row(y, l, k, lo, hi) local v = a[k]; stepRow(t, y, l, EZ.mTx(v), function() return set(function(q) q.area[k] = EZ.stp(v, -1, lo, hi) end) end, function() return set(function(q) q.area[k] = EZ.stp(v, 1, lo, hi) end) end, colors.yellow) end
  row(6, "Width", "w", 100, 50000); row(7, "Length", "l", 100, 50000); row(8, "Lane gap", "s", 10, 10000)
  local c = round(h.crs or 0) % 180; local function dir(d) return function() return set(function(q) q.crs = (c + d) % 180 end) end end
  stepRow(t, 9, "Lanes run", ({ [0] = "N - S", [45] = "NE-SW", [90] = "W - E", [135] = "NW-SE" })[c] or fmt("%03d", c), dir(-15), dir(15))
  local o = A.FR.arRoute(w, i, S.x, S.z); local n = o[1] and o[1].arN or 0; local gap = max(a.s, a.w / 40)
  if n > 0 then local T = A.FR.circT({ { x = w.x, z = w.z, alt = w.alt, spd = w.spd, hold = h, id = w.id } }, 1); T = A.FR.rt(T) / 60; tx(t, 2, 11, fmt("%d lane%s, about %s", max(1, math.ceil(a.w / gap - 0.05)), n == 1 and "" or "s", T > 99 and fmt("%.1f h", T / 60) or max(1, round(T)) .. " min"), colors.white, colors.black) else tx(t, 2, 11, "flown already", colors.lime, colors.black) end
  if gap > a.s + 1 then tx(t, 2, 12, "gap " .. EZ.mTx(round(gap)) .. ": 40 at most", colors.orange, colors.black) end
  local at = w.alt or PLAN.crz or CFG.crzAlt
  local function high(d) return function() local v = round(clamp((floor(at / 10 + 0.5) + d) * 10, CLO(), CHI())); return set(function(_, q) q.alt = v; q.altType = "@" end, true) or "OVER THE AREA AT " .. hgt(v) end end
  stepRow(t, 13, "Altitude", hgt(at), high(-1), high(1), w.alt and colors.yellow or colors.cyan)
  tx(t, 2, 15, w == EZ.lst() and "Then it circles + waits." or "Then it flies on.", colors.lightGray, colors.black)
  EZ.circEnd(t, false, w)
end
-- where the trip ends: which end of the runway, and how steeply down to it
function EZ.rn(id, low) local p = APTS[id] and APTS[id].pad; return (low and (p and "pad " or "runway ") or p and "Pad " or "Runway ") .. rwyNm(id) end
function EZ.scrLand(t)
  local apt = aptOf(PLAN.dest); if not apt then EZ.scr = nil; return end
  tx(t, 2, 3, "ARRIVAL " .. apt, colors.cyan, colors.black)
  local l = rwysOf(apt); local per = 2
  if #l > per then      -- (the title takes the place of the usual page buttons)
    local pages = math.ceil(#l / per); EZ.pg = clamp(EZ.pg, 0, pages - 1)
    btn(t, 20, 3, 25, 3, fmt("%d/%d \31", EZ.pg + 1, pages), colors.gray, colors.white, function() EZ.pg = (EZ.pg + 1) % pages end)
  else EZ.pg = 0 end
  local R, li = F.ROUTE(); local cur = R and R[li]
  local late = not S.onGround and (M.phase ~= "AIR" or (M.lat == "LNAV" and cur and (cur.kind == "faf" or cur.kind == "rwy")))
  tx(t, 2, 4, "Landing runway:", colors.lightGray, colors.black)
  for k = 1, per do
    local id = l[EZ.pg * per + k]; local y = 2 + k * 3
    if id then
      local r = APTS[id]; local on = id == PLAN.dest; local bad = A.FR.noUse(id); local arm = ezArmed("ld" .. id)
      local bg = arm and colors.orange or (on and colors.green) or colors.gray
      btn(t, 2, y, 25, y + 1, "", bg, colors.white, function()
        if on then return "THAT IS WHERE IT LANDS NOW" end
        if bad and not A.FR.ov("land") then return bad end
        if S.onGround and (M.phase == "TAKEOFF" or M.phase == "ROLLOUT") then return "NOT WHILE IT IS ROLLING. TRY AGAIN IN A MOMENT" end
        if late then return "TOO LATE: ON FINAL APPROACH" end
        if bad then local e = A.FR.ask("land" .. id, bad); if e then return e end
        elseif not S.onGround and not ezArm("ld" .. id) then return "LAND ON RUNWAY " .. rwyNm(id) .. " INSTEAD? TAP AGAIN" end
        if EZ.round == PLAN.dest then EZ.round = id end
        F.cmd("dest " .. id); EZ.tripLen = nil; return (not S.onGround and M.hold and not M.holdExit and "TAP EXIT HOLD ON FLY TO LEAVE FOR RUNWAY " or "IT WILL LAND ON RUNWAY ") .. rwyNm(id) end)
      EZ.hits[#EZ.hits][6] = "RUNWAY " .. rwyNm(id)
      tx(t, 3, y, EZ.rn(id), arm and colors.black or colors.white, bg)
      if on then tx(t, 20, y, "CHOSEN", colors.white, bg) end
      local flies = "flying " .. EZDIR[floor(((r.crs or 0) % 360 + 22.5) / 45) % 8 + 1]
      if r.pad then flies = "straight down" end; tx(t, 3, y + 1, arm and "TAP AGAIN" or bad and "cannot land this way" or flies, bad and colors.red or arm and colors.black or on and colors.white or colors.lightGray, bg)
      if r.len and not bad then local m = r.len .. " m"; tx(t, 25 - #m, y + 1, m, arm and colors.black or on and colors.white or colors.lightGray, bg) end
    end
  end
  local rw = APTS[PLAN.dest]; local Ap = A.APP(rw); local a = rw.app or {}
  local lo, hi = 2, A.APPLIM.gs[2]
  local function gs(d) return function()
    if late then return "TOO LATE: ON FINAL APPROACH" end
    local v = EZ.gsNext(Ap, d)
    if A.FR.ov("gs") and (v > hi and not (A.FR.set.ext and not Ap.cv) or v < lo) then return (A.FR.appSet(PLAN.dest, "gs", Ap.gs + d)) end
    if v > hi and not (A.FR.set.ext and not Ap.cv) then return CFG.profile and "STEEPER THAN THIS IS NOT SAFE" or Ap.cv and "NOT STEEPER WITH A BEND" or "STEEPER: PERF > VERTICAL > LIMITS EXTENDED" elseif v < lo then return "FLATTER THAN THIS IS NOT SAFE" end
    return (A.FR.appSet(PLAN.dest, "gs", v)) end end
  EZ.setRow(t, 11, "Glideslope", EZ.gsTxt(Ap), (a.gs or a.sd) ~= nil, gs(-0.5), gs(0.5), function()
    if late then return "TOO LATE: ON FINAL APPROACH" end; return (A.FR.appSet(PLAN.dest, "gs", nil)) end, not Ap.stp and EZ.bad("gs", a.gs))
  tx(t, 2, 12, fmt("Vapp %d, final %s", round(Ap.vapp), kmTxt(Ap.fafDist)), colors.lightGray, colors.black)
  btn(t, 2, 14, 25, 14, "APPROACH SETUP", colors.blue, colors.white, function() EZ.scr = "app"; EZ.apB = "land"; EZ.apId = PLAN.dest end)
  if not S.onGround then local y, l, c, fg, fn = EZ.toFinal(15); btn(t, 2, y, 25, y, l, c, fg, fn) end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil end }, { "MISSED APPR", colors.blue, nil, function() EZ.scr = "abort"; EZ.abId = nil end } })
end
-- what the plane does after an aborted landing on this runway (the missed approach of an airliner). Read at the moment of the abort
function EZ.scrAbort(t)
  local id = EZ.abId and APTS[EZ.abId] and EZ.abId or PLAN.dest; local rw = id and APTS[id]; if not rw then EZ.scr = nil; return end
  local Ap = A.APP(rw); local L = Ap.side == "L"; local h = Ap.maHold or 0; local nh = tonumber(h) or 0; if nh > 1 then h = 1 end
  local function put(k, v) rw.app = rw.app or {}; rw.app[k] = v; if not next(rw.app) then rw.app = nil end; A.saveApts() end
  tx(t, 2, 3, "MISSED APPROACH", colors.cyan, colors.black)
  tx(t, 2, 4, "on " .. aptOf(id) .. " runway " .. rwyNm(id), colors.lightGray)
  tx(t, 2, 6, "It climbs, then turns", colors.lightGray)
  for n, q in ipairs({ "LEFT", "RIGHT" }) do local on = L == (n == 1)
    EZ.sw(t, n * 12 - 10, 7, n * 12 - 10 + 10 + n - 1, q, on, function()
      if on then return "THAT IS CHOSEN ALREADY" end; put("side", (n == 1) and "L" or nil); return "MISSED APPROACH: TURNS " .. q end) end
  tx(t, 2, 9, "and then", colors.lightGray, colors.black)
  for n, q in ipairs({ { 0, "NEW APPROACH AT ONCE", "IT FLIES A NEW APPROACH AT ONCE" }, { 1, nh > 1 and "HOLD " .. nh .. "x, THEN RETRY" or "HOLD ONCE, THEN RETRY", "HOLDS ONE LAP, THEN TRIES AGAIN. TAP = MORE LAPS" }, { "H", "HOLD AND WAIT", "IT HOLDS UNTIL YOU TAP EXIT HOLD" } }) do local on = h == q[1]
    EZ.sw(t, 2, 9 + n, 25, q[2], on, function()
      if n == 2 and nh >= 1 then local m = nh % 9 + 1; put("maHold", m); return m .. (m == 1 and " LAP" or " LAPS") .. " IN THE HOLD, THEN A NEW APPROACH" end
      put("maHold", (n > 1) and q[1] or nil); return q[3] end) end
  tx(t, 2, 13, "Turn away from hills.", colors.lightGray, colors.black)
  -- how high it climbs first (automatic: the cruise altitude)
  local ma = (rw.app or {}).maAlt; local au = max(Ap.fafAlt, PLAN.crz or CFG.crzAlt); local g = rw.elev or CFG.groundY or 63
  local function alt(d) return function()
    local v = (floor((ma or au) / 10 + 0.5) + d) * 10
    if v < g + CFG.gearOffset + 50 then return "NOT LOWER: TOO CLOSE TO THE GROUND" elseif v > CHI() then return "THE CEILING FOR THIS PLANE" end
    local e, ok = A.FR.appSet(id, "maAlt", v); return ok and "MISSED APPROACH: CLIMBS TO " .. hgt(v) or e end end
  EZ.setRow(t, 15, "Climbs to", hgt(ma or au), ma ~= nil, alt(-1), alt(1), function() local e, ok = A.FR.appSet(id, "maAlt", nil); return ok and "MISSED APPROACH: CLIMBS TO THE CRUISE ALTITUDE" or e end)
  local b = { { "BACK", colors.gray, nil, function() EZ.scr = EZ.abB or "land"; EZ.abB = nil end } }
  if L or h ~= 0 or ma then b[2] = { "ALL AUTO", colors.blue, nil, function() put("side", nil); put("maHold", nil); put("maAlt", nil); return "TURNS RIGHT AND TRIES AGAIN" end } end
  bottom(t, b)
end
local function scrStops(t)
  tx(t, 2, 3, EZ.anyP and "FLY WHERE?" or "ADD WAYPOINT", colors.cyan, colors.black)
  local l = {}
  for k, w in pairs(WPDB) do l[#l + 1] = { k = k, x = w.x, z = w.z, d = dist(w.x, w.z) } end
  table.sort(l, function(a, b) return a.d < b.d end)
  local all = #l; l = EZ.find(t, "stops", l, function(a) return a.k end)
  local per = 5
  pager(t, #l, per)
  for i = 1, per do
    local a = l[EZ.pg * per + i]; local y = 3 + i * 2
    if a then
      local k = "ws" .. a.k
      btn(t, 22, y, 25, y, ezArmed(k) and "SURE" or "X", ezArmed(k) and colors.orange or colors.red, colors.white, function()
        if ezArm(k) then WPDB[a.k] = nil; A.saveWpdb(); return "SAVED WAYPOINT " .. a.k .. " DELETED" end; return "DELETE WAYPOINT " .. a.k .. "? TAP AGAIN" end)
      btn(t, 2, y, 20, y, "", colors.gray, colors.white, function()
        return EZ.addWp({ name = a.k, x = a.x, z = a.z }) end)
      tx(t, 3, y, fmt("%-9s %s", a.k:sub(1, 9), kmTxt(a.d)), colors.white, colors.gray)
    end
  end
  if all == 0 then
    tx(t, 2, 5, "No saved waypoints yet.", colors.lightGray, colors.black)
    tx(t, 2, 6, "AIRPORTS > SAVE WPT HERE", colors.lightGray); tx(t, 2, 7, "saves where the plane is", colors.lightGray)
    tx(t, 2, 9, "Or tap a place on the", colors.lightGray); tx(t, 2, 10, "MAP: adds a waypoint.", colors.lightGray)
  end
  local b = { { "BACK", colors.gray, nil, function() EZ.scr = EZ.anyP and "pick" or nil; EZ.anyP = nil end } }
  if EZ.anyP then b[2] = { "RIGHT HERE", colors.blue, nil, function() return EZ.addWp({ name = genName("HERE"), x = S.x, z = S.z }) end } end
  b[#b + 1] = { "TYPE X AND Z", colors.blue, nil, function() EZ.spot = EZ.spot or { name = genName("PT"), x = "", z = "", focus = "x", spot = true }; EZ.spot.fresh = nil; EZ.scr = "spot" end }
  bottom(t, b)
end

-- saved trips: tap one to load it, X deletes it
local function scrTrips(t)
  tx(t, 2, 3, "F-PLANS", colors.cyan, colors.black)
  local ks = sortedKeys(ROUTES)
  local function pad(n) return (n:gsub("%d+", function(d) return ("0"):rep(4 - #d) .. d end)) end      -- FAR 2 comes before FAR 10
  table.sort(ks, function(a, b) return pad(a) < pad(b) end)
  local all = #ks; ks = EZ.find(t, "trips", ks)
  local per = 5
  pager(t, #ks, per)
  for i = 1, per do
    local n = ks[EZ.pg * per + i]; local y = 3 + i * 2
    if n then
      local k, r = "tr" .. n, ROUTES[n]
      btn(t, 22, y, 25, y, ezArmed(k) and "SURE" or "X", ezArmed(k) and colors.orange or colors.red, colors.white, function()
        if ezArm(k) then ROUTES[n] = nil; A.saveRoutes(); return "F-PLN " .. n .. " DELETED" end; return "DELETE F-PLN " .. n .. "? TAP AGAIN" end)
      btn(t, 2, y, 20, y, "", colors.gray, colors.white, function()
        if not S.onGround and not ezArm("rt" .. n) then return "FLY F-PLN " .. n .. " NOW? TAP AGAIN" end
        return ezLoadRoute(n) end)
      local s = #(r.wps or {}); local g = type(r.legs) == "table" and #r.legs or 0
      tx(t, 3, y, fmt("%-9s %s", n:sub(1, 9), g > 0 and "lands " .. g + 1 .. "x" or s == 0 and "direct" or s .. (s == 1 and " wpt" or " wpts")):sub(1, 18), colors.white, colors.gray)
    end
  end
  if all == 0 then
    tx(t, 2, 5, "No saved flight plans.", colors.lightGray, colors.black)
    tx(t, 2, 6, "FPLN > SAVE F-PLN keeps", colors.lightGray); tx(t, 2, 7, "the one you have now.", colors.lightGray)
  end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "more" end }, { "SAVE WITH A NAME", colors.blue, nil, function()
    if not PLAN.dest and #PLAN.wps == 0 then return "FIRST PICK A DESTINATION" end
    EZ.sv = { name = "", max = 9, focus = "name" }; EZ.scr = "saveas" end } })
end
function EZ.scrSaveAs(t)
  local f = EZ.sv; if not PLAN.dest and #PLAN.wps == 0 then EZ.scr = "trips"; return end
  tx(t, 2, 3, "SAVE FLIGHT PLAN", colors.cyan, colors.black)
  tx(t, 2, 5, ((PLAN.dest and "to " .. aptOf(PLAN.dest) or "no runway") .. ", " .. #PLAN.wps .. (#PLAN.wps == 1 and " waypoint" or " waypoints")):sub(1, 24), colors.white)
  tx(t, 2, 7, "Name", colors.lightGray, colors.black); EZ.fld(t, f, "name", 8, 7, 10)
  tx(t, 2, 9, "Tap the field and type.", colors.lightGray, colors.black)
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "trips" end }, { "SAVE", colors.green, nil, function()
    if f.name == "" then f.focus = "name"; return "GIVE IT A NAME" end
    if ROUTES[f.name] and not ezArm("sv" .. f.name) then return f.name .. " IS SAVED ALREADY - TAP AGAIN REPLACES IT" end
    EZ.keep(f.name); EZ.scr = "trips"; return "F-PLN SAVED AS " .. f.name end } })
end

-- runway form: name + both ends (typed, or HERE while standing on it); verdict shown before saving
local function openRwyForm(apt, id)      -- id: change this runway; only apt: one more runway at this airport
  -- a new runway that was started and not saved yet (the pilot looked at another page while driving to the other end)
  local back = EZ.scr == "apt" and "apt" or nil
  if not id and EZ.draft then EZ.form = EZ.draft; EZ.scr = "rwy"; EZ.form.back = back; if apt then EZ.form.name, EZ.form.into = apt, apt end; ezToast("GOING ON WITH THE RUNWAY YOU STARTED"); return end
  local f = { name = apt or "", x1 = "", z1 = "", x2 = "", z2 = "", y = "", focus = apt and "x2" or "name", apt = id and apt, into = not id and apt or nil, back = back }
  local r = id and APTS[id]
  if r then
    f.id = id; f.fresh = "x2"
    f.x1, f.z1, f.y = tostring(round(r.x)), tostring(round(r.z)), r.elev and tostring(round(r.elev)) or ""
    f.elev0, f.y0, f.elev2 = r.elev, f.y, r.elev2      -- two ends of different height stay as they are unless the number is changed
    if r.ex then f.x2, f.z2 = tostring(round(r.ex)), tostring(round(r.ez)) end
  elseif S.onGround then f.x1, f.z1, f.y = tostring(round(S.x)), tostring(round(S.z)), tostring(round(S.y - CFG.gearOffset)); f.at = f.x1 .. "," .. f.z1 end
  -- a name that is still free stands there already (the first key replaces it): with taps alone the form could not be saved before
  if not apt then local n, i = "HOME", 1; while bestRwy(n) or WPDB[n] do i = i + 1; n = "RWY" .. i end; f.name = n; f.fresh = "name" end
  EZ.form = f; EZ.scr = "rwy"; if not id then EZ.draft = f end
end
function EZ.fld(t, f, k, x, y, w)
  local on = f.focus == k
  local mark = on and f.fresh == k and f[k] ~= ""      -- just tapped: the whole number is marked, typing replaces it
  local bg = (mark and colors.cyan) or (on and colors.blue) or colors.gray
  fill(t, x, y, x + w - 1, y, bg)
  tx(t, x, y, (f[k] .. ((on and floor(ezNow() * 2) % 2 == 0) and "_" or "")):sub(1, w), mark and colors.black or colors.white, bg)
  EZ.hits[#EZ.hits + 1] = { x, y, x + w - 1, y, function() f.focus = k; f.fresh = k; EZ.padOff = nil end }
end
-- Nobody has a keyboard at a monitor: after a touch the keys for the field stand on the right, over the map. A key of the real keyboard or a
-- click in the computer's own window takes them away again (EZ.touch).
function EZ.pad(t)
  local f = EZ.typing(); local more = not f and EZ.scr == "more" and EZ.nameOn
  if EZ.scr ~= "more" then EZ.nameOn = nil end
  if not EZ.touch or not (f and not EZ.padOff or more) then return end
  local k = f and f.focus or "name"; local mark = f and f.fresh == k and f[k] ~= ""
  fill(t, 27, 3, 51, 15, colors.black); EZ.hits[#EZ.hits + 1] = { 26, 3, 51, 15, function() end }      -- (between two keys: nothing)
  local nm = f and f.find and "SEARCH" or f and f.zone and k == "y" and "UP TO Y" or ({ name = "NAME", y = "GROUND Y", x1 = "START X", z1 = "START Z", x2 = "END X", z2 = "END Z", v = "NUMBER", len = "LENGTH", r = "RADIUS" })[k] or k:upper()
  tx(t, 27, 3, nm, colors.cyan, colors.black); tx(t, 36, 3, ((f and f[k] or not f and EZ.name or "") .. "_"):sub(1, 9), mark and colors.black or colors.white, mark and colors.cyan or colors.black)
  local function key(x1, y, x2, l, c, bg) btn(t, x1, y, x2, y + 1, l, bg or colors.gray, colors.white, function() if #c > 1 then MC.key(c) else MC.char(c) end end) end
  if k == "name" then
    local s = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    for i = 1, #s do local x, y = 27 + (i - 1) % 8 * 3, 4 + floor((i - 1) / 8) * 2; local on = ((i - 1) % 8 + floor((i - 1) / 8)) % 2 == 0
      key(x, y, x + 2, s:sub(i, i), s:sub(i, i), on and colors.gray or colors.blue) end
    key(39, 12, 50, "DELETE", "CLR", colors.brown)
  else
    for i, c in ipairs({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "-", "0", "CLR" }) do
      local x = 27 + (i - 1) % 3 * 9; key(x, 5 + floor((i - 1) / 3) * 2, x + 6, c == "CLR" and "DELETE" or c, c, c == "CLR" and colors.brown or (i + floor((i - 1) / 3)) % 2 == 0 and colors.blue or colors.gray)
    end
  end
  if f and f.find then btn(t, 27, 14, 38, 15, "DELETE ALL", colors.brown, colors.white, function() MC.key("DEL") end)
  elseif f then btn(t, 27, 14, 38, 15, "NEXT FIELD", colors.green, colors.white, function() MC.key("ENTER"); f.fresh = f.focus end) end
  btn(t, 40, 14, 51, 15, "CLOSE KEYS", colors.lightGray, colors.black, function() EZ.padOff = true; EZ.nameOn = nil; if f and f.find then f.on = nil end end)
end
-- A normal (grey) computer sends no clicks. There the arrows left and right go from button to button and Enter taps the marked one.
function EZ.grey() if EZ.isGrey == nil then EZ.isGrey = win ~= nil and term.isColour ~= nil and not term.isColour() end; return EZ.isGrey end
function EZ.selNow()      -- the marked button, as long as the page is the same
  local q = EZ.sel; if not q or q.pg ~= tostring(EZ.scr) .. tostring(EZ.tab) then return nil end
  for i, h in ipairs(EZ.hits) do if h[1] == q[1] and h[2] == q[2] and h[3] == q[3] and h[4] == q[4] then return i, h end end
end
function EZ.selKey(k)
  local i0, h = EZ.selNow()
  if k == "ENTER" then if h then EZ.touch = nil; MC.click(h[1], h[2]) end; return end
  local L = {}; for i, q in ipairs(EZ.hits) do L[#L + 1] = { q[2] * 100 + q[1], i } end
  table.sort(L, function(a, b) return a[1] < b[1] or a[1] == b[1] and a[2] < b[2] end)
  local n = k == "NEXT" and 0 or #L + 1; for j, q in ipairs(L) do if q[2] == i0 or not i0 and k == "NEXT" and q[1] < 400 then n = j end end
  n = (n + (k == "NEXT" and 1 or -1) - 1) % #L + 1; local q = L[n] and EZ.hits[L[n][2]]
  if q then EZ.sel = { q[1], q[2], q[3], q[4], pg = tostring(EZ.scr) .. tostring(EZ.tab) } end
end
-- a place given by its numbers (F3, or from a friend): saved, and added to the trip
function EZ.scrSpot(t)
  local f = EZ.spot
  tx(t, 2, 3, "WAYPOINT BY NUMBERS", colors.cyan, colors.black)
  tx(t, 2, 4, "Tap a field and type.", colors.lightGray)
  tx(t, 2, 6, "Name", colors.lightGray, colors.black); EZ.fld(t, f, "name", 8, 6, 8)
  tx(t, 2, 8, "X", colors.lightGray, colors.black); EZ.fld(t, f, "x", 8, 8, 8)
  tx(t, 2, 10, "Z", colors.lightGray, colors.black); EZ.fld(t, f, "z", 8, 10, 8)
  tx(t, 2, 12, "The game shows them: F3", colors.lightGray, colors.black)
  local x, z = tonumber(f.x), tonumber(f.z)
  if x and z then tx(t, 2, 14, kmTxt(dist(x, z)) .. " from here, " .. EZDIR[floor((deg(atan2(x - S.x, -(z - S.z))) % 360 + 22.5) / 45) % 8 + 1], colors.lime) end
  local function save()
    if not f.name:match("^%w+$") then return "GIVE IT A NAME" end
    if not x or not z then f.focus = x and "z" or "x"; return "TYPE X AND Z OF THE WAYPOINT" end
    if dist(x, z) > 500000 then return "THAT IS " .. kmTxt(dist(x, z)) .. " AWAY: CHECK THE NUMBERS" end
    if WPDB[f.name] and not ezArm("sp" .. f.name) then return f.name .. " IS SAVED ALREADY - TAP AGAIN REPLACES IT" end
    WPDB[f.name] = { x = x, z = z }; A.saveWpdb(); EZ.spot = nil
  end
  local bk = f.from or "stops"
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.spot = nil; EZ.scr = bk end },
    { "ONLY SAVE IT", colors.blue, nil, function() local e = save(); if e then return e end; EZ.scr = bk; return "SAVED WAYPOINT " .. f.name end },
    not f.from and { "ADD AS WPT", colors.green, nil, function() local e = save(); if e then return e end
        return EZ.addWp({ name = f.name, x = x, z = z }) end } or nil })
  if EZ.anyP and not f.from then EZ.hits[#EZ.hits][6] = "GO THERE"; local h = EZ.hits[#EZ.hits]; fill(t, h[1], h[2], h[3], h[4], colors.green); tx(t, h[1] + floor((h[3] - h[1] - 7) / 2), 18, "GO THERE", colors.white, colors.green) end
end
-- what stands before this runway? The computer cannot see the ground: asked once per runway and direction, in worlds with hills
-- the way in: straight, or round a bend from the left or the right
function EZ.cvTap(id)
  local r = APTS[id]; local c = r.app and r.app.cv; local nx = (not c) and "L" or (c == "L") and "R" or nil
  local s, ok = A.FR.appSet(id, "cv", nx); if not ok then return s end
  local v = A.APP(r).vr; if nx and not v then return "TAKE OFF ONCE FIRST: THE PLANE IS NOT KNOWN YET" end
  return nx and ("CURVED FINAL FROM THE " .. EZDIR[floor((v.crs + 180) % 360 / 45 + 0.5) % 8 + 1]) or "STRAIGHT FINAL"
end
function EZ.scrHill(t)
  local h = EZ.hq; local id = h and h.id; local r = id and APTS[id]; if not r then EZ.scr = nil; return end
  local function back(s) EZ.scr = h.back; EZ.hq = nil; return s end
  tx(t, 2, 3, "HILLS BEFORE IT?", colors.cyan, colors.black)
  tx(t, 2, 4, (aptOf(id) .. " runway " .. rwyNm(id)):sub(1, 24), colors.white, colors.black)
  local a = r.app or {}; local Ap = A.APP(r)
  local function dir(c) return EZDIR[floor((c + 180) % 360 / 45 + 0.5) % 8 + 1] end
  tx(t, 2, 5, "It comes in from the " .. dir((Ap.vr or r).crs or 0), colors.lightGray, colors.black)
  btn(t, 2, 6, 25, 6, Ap.cv and fmt("CURVED, LAST %.1f km", Ap.cvD / 1000) or "STRAIGHT IN", colors.blue, colors.white, function() return EZ.cvTap(id) end); EZ.hits[#EZ.hits][6] = "WAY IN"
  tx(t, 2, 7, fmt(Ap.cv and "Hills: last %d km of it" or "Look at the last %d km.", max(3, math.ceil((Ap.fafDist + 300) / 1000))), colors.lightGray, colors.black)
  btn(t, 2, 8, 25, 8, Ap.cv and r.tops and #r.tops > 0 and "NO MORE HILLS" or "NO, ALL LOW THERE", colors.green, colors.white, function()
    return back(A.FR.hillNone(id)) end)
  tx(t, 2, 10, "YES: tops, nearest first", (a.obsH or 0) > 0 and colors.yellow or colors.lightGray, colors.black)
  tx(t, 2, 11, "X", colors.lightGray, colors.black); EZ.fld(t, h, "x", 4, 11, 7); tx(t, 13, 11, "Y", colors.lightGray, colors.black); EZ.fld(t, h, "y", 15, 11, 5)
  tx(t, 2, 12, "Z", colors.lightGray, colors.black); EZ.fld(t, h, "z", 4, 12, 7)
  btn(t, 13, 12, 25, 12, "SAVE THE TOP", colors.blue, colors.white, function()
    local x, y, z = tonumber(h.x), tonumber(h.y), tonumber(h.z)
    if not (x and y and z) then h.focus = (not x and "x") or (not y and "y") or "z"; EZ.padOff = nil; return "STAND ON THE TOP, F3 SHOWS X Y Z: TYPE THEM" end
    local s, ok = A.FR.hillTop(id, x, y, z); if ok then h.x, h.y, h.z, h.focus = "", "", "", "x"; h.n = (h.n or 0) + 1 end; return s end)
  if (a.obsH or 0) > 0 or r.tops and #r.tops > 0 then
    if Ap.obsBad or Ap.tooShort then btn(t, 2, 14, 25, 14, "TOO HIGH: BEST WAY IN?", colors.red, colors.white, function()
      local b = A.FR.cvBest(id); if not b then return "NO WAY OVER OR AROUND: TRY THE OTHER SIDE" end
      A.FR.appSet(id, "cvA", b[2]); local s, ok = A.FR.appSet(id, "cv", b[1]); if not ok then return s end
      return b[1] and "CURVED: NOW THE HILLS ALONG THE BEND, IF ANY" or "STRAIGHT IN WORKS" end); EZ.hits[#EZ.hits][6] = "BEST WAY"
    else tx(t, 2, 14, fmt("ok: comes in at %.1f\176", Ap.gs), colors.lime, colors.black) end
    tx(t, 2, 15, "Low ones near it, too!", colors.lightGray, colors.black)
  else btn(t, 2, 14, 25, 14, "I DON'T KNOW", colors.gray, colors.white, function() A.FR.unkOk = id; return back("COMES IN STEEP. WATCH IT, GO AROUND IF NEEDED") end) end
  local other = A.FR.oppRwy(id)
  bottom(t, { { ((a.obsH or 0) > 0 or r.tops and #r.tops > 0) and "DONE" or "BACK", colors.gray, nil, function() return back() end },
    other and { "OTHER SIDE", Ap.obsBad and colors.green or colors.blue, nil, function()
      if PLAN.dest == id and h.trip then local e = easyEdit(function(P2) P2.dest = other end); if type(e) == "string" then return e end end
      h.id = other; h.x, h.y, h.z = "", "", ""
      if h.trip and not A.FR.unk(other) then return back("LANDS ON RUNWAY " .. rwyNm(other)) end; return "RUNWAY " .. rwyNm(other) .. " INSTEAD" end } or nil })
end
local function scrRwy(t)
  local f = EZ.form
  tx(t, 2, 3, f.apt and ("RUNWAY " .. f.apt .. " " .. rwyNm(f.id)) or "NEW RUNWAY" .. (f.into and " AT " .. f.into or ""), colors.cyan, colors.black)
  local function fld(k, x, y, w) EZ.fld(t, f, k, x, y, w) end
  tx(t, 2, 4, "Name", colors.lightGray, colors.black); fld("name", 8, 4, 8)
  tx(t, 2, 6, "START", colors.lightGray, colors.black)
  tx(t, 2, 7, "X", colors.lightGray, colors.black); fld("x1", 4, 7, 8); tx(t, 14, 7, "Z", colors.lightGray, colors.black); fld("z1", 16, 7, 8)
  tx(t, 2, 9, "END", colors.lightGray, colors.black)
  tx(t, 2, 10, "X", colors.lightGray, colors.black); fld("x2", 4, 10, 8); tx(t, 14, 10, "Z", colors.lightGray, colors.black); fld("z2", 16, 10, 8)
  -- the ground height was filled in for the place where the plane stands: typed over with another place, it no longer counts
  if f.at and f.at ~= f.x1 .. "," .. f.z1 and f.at ~= f.x2 .. "," .. f.z2 then f.at = nil; f.y = "" end
  tx(t, 2, 11, "Ground Y (F3)", colors.lightGray, colors.black); fld("y", 16, 11, 8)
  if S.onGround then
    local function here(a, b) f[a], f[b] = tostring(round(S.x)), tostring(round(S.z)); f.y = tostring(round(S.y - CFG.gearOffset)); f.at = f[a] .. "," .. f[b] end
    btn(t, 19, 6, 24, 6, "HERE", colors.gray, colors.white, function() here("x1", "z1") end)
    btn(t, 19, 9, 24, 9, "HERE ", colors.gray, colors.white, function() here("x2", "z2") end)
  end
  local x1, z1, x2, z2 = tonumber(f.x1), tonumber(f.z1), tonumber(f.x2), tonumber(f.z2)
  local len = x1 and z1 and x2 and z2 and sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2)
  if len then
    local gy = tonumber(f.y)      -- high up every landing and takeoff is longer
    local needS, need, toN = A.ldgNeed(0, true, nil, gy), A.ldgNeed(A.APPDEF.aim, false, nil, gy), A.toNeed(nil, gy)
    local toMin = A.toNeedMin and A.toNeedMin(gy) or toN
    tx(t, 2, 12, fmt("Length %d m", round(len)), colors.white, colors.black)
    if len >= need then tx(t, 2, 13, "Landing: OK", colors.lime)
    elseif len >= needS then tx(t, 2, 13, "Landing: short, firm", colors.yellow)
    else tx(t, 2, 13, fmt("Landing: NO, needs %d", needS), colors.red) end
    if len >= toMin then tx(t, 2, 14, "Takeoff: OK", colors.lime)
    else tx(t, 2, 14, fmt("Takeoff: NO, needs %d", toMin), colors.red) end
  elseif S.onGround then tx(t, 2, 12, "At its start? Just set", colors.lightGray, colors.black); tx(t, 2, 13, "the length. Or tap HERE", colors.lightGray); local gy = tonumber(f.y); tx(t, 2, 14, fmt("at both ends. Min %d m", max(A.ldgNeed(0, true, nil, gy), A.toNeedMin(gy))), colors.lightGray)
  else tx(t, 2, 12, "Type both ends", colors.lightGray, colors.black) end
  -- standing at the start and looking along the runway: its length is enough. Runways of blocks lie along the axes or diagonals: a plane
  -- parked a little askew would put the far end metres beside the runway
  if S.onGround and x1 and z1 and (S.x - x1) ^ 2 + (S.z - z1) ^ 2 < 900 then
    local function long(d, own) return function()
      local h = S.hdg % 360; local q = floor(h / 45 + 0.5) * 45; if abs(h - q) < 5 then h = q end
      local v = (f.long and f.long.x == f.x2 and f.long.z == f.z2) and f.long.m or len and round(len / 50) * 50
      v = own or v and clamp(v + d, 100, 9900) or max(600, d)
      f.x2, f.z2 = tostring(round(x1 + v * sin(rad(h)))), tostring(round(z1 - v * cos(rad(h)))); f.long = { x = f.x2, z = f.z2, m = v }; if own then return end; f.focus = "name"; EZ.padOff = true
      return fmt("%d m STRAIGHT AHEAD (%03d). TAP IT TO TYPE IT", v, h % 360) end end
    if f.focus == "len" then local v = tonumber(f.len); if v and v ~= f.lenT and v >= 100 and v <= 10000 then f.lenT = v; long(0, round(v))() end
    else f.len = len and tostring(round(len)) or ""; f.lenT = tonumber(f.len) end
    stepRow(t, 15, "Length", "", long(-50), long(50), colors.white); btn(t, 9, 15, 12, 15, "+500", colors.gray, colors.white, long(500))
    if f.focus == "len" then fld("len", 17, 15, 6) else tx(t, 18, 15, f.len == "" and " ?" or f.len, colors.cyan, colors.black)
      EZ.hits[#EZ.hits + 1] = { 17, 15, 22, 15, function() f.focus = "len"; f.fresh = "len"; EZ.padOff = nil end } end
  end
  local del = f.apt and { ezArmed("del") and "TAP AGAIN" or "DELETE", ezArmed("del") and colors.orange or colors.red, nil, function()
    if M.phase == "TAKEOFF" or M.phase == "ROLLOUT" or M.phase == "FLARE" or M.phase == "APPROACH" then return "NOT NOW - WAIT UNTIL PARKED" end
    local o = A.FR.oppRwy(f.id)
    if PLAN.dest and (PLAN.dest == f.id or PLAN.dest == o) and M.phase ~= "PARKED" then return "YOU ARE FLYING THERE - PICK ANOTHER RUNWAY FIRST" end
    if not ezArm("del") then return end
    local n = rwyNm(f.id) .. (o and "/" .. rwyNm(o) or ""); A.FR.rwyDel(f.id); EZ.scr = f.back
    if not bestRwy(f.apt) then EZ.scr = nil; A.FR.legRename(f.apt); return "AIRPORT " .. f.apt .. " DELETED" end
    return "RUNWAY " .. n .. " DELETED"
  end } or nil
  local bl = { { "BACK", colors.gray, nil, function() EZ.scr = f.back; if not f.apt then EZ.draft = nil end end } }
  if del then bl[#bl + 1] = del end
  if f.apt then bl[#bl + 1] = { "RULES", colors.blue, nil, function() EZ.rid = f.id; EZ.scr = "rules" end } end
  bl[#bl + 1] = { "SAVE", colors.green, nil, function()
      if not f.name:match("^%w+$") or #f.name > 6 then return "GIVE IT A NAME (UP TO 6 LETTERS)" end
      if not len then return S.onGround and "SET THE LENGTH, OR BOTH ENDS OF THE RUNWAY" or "TYPE BOTH ENDS OF THE RUNWAY" end
      if len > 10000 then return "RUNWAY " .. kmTxt(len) .. " LONG? CHECK THE NUMBERS" end
      local gy = (f.y == f.y0 and f.elev0) or tonumber(f.y)
      if not gy then f.focus = "y"; return "TYPE THE GROUND Y THERE (F3)" end
      if len < 100 then return "ENDS ARE TOO CLOSE TOGETHER" end
      local new = f.name ~= f.apt
      local same, gap, far = A.FR.rwyAt(f.name, x1, z1, x2, z2); local q
      if new and f.apt and far then q = f.name .. " EXISTS: SAVE AGAIN MOVES THIS RUNWAY THERE"
      elseif new and same then q = "RUNWAY " .. rwyNm(same) .. " IS THERE ALREADY - SAVE AGAIN REPLACES IT"
      elseif new and far and far > 6000 then q = f.name .. " IS " .. kmTxt(far) .. " AWAY - SAVE AGAIN ADDS IT THERE"
      elseif new and gap and gap < 40 then q = fmt("ONLY %d m BESIDE ANOTHER - SAVE AGAIN ADDS IT", round(gap))
      elseif new and far and f.into ~= f.name then q = f.name .. " EXISTS: SAVE AGAIN ADDS A RUNWAY TO IT" end
      if q and not ezArm("ow" .. q) then return q end
      local going = PLAN.dest and f.apt and aptOf(PLAN.dest) == f.apt
      if new and going and M.phase ~= "PARKED" then return "YOU ARE FLYING THERE - PICK ANOTHER AIRPORT FIRST" end
      local o = f.apt
      if new and o and not far then local map = A.FR.aptName(o, f.name); f.id = map[f.id] or f.id; f.apt = f.name; A.FR.legRename(o, f.name) end      -- the whole airport gets the new name
      local ok, id, id2, oth = A.saveRwyEnds(f.name, x1, z1, x2, z2, gy, nil, (f.y == f.y0) and f.elev2 or nil, f.id)
      if not ok then return (id == "ENDS TOO CLOSE") and "ENDS ARE TOO CLOSE TOGETHER" or tostring(id) end
      if new and o and far and not bestRwy(o) then A.FR.legRename(o, f.name) end
      EZ.scr = f.back; EZ.aptN = f.name; if not f.id then EZ.draft = nil end
      if oth then ok = ok:gsub(" %d+M$", "") .. ". " .. oth end
      return "SAVED " .. ok .. (A.APP(APTS[id]).tooShort and " - TOO SHORT TO LAND" or "")
    end }
  bottom(t, bl)
end
-- one airport: all its runways. A tap flies to this one, EDIT changes it
function EZ.scrApt(t)
  local apt = EZ.aptN; local l = apt and A.FR.strips(apt) or {}; if #l == 0 then EZ.scr = nil; return end
  local per = 4; tx(t, 2, 3, apt, colors.cyan, colors.black); pager(t, #l, per); local here = hereApt()
  local on = here == apt and A.rwyUnder(40, 400)
  tx(t, 2, 4, #l == 1 and "1 runway" or #l .. " runways", colors.lightGray, colors.black)
  for i = 1, per do local q = l[EZ.pg * per + i]; local y = 2 + i * 3
    if q then
      local r = APTS[q[1]]; local b1, b2 = A.FR.noUse(q[1]), not q[2] or A.FR.noUse(q[2]); local at = on and (on == q[1] or on == q[2])
      local arm = ezArmed("rw" .. q[1]); local dst = PLAN.dest and (PLAN.dest == q[1] or PLAN.dest == q[2])
      local bg, fg = arm and colors.orange or dst and colors.green or colors.gray, arm and colors.black or colors.white
      btn(t, 2, y, 19, y + 1, "", bg, fg, function()
        if b1 and b2 then return b1 end
        if not S.onGround and not ezArm("rw" .. q[1]) then return ((M.phase == "APPROACH" or M.phase == "FLARE") and "GO AROUND, LAND ON " or "FLY TO RUNWAY ") .. rwyNm(q[1]) .. " NOW? TAP AGAIN" end
        local id = at and on or A.FR.bestRwy(apt, q); ezGo(apt, nil, id); if PLAN.dest == id then EZ.tab = "fly" end end)
      EZ.hits[#EZ.hits][6] = "RUNWAY " .. rwyNm(q[1])
      tx(t, 3, y, rwyNm(q[1]) .. (q[2] and "/" .. rwyNm(q[2]) or ""), fg, bg)
      local info = r.len and r.len .. "m" or r.pad and "PAD" or "?m"; tx(t, 19 - #info, y, info, fg, bg)
      local d1, d2 = EZDIR[floor(((r.crs or 0) % 360 + 22.5) / 45) % 8 + 1], EZDIR[floor(((r.crs or 0) % 360 + 202.5) / 45) % 8 + 1]
      local bad = b1 and b2; local s = arm and "TAP AGAIN" or at and "you are here" or bad and "cannot land" or b1 and "only " .. rwyNm(q[2]) or q[2] and b2 and "only " .. rwyNm(q[1]) or q[2] and "flying " .. d1 .. " or " .. d2 or r.pad and "straight down" or "flying " .. d1
      tx(t, 3, y + 1, s:sub(1, 16), arm and colors.black or bad and colors.red or dst and colors.white or colors.lightGray, bg)
      btn(t, 21, y, 25, y + 1, "EDIT", colors.blue, colors.white, function() if r.pad and A.FR.vt then EZ.vp = { apt = apt, id = q[1], back = "apt" }; EZ.scr = "vpad"; return end; openRwyForm(apt, A.FR.bestRwy(apt, q)) end)
    end
  end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil; EZ.pg = 0 end },
    { ezArmed("dela") and "TAP AGAIN" or "DELETE ALL", ezArmed("dela") and colors.orange or colors.red, nil, function()
      if M.phase == "TAKEOFF" or M.phase == "ROLLOUT" or M.phase == "FLARE" or M.phase == "APPROACH" then return "NOT NOW - WAIT UNTIL PARKED" end
      local d = PLAN.dest and aptOf(PLAN.dest) == apt; if d and M.phase ~= "PARKED" then return "YOU ARE FLYING THERE - PICK ANOTHER AIRPORT FIRST" end
      if not ezArm("dela") then return "THE AIRPORT AND ALL ITS RUNWAYS? TAP AGAIN" end
      if d then PLAN.dest = nil; A.savePlan() end
      for k, r in pairs(APTS) do if (r.apt or k:match("^[^/]+")) == apt then APTS[k] = nil end end
      A.saveApts(); EZ.scr = nil; EZ.pg = 0; A.FR.legRename(apt); return "AIRPORT " .. apt .. " DELETED" end },
    { "+ RUNWAY", colors.green, nil, function() openRwyForm(apt) end },
    A.FR.vt and { "+ PAD", colors.green, nil, function() EZ.vp = { apt = apt, back = "apt" }; EZ.scr = "vpad" end } or nil })
end
local function scrPlaces(t)
  tx(t, 2, 3, "AIRPORTS", colors.cyan, colors.black)
  local l = aptList(); local all = #l; l = EZ.find(t, "places", l, function(a) return a.apt end)
  local per = 4
  pager(t, #l, per)
  local here = hereApt()
  for i = 1, per do
    local a = l[EZ.pg * per + i]; local y = 2 + i * 3
    if a then
      local r = APTS[bestRwy(a.apt)]; local Ap = A.APP(r)
      local arm = ezArmed("go" .. a.apt); local bg, fg = arm and colors.orange or colors.gray, arm and colors.black
      btn(t, 2, y, 19, y + 1, "", bg, colors.white, function()
        if not S.onGround and not aptBad(a.apt) and not ezArm("go" .. a.apt) then
          return ((M.phase == "APPROACH" or M.phase == "FLARE") and "GO AROUND, FLY TO " or "FLY TO ") .. a.apt .. " NOW? TAP AGAIN" end
        ezGo(a.apt); if PLAN.dest and aptOf(PLAN.dest) == a.apt then EZ.tab = "fly" end end)
      tx(t, 3, y, a.apt, fg or colors.white, bg)
      local bad = aptBad(a.apt)
      tx(t, 3, y + 1, arm and "TAP AGAIN" or (a.apt == here) and "here: round trip" or kmTxt(a.d) .. (bad and "" or "  " .. EZ.way(a.apt, a.d)), fg or colors.lightGray)
      if bad and a.apt ~= here then tx(t, 19 - #bad, y + 1, bad, colors.red) end
      local info = r.len and (r.len .. "m") or r.pad and "PAD" or "?m"
      tx(t, 19 - #info, y, info, fg or bad and colors.red or (Ap.short and colors.yellow or colors.lime))
      btn(t, 21, y, 25, y + 1, "OPEN", colors.blue, colors.white, function() EZ.scr = "apt"; EZ.aptN = a.apt; EZ.pg = 0 end)
    end
  end
  if all == 1 then tx(t, 2, 4, "Tap it to fly there", colors.lightGray, colors.black) end
  if all == 0 then tx(t, 2, 6, "No airports yet.", colors.lightGray, colors.black); tx(t, 2, 8, "Drive onto a runway, then", colors.lightGray); tx(t, 2, 9, "tap + NEW RUNWAY.", colors.lightGray) end
  bottom(t, {
    { "+ NEW RUNWAY", colors.blue, nil, function() openRwyForm(nil) end },
    { "SAVE WPT HERE", colors.gray, nil, function()
      local n = genName("PT"); WPDB[n] = { x = round(S.x), z = round(S.z) }; A.saveWpdb(); return "SAVED WAYPOINT " .. n end },
  })
end

-- how the autopilot flies: the few numbers worth changing
-- ===== PERF: speeds, vertical profile, approach =====
-- one setting:  label  [-] value [+] ; light blue = the computer decides, yellow = set by the pilot. A tap on the value: automatic again
function EZ.setRow(t, y, label, val, own, dn, up, auto, bad, name)      -- cyan: automatic, yellow: set by hand, red (bad): beyond the normal limits
  local c = own and (bad and colors.red or colors.yellow) or colors.cyan
  stepRow(t, y, label, val, dn, up, c); if own and #label < 12 then tx(t, 13, y, "\7", c, colors.black) end
  if auto then EZ.hits[#EZ.hits + 1] = { 17, y, 22, y, function() if not own then return "AUTOMATIC ALREADY" end; return auto() end, (name or label) .. " AUTO" } end
end
function EZ.crzRow(t, y, show)      -- the cruise altitude of this trip; a tap on the value: worked out again. show = what it will really fly
  local cz = round(PLAN.crz or CFG.crzAlt)
  local function crz(d) return function()
    local v = clamp((floor(cz / 10) + d) * 10, min(CLO(), CHI(), cz), CHI())
    F.cmd("crz " .. v); return A.FR.lowSay(v) and tostring(M.msg) or "CRUISE ALTITUDE " .. hgt(v) end end
  stepRow(t, y, "Cruise alt", hgt(show or cz), crz(-1), crz(1))
  local rw = PLAN.dest and APTS[PLAN.dest]
  if rw then EZ.hits[#EZ.hits + 1] = { 17, y, 22, y, function() local v = A.FR.autoCrz(dist(rw.x, rw.z), rw, true); F.cmd("crz " .. v); return "CRUISE ALTITUDE AUTO: " .. hgt(v) end, "Cruise alt AUTO" } end
  return cz
end
function EZ.perfTabs(t, on)
  local b = {}
  for i, q in ipairs({ { "to", "TAKEOFF" }, { "spd", "SPEEDS" }, { "vert", "VERTICAL" }, { "app", "APPROACH" } }) do
    b[i] = { q[2], on == q[1] and colors.green or colors.blue, nil, function() EZ.tab = "perf"; EZ.scr = nil; EZ.pf = q[1]; EZ.apB = nil end, on == q[1] } end
  b[5] = { "SYSTEMS", colors.blue, nil, function() EZ.go("auto") end }
  bottom(t, b)
end
function EZ.nrmBtn(t)
  if not A.FR.isNormal() then btn(t, 16, 3, 25, 3, ezArmed("nrm") and "TAP AGAIN" or "ALL AUTO", ezArmed("nrm") and colors.orange or colors.blue, colors.white,
    function() if ezArm("nrm") then return A.FR.normal() end; return "ALL SPEEDS, ANGLES AND BANK: AUTOMATIC AGAIN?" end) end
end
function EZ.scrSpeeds(t)
  local FR = A.FR; local set = FR.set; local lo, hi = FR.spdLo(), CFG.Vmo or 130; local st = (CFG.Vcrz or 80) < 50 and 2 or 5
  tx(t, 2, 3, "SPEEDS m/s", colors.cyan, colors.black); EZ.nrmBtn(t)
  local function spd(y, k, lbl)
    local own = set[k] ~= nil; local v = round(own and FR.spdOf(k) or FR.spdAuto(k))
    local function go(d) return function()
      local n = clamp((d > 0 and floor(v / st + 0.01) or math.ceil(v / st - 0.01)) * st + d * st, lo, hi)
      if A.FR.ov(k) and n == v then n = v + d * st end
      if n == v then return d > 0 and hi .. " IS VMO: THE LIMIT IS TWO LINES DOWN" or lo .. " IS THE SLOWEST SAFE SPEED HERE" end
      return FR.setFly(k, n) end end
    EZ.setRow(t, y, lbl, v, own, go(-1), go(1), function() return FR.setFly(k, nil) end, EZ.bad(k, v))
  end
  spd(4, "vClb", "Climb"); spd(6, "vCrz", "Cruise"); spd(8, "vDes", "Descent")
  EZ.safeAt(t, 5, "vClb"); EZ.safeAt(t, 7, "vCrz"); EZ.safeAt(t, 9, "vDes"); EZ.safeAt(t, 11, "dVapp"); EZ.safeAt(t, 13, "vmo")
  local dv = set.dVapp or 0
  EZ.setRow(t, 10, "Vapp", round(FR.nrm.Vapp + dv), dv ~= 0, function() return FR.setFly("dVapp", dv - 1) end, function() return FR.setFly("dVapp", dv + 1) end, function() return FR.setFly("dVapp", nil) end, EZ.bad("dVapp", dv))
  local function cmd(s) return function() F.cmd(s); return tostring(M.msg) end end
  EZ.setRow(t, 12, "VMO (max)", hi, hi ~= FR.nrm.Vmo, cmd("vmo " .. hi - 5), cmd("vmo " .. hi + 5), cmd("vmo auto"), EZ.bad("vmo", hi))
  EZ.setRow(t, 14, EZ.safeLb("Bank limit", "Bank", "maxBank"), CFG.maxBank .. "\176", (set.maxBank or FR.nrm.bank) ~= FR.nrm.bank, cmd("bank " .. CFG.maxBank - 1), cmd("bank " .. CFG.maxBank + 1), cmd("bank auto"), EZ.bad("maxBank", CFG.maxBank), "Bank limit")
  local vt = FR.vCrzTop()
  if max(set.vCrz or 0, set.vDes or 0) > vt + 1 then tx(t, 2, 15, fmt("top speed at Y %d: %d", round(PLAN.crz or CFG.crzAlt or 140), floor(vt)), colors.orange, colors.black)
  elseif set.vCrz then tx(t, 2, 15, "tap a yellow one: auto", colors.lightGray, colors.black)
  else tx(t, 2, 15, "Auto cruise", colors.lightGray, colors.black)
    btn(t, 14, 15, 25, 15, set.fast and "MAX CRUISE" or "ECON", set.fast and colors.green or colors.gray, colors.white, cmd("fastcrz " .. (set.fast and "off" or "on"))) end
  EZ.perfTabs(t, "spd")
end
function EZ.scrTo(t)
  local FR = A.FR; local set = FR.set; local st = (CFG.Vcrz or 80) < 50 and 1 or 2
  tx(t, 2, 3, "TAKEOFF m/s", colors.cyan, colors.black); EZ.nrmBtn(t)
  local function row(y, k, lbl)
    local v = round(CFG[k]); local n, q = FR.nrm[k], FR.TOS[k]
    local function go(d) return function()
      if not FR.ov(k) and (v + d < floor(n * q[2] + 0.5) or v + d > floor(n * q[3] + 0.5)) then return "THAT IS THE LIMIT FOR THIS PLANE" end
      return FR.setFly(k, v + d) end end
    EZ.setRow(t, y, lbl, v, set[k] ~= nil, go(-st), go(st), function() return FR.setFly(k, nil) end, EZ.bad(k, v))
  end
  row(4, "Vr", "VR"); if not EZ.safeAt(t, 5, "Vr") then tx(t, 2, 5, "here the nose comes up", colors.lightGray, colors.black) end
  row(6, "V2", "V2"); if not EZ.safeAt(t, 7, "V2") then tx(t, 2, 7, "lowest climb speed", colors.lightGray, colors.black) end
  -- the thrust: all there is, or only as much as this runway asks for
  local fx = set.toThr == "flex"
  local function pick(on) return function() if (set.toThr == "flex") == on then return on and "FLEX ALREADY" or "FULL THRUST ALREADY" end; return FR.setFly("toThr", on or nil) end end
  tx(t, 2, 9, "Thrust", colors.white, colors.black)
  EZ.sw(t, 10, 9, 16, "FULL", not fx, pick(false)); EZ.sw(t, 18, 9, 25, "FLEX", fx, pick(true))
  if FR.first then tx(t, 2, 10, "First flight: full, and", colors.lightGray, colors.black); tx(t, 2, 11, "it finds both speeds.", colors.lightGray)
  else
    local need = A.toNeedMin(); local id, _, room = A.rwyUnder(15, 30); t.setBackgroundColor(colors.black)
    if fx then
      local x, w = FR.toFlex(id, room)
      if x then need = w; tx(t, 2, 10, "FLEX " .. FR.toPct(x) .. " % is enough here", colors.lime)
      elseif S.onGround then tx(t, 2, 10, w == "FULL ONCE FIRST" and "One full takeoff first" or ("Full: " .. tostring(w):lower()):sub(1, 25), colors.yellow)
      else tx(t, 2, 10, "as little as is enough", colors.lightGray) end
    else tx(t, 2, 10, "always all there is", colors.lightGray) end
    tx(t, 2, 11, fmt("Runway needed: %d m", need), colors.lightGray)
    if S.onGround and id and room then tx(t, 2, 12, fmt("ahead of you:  %d m", round(room)), room >= need and colors.lime or colors.red) end
  end
  if S.onGround then
    btn(t, 2, 13, 25, 14, ezArmed("free") and "TAP AGAIN" or "JUST TAKE OFF", ezArmed("free") and colors.orange or colors.blue, colors.white, EZ.free)
    tx(t, 2, 15, "no destination needed", colors.lightGray, colors.black)
  end
  EZ.perfTabs(t, "to")
end
-- a takeoff without a trip: straight ahead up to the cruise altitude, there it waits for orders
function EZ.free()
  if not S.onGround or M.phase ~= "PARKED" then return "ONLY WHEN PARKED" end
  if not F.FUEL.hydOk and not A.FR.ov("hyd") then return CFG.steam and "NO STEAM POWER" or "NO CONTROL POWER" end
  if A.FR.terr and not A.FR.terr.kind then return "FIRST SET TERRAIN: PERF > VERTICAL" end
  if not ezArm("free") then return (A.rwyUnder(15, 30) and "" or "NOT ON A RUNWAY! ") .. "CLIMBS STRAIGHT AHEAD, F-PLAN REMOVED. TAP AGAIN" end
  local d0, w0, l0 = PLAN.dest, PLAN.wps, PLAN.legs
  easyEdit(function(P2) P2.dest = nil; P2.wps = {}; P2.legs = nil end); A.FR.lg = nil; EZ.round = nil
  F.cmd("to free"); if M.phase == "TAKEOFF" then EZ.scr = nil; EZ.tab = "fly"; return end
  local m = tostring(M.msg)      -- refused: the flight plan comes back
  easyEdit(function(P2) P2.dest = d0; P2.wps = w0; P2.legs = l0 end)
  return m:find("RWY SHORT") and "RUNWAY TOO SHORT: TAP TWICE MORE TO GO ANYWAY" or m
end
-- the next glideslope up or down: half degrees to the usual limit, then (extended limits) the very steep ones
function EZ.gsNext(Ap, d)
  local FR = A.FR; local hi = A.APPLIM.gs[2]; local g = Ap.stp and Ap.stp.g or Ap.stNo == "WAIT" and Ap.sd or Ap.gs
  if Ap.stp and Ap.sd and abs(Ap.sd - g) <= 2 then g = Ap.sd end      -- (it comes out a degree beside: the steps go by what was asked for)
  local L = { hi, 12, 15, 20, 25, 30, 35, 40, 45 }
  if FR.set.ext and not Ap.cv and (g > hi + 0.01 or d > 0 and g >= hi - 0.01) then
    if d > 0 then for _, v in ipairs(L) do if v > g + 0.5 then return v end end; return 45 end
    for i = #L, 1, -1 do if L[i] < g - 0.5 then return L[i] end end; return hi
  end
  return floor(g * 2 + 0.5) / 2 + d
end
function EZ.gsTxt(Ap) return Ap.stNo == "WAIT" and Ap.sd and fmt("%d\176..", Ap.sd) or Ap.stp and fmt("%d\176", Ap.stp.g) or fmt("%.1f\176", Ap.gs) end
function EZ.extBtn(t, y)
  local on = A.FR.set.ext; local ar = ezArmed("ext")
  tx(t, 2, y, "Limits", colors.lightGray, colors.black)
  btn(t, 14, y, 25, y, ar and "TAP AGAIN" or on and "EXTENDED" or "NORMAL", ar and colors.orange or on and colors.green or colors.gray, colors.white, function()
    if on then return A.FR.setExt(false) end
    if not CFG.profile and not ezArm("ext") then return "STEEPER, TIGHTER, MORE G NEAR HILLS? TAP AGAIN" end
    return A.FR.setExt(true) end); EZ.hits[#EZ.hits][6] = "LIMITS"
end
function EZ.scrVert(t)
  local FR = A.FR; local set, terr = FR.set, FR.terr or {}; local g0 = CFG.groundY or 63
  tx(t, 2, 3, "VERTICAL", colors.cyan, colors.black); EZ.nrmBtn(t)
  local cz = EZ.crzRow(t, 4)
  tx(t, 2, 5, "new trips", colors.lightGray, colors.black)      -- fitted to the distance, or always the one of now
  btn(t, 14, 5, 25, 5, set.crzY and "ALWAYS " .. set.crzY or "AUTO", colors.gray, set.crzY and colors.yellow or colors.cyan, function() return FR.setFly("crzY", not set.crzY and cz or nil) end); EZ.hits[#EZ.hits][6] = "NEW TRIPS"
  local function ang(y, k, lbl)
    local v = CFG[k]; local function go(d) return function() local n = FR.ANG[k]; if not FR.ov(k) and (v + d < n[2] or v + d > n[3]) then return "THAT IS THE LIMIT FOR THIS PLANE" end; return FR.setFly(k, v + d) end end
    EZ.setRow(t, y, lbl, fmt("%.1f\176", v), set[k] ~= nil, go(-0.5), go(0.5), function() return FR.setFly(k, nil) end, EZ.bad(k, v))
  end
  ang(6, "climbFpa", "Climb FPA"); ang(8, "descFpa", "Desc. FPA")
  local g = set.gs or A.APPDEF.gs; local L = A.APPLIM.gs
  local function gs(d) return function() if not FR.ov("gs") and (g + d < 2 or g + d > L[2]) then return "THAT IS THE LIMIT FOR THIS PLANE" end; return FR.setFly("gs", g + d) end end
  EZ.setRow(t, 10, "Glideslope", fmt("%.1f\176", g), set.gs ~= nil, gs(-0.5), gs(0.5), function() return FR.setFly("gs", nil) end, EZ.bad("gs", set.gs))
  EZ.safeAt(t, 7, "climbFpa", nil, "\176"); EZ.safeAt(t, 9, "descFpa", nil, "\176"); if not EZ.safeAt(t, 11, "gs", nil, "\176") then tx(t, 2, 11, "for airports on auto", colors.lightGray, colors.black) end
  EZ.extBtn(t, 12)
  local tp = terr.top; local m, thin = FR.msa()
  tx(t, 2, 13, "Terrain line", colors.lightGray, colors.black)
  btn(t, 14, 13, 25, 13, tp and hgt(tp) or LAND[terr.kind or ""] or "NOT SET", terr.kind and colors.blue or colors.orange, terr.kind and colors.white or colors.black, function() EZ.scr = "tline"; EZ.dl = nil end); EZ.hits[#EZ.hits][6] = "TERRAIN LINE"
  local q = FR.fastCrz()      -- the altitude where it flies fastest: one tap takes it
  if q then local on = abs(cz - q.y) <= 5 and set.fast and not set.vCrz
    tx(t, 2, 14, "Fastest at", colors.lightGray, colors.black)
    btn(t, 14, 14, 25, 14, on and "THIS ALT" or fmt("Y%d %dm/s", q.y, round(q.v)), on and colors.gray or colors.green, colors.white, function() F.cmd("crz fast"); return tostring(M.msg) end); EZ.hits[#EZ.hits][6] = "FASTEST" end
  if tp or terr.kind ~= "flat" then stepRow(t, 15, m and "MSA " .. hgt(m) or "MSA: line+40", tp and hgt(tp) or "?",      -- - and + move the line, the MSA goes with it
    function() local v = tp and tp - 10; F.cmd("terrain " .. ((v and v > g0) and v or "off")); return tostring(M.msg) end,
    function() F.cmd("terrain " .. ((tp or g0) + 10)); return tostring(M.msg) end, tp and colors.yellow or colors.white)
    if m then tx(t, 2, 15, "MSA " .. hgt(m), thin and colors.red or colors.lime, colors.black) end end
  if m and cz < m then tx(t, 17 + floor((6 - #hgt(cz)) / 2), 4, hgt(cz), colors.orange, colors.black) end      -- it flies higher than that: the MSA counts
  EZ.perfTabs(t, "vert")
end
-- the approach to one runway: everything on AUTO is worked out for that airport (runway length, obstacle before it, terrain, thin air)
function EZ.apList()
  local l = {}; for id in pairs(APTS) do l[#l + 1] = id end; table.sort(l); return l
end
function EZ.scrApp(t)
  local FR = A.FR; local l = EZ.apList()
  local id = EZ.apId and APTS[EZ.apId] and EZ.apId or PLAN.dest and APTS[PLAN.dest] and PLAN.dest
  if not id then local a = aptList()[1]; id = a and rwysOf(a.apt)[1] or l[1] end
  if not id then
    tx(t, 2, 3, "APPROACH", colors.cyan, colors.black); tx(t, 2, 5, "No runway saved yet.", colors.lightGray); tx(t, 2, 6, "AIRPORTS > + NEW RUNWAY", colors.lightGray)
    EZ.perfTabs(t, "app"); return
  end
  local r = APTS[id]; local a, Ap = r.app or {}, A.APP(r)
  tx(t, 2, 3, ("APPR " .. id:gsub("/", " ")):sub(1, 17), colors.cyan, colors.black)
  if #l > 1 then btn(t, 20, 3, 25, 3, "NEXT", colors.gray, colors.white, function() local k = 1; for i, q in ipairs(l) do if q == id then k = i % #l + 1 end end; EZ.apId = l[k] end) end
  local function put(k) return function(v) return (FR.appSet(id, k, v)) end end
  -- glideslope: two step sizes
  local gs, g, L = put("gs"), Ap.gs, A.APPLIM.gs
  tx(t, 2, 5, "G/S", colors.lightGray, colors.black)
  for _, q in ipairs({ { 6, "-.5", -0.5 }, { 10, "-.1", -0.1 }, { 19, "+.1", 0.1 }, { 23, "+.5", 0.5 } }) do
    btn(t, q[1], 5, q[1] + 2, 5, q[2], colors.gray, colors.white, function()
      local v = floor((g + q[3]) * 10 + 0.5) / 10; if abs(q[3]) > 0.3 and FR.set.ext then v = EZ.gsNext(Ap, q[3]); if v > L[2] or Ap.stp then return gs(v) end elseif Ap.stp then return "USE -.5 AND +.5 FOR STEEP ONES" end
      if FR.ov("gs") then return gs(v) end
      if v > L[2] + 0.01 then return fmt("STEEPER THAN %.1f\176 IS NOT SAFE FOR THIS PLANE", L[2]) elseif v < 2 then return "FLATTER THAN 2\176 IS NOT SAFE" end
      return gs(v) end) end
  tx(t, 14, 5, EZ.gsTxt(Ap), (a.gs or a.sd) and (not Ap.stp and EZ.bad("gs", a.gs) and colors.red or colors.yellow) or colors.cyan, colors.black)
  EZ.hits[#EZ.hits + 1] = { 13, 5, 18, 5, function() if not a.gs and not a.sd then return "AUTOMATIC ALREADY" end; return gs(nil) end, "G/S AUTO" }
  local why = Ap.stp and "early pull-up, then " .. fmt("%d\176", Ap.gs) or ({ HILL = "steep: obstacle ahead", PLANE = "flatter: heavy to steer", TERRAIN = "steep: high terrain", STD = "your standard glideslope", SHORT = "flatter: short runway" })[Ap.gsWhy or ""]
  if not EZ.safeAt(t, 6, "gs", id, "\176", fmt(" now %.1fm/s", Ap.vapp * math.sin(math.rad(Ap.gs)))) then tx(t, 2, 6, why or fmt("descent %s before it", kmTxt(Ap.fafDist)), colors.lightGray, colors.black) end
  local vp, lo, hi = put("dV"), FR.vapLim(Ap.gs)
  EZ.setRow(t, 7, "Vapp", round(Ap.vapp), a.dV ~= nil, function() if not FR.ov("dV") and Ap.dV - 1 < lo then return "SLOWER IS NOT SAFE FOR THIS PLANE" end; return vp(Ap.dV - 1) end,
    function() if not FR.ov("dV") and Ap.dV + 1 > hi then return "FASTER IT WOULD LAND ON THE NOSE WHEEL" end; return vp(Ap.dV + 1) end, function() return vp(nil) end, EZ.bad("dV", a.dV, id))
  if not EZ.safeAt(t, 8, "dV", id) and Ap.vAuto then tx(t, 2, 8, "slow: short runway", colors.lightGray, colors.black) end; EZ.safeAt(t, 10, "vT", id); EZ.safeAt(t, 12, "fafAgl", id, "m")
  local vt, lim, vmo = put("vT"), a.vT, CFG.Vmo or 130
  EZ.setRow(t, 9, "Max arrival", lim or "none", lim ~= nil, function() return vt((lim or vmo) - 5) end, function() if not lim then return "NO SPEED LIMIT ALREADY" end; if lim + 5 >= vmo then return vt(nil) end; return vt(lim + 5) end, function() return vt(nil) end, EZ.bad("vT", lim, id))
  local fa = put("fafAgl"); local fh = round(Ap.fafAgl)
  local function faR(v, s)      -- OVERRIDE: warned, then as far as wanted
    local w0 = a.fafAgl; local e, ok = FR.appSet(id, "fafAgl", v); if not ok then return e end
    if abs(A.APP(r).fafAgl - Ap.fafAgl) < 0.5 then FR.appSet(id, "fafAgl", w0); return v > fh and "NO AIR ABOVE THAT" or "A HILL NEEDS IT THIS HIGH" end
    return s end
  EZ.setRow(t, 11, "Final from", fh .. "m", a.fafAgl ~= nil, function() if FR.ov("fafAgl") then return faR(floor((fh - 1) / 10) * 10, "FINAL APPROACH STARTS LOWER") end; if fh <= 50 then return "NOT LOWER: TOO CLOSE TO THE GROUND" end; fa(floor((fh - 1) / 10) * 10); return "FINAL APPROACH STARTS LOWER" end,
    function() if FR.ov("fafAgl") then return faR((floor(fh / 10) + 1) * 10, "FINAL APPROACH STARTS HIGHER") end; if fh >= 250 or Ap.fafAlt >= CFG.ceiling - 16 then return "NOT HIGHER FOR THIS PLANE" end; fa((floor(fh / 10) + 1) * 10); return "FINAL APPROACH STARTS HIGHER" end, function() fa(nil); return "FINAL APPROACH ALTITUDE: AUTO" end, EZ.bad("fafAgl", a.fafAgl, id))
  tx(t, 2, 13, "Pattern", colors.lightGray, colors.black)
  local via = Ap.via or "STR"
  btn(t, 11, 13, 25, 13, Ap.cv and "CURVED FROM " .. ({ "N", "E", "S", "W" })[floor((Ap.vr.crs + 180) % 360 / 90 + 0.5) % 4 + 1] or ({ STR = "STRAIGHT-IN", L = "LEFT PATTERN", R = "RIGHT PATTERN" })[via], colors.blue, colors.white, function()
    if Ap.cv or via == "R" then local s, ok = FR.appSet(id, "via", nil); if not ok then return s end; return EZ.cvTap(id) end
    local nx = ({ STR = "L", L = "R" })[via]; local s, ok = FR.appSet(id, "via", nx); if not ok then return s end
    return ({ L = "ARRIVES OVER A LEFT-HAND PATTERN", R = "ARRIVES OVER A RIGHT-HAND PATTERN" })[nx or ""] or "STRAIGHT-IN APPROACH" end)
  btn(t, 2, 14, 25, 14, "TOUCHDOWN + FINAL \16", colors.blue, colors.white, function() EZ.scr = "app2"; EZ.a2 = id; EZ.a2B = EZ.scr0 end); EZ.hits[#EZ.hits][6] = "TOUCHDOWN"
  local need = Ap.short and Ap.needS or Ap.need
  if Ap.tooShort or Ap.obsBad then tx(t, 2, 15, Ap.nfBad and "NO-FLY ZONE IN THE WAY" or Ap.obsBad and "OBSTACLE TOO HIGH" or fmt("TOO SHORT: needs %d m", Ap.needS), colors.red, colors.black)
  else tx(t, 2, 15, r.len and fmt("needs %d of %d m", need, r.len) or fmt("needs %d m", need), Ap.short and colors.orange or colors.lime, colors.black) end
  if EZ.apB then
    bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = EZ.apB; EZ.apB = nil end },
      { "MISSED APPR", colors.blue, nil, function() EZ.scr = "abort"; EZ.abB = "app"; EZ.abId = id end },
      { "ALL AUTO", colors.blue, nil, function() for _, k in ipairs({ "gs", "dV", "vT", "fafAgl", "via", "cv" }) do local s, ok = FR.appSet(id, k, nil); if not ok then return s end end; return "APPROACH AUTOMATIC: FITTED TO THIS AIRPORT" end } })
  else EZ.perfTabs(t, "app") end
end
function EZ.scrApp2(t)
  local FR = A.FR; local id = EZ.a2; local r = id and APTS[id]; if not r then EZ.scr = nil; return end
  local a, Ap, L = r.app or {}, A.APP(r), A.APPLIM
  tx(t, 2, 3, ("APPR " .. id:gsub("/", " ")):sub(1, 17), colors.cyan, colors.black)
  local function row(y, k, lbl, step, show, say, lo, hi)
    lo, hi = lo or L[k][1], hi or L[k][2]; if FR.ov(k) then lo, hi = -1e9, 1e9 end      -- (appSet warns, and knows the outermost ends)
    local function val(P) return k == "aim" and FR.tdOf(P) or P[k] or 0 end      -- (the aim point is where it touches down)
    local function go(d) return function()
      local v = (d > 0 and floor(val(Ap) / step + 0.01) + 1 or math.ceil(val(Ap) / step - 0.01) - 1) * step; if d > 0 and v < lo then v = lo end; if v < lo or v > hi then return "THAT IS THE LIMIT FOR THIS PLANE" end
      local was, w0 = val(Ap), a[k]; local e, ok = FR.appSet(id, k, v); if not ok then return e end
      if abs(val(A.APP(r)) - was) < 0.01 then FR.appSet(id, k, w0); return k == "ifDist" and d < 0 and not FR.ov(k) and Ap.tfMin and (a.gs and "THE TERRAIN LINE NEEDS IT: STEEPER, OR OVERRIDE" or "THE TERRAIN LINE NEEDS IT. SHORTER: OVERRIDE") or "THAT IS THE LIMIT FOR THIS PLANE" end      -- (the approach itself needs more)
      local q = A.APP(r); return k == "ifDist" and (q.fafLow or q.gsT) and e or say end end
    EZ.setRow(t, y, lbl, show(val(Ap)), a[k] ~= nil, go(-1), go(1), function() local e, ok = FR.appSet(id, k, nil); return ok and (k == "ifDist" and "FINAL LEG" or lbl:upper()) .. ": AUTOMATIC" or e end, EZ.bad(k, a[k], id), k == "ifDist" and "Final leg" or nil)
  end
  local function m(v) return round(v) .. "m" end
  local function km(v) return fmt("%.1fkm", v / 1000) end
  row(5, "aim", "Aim point", 20, m, "AIM POINT ON THE RUNWAY MOVED", 150, min(400, r.len and max(150, r.len - 300) or 400)); if not EZ.safeAt(t, 6, "aim", id, "m") then tx(t, 2, 6, "touches down this far in", colors.lightGray, colors.black) end
  row(7, "tch", "Threshold", 1, m, "CROSSES THE THRESHOLD AT THIS HEIGHT", 1, 15); if not EZ.safeAt(t, 8, "tch", id, "m") then tx(t, 2, 8, "crossed this high (TCH)", colors.lightGray, colors.black) end
  row(9, "ifDist", EZ.safeLb("Final leg", "Final", "ifDist", id), 500, km, "LENGTH OF THE STRAIGHT FINAL CHANGED", 0, L.ifDist[2])
  tx(t, 2, 10, "after a miss", colors.lightGray, colors.black); btn(t, 15, 10, 25, 10, FR.set.ifG and "LONGER" or "SAME", FR.set.ifG and colors.green or colors.gray, colors.white, function() return FR.setGrow(not FR.set.ifG) end); EZ.hits[#EZ.hits][6] = "AFTER A MISS"      -- (for all airports)
  if Ap.cv then EZ.setRow(t, 11, "Turn", fmt("%d\176", Ap.cvA or 60), a.cvA ~= nil, function() return (FR.appSet(id, "cvA", (Ap.cvA or 60) - 15)) end, function() return (FR.appSet(id, "cvA", (Ap.cvA or 60) + 15)) end, function() return (FR.appSet(id, "cvA", nil)) end)
    tx(t, 2, 12, fmt("bend %.1f km wide", Ap.cvR / 1000), colors.lightGray, colors.black)
  else row(11, "patW", "Pattern", 500, km, "WIDTH OF THE TRAFFIC PATTERN CHANGED"); if FR.ov("patW") then tx(t, 2, 12, fmt("safe %g-%gkm", L.patW[1] / 1000, L.patW[2] / 1000), colors.lime, colors.black) else tx(t, 2, 12, (Ap.via == "STR" or not Ap.via) and "not used: straight-in" or "beside the runway", colors.lightGray, colors.black) end end
  local need = Ap.short and Ap.needS or Ap.need
  if Ap.tooShort then tx(t, 2, 14, fmt("TOO SHORT: needs %d m", Ap.needS), colors.red, colors.black)
  else tx(t, 2, 14, r.len and fmt("needs %d of %d m", need, r.len) or fmt("needs %d m", need), Ap.short and colors.orange or colors.lime, colors.black) end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.apId = id; EZ.scr = EZ.a2B end }, { "MISSED APPR", colors.blue, nil, function() EZ.scr = "abort"; EZ.abB = "app2"; EZ.abId = id end },
    { "ALL AUTO", colors.blue, nil, function() for _, k in ipairs({ "aim", "tch", "ifDist", "patW", "cvA" }) do local e, ok = FR.appSet(id, k, nil); if not ok then return e end end; return "TOUCHDOWN AND FINAL: AUTOMATIC" end } })
end
-- engine-out practice: one engine is held at zero for a while, the autopilot copes; it comes back by itself
function EZ.scrDrill(t)
  local n = #(CFG.engines or { 1, 2 }); local D = A.FR.drill
  if S.onGround then EZ.scr = "auto"; return end
  tx(t, 2, 3, "ENGINE-OUT DRILL", colors.cyan, colors.black)
  tx(t, 2, 5, "Practice: one engine off", colors.lightGray); tx(t, 2, 6, "for 15 s. It comes back", colors.lightGray); tx(t, 2, 7, "by itself.", colors.lightGray)
  for i = 1, min(n, 8) do local x, y = 2 + ((i - 1) % 2) * 12, 9 + floor((i - 1) / 2) * 2; local on = D and D.i == i; local k = "dr" .. i
    btn(t, x, y, x + 10 + (i + 1) % 2 * 0 + ((i % 2 == 0) and 1 or 0), y, on and "OFF NOW" or ezArmed(k) and "TAP AGAIN" or "ENGINE " .. i, (on and colors.red) or ezArmed(k) and colors.orange or colors.gray, colors.white, function()
      if D then return "ONE AT A TIME" end; if not ezArm(k) then return "SWITCHES ENGINE " .. i .. " OFF FOR 15 s. TAP AGAIN" end
      F.cmd("drill " .. i .. " 15"); return tostring(M.msg) end) end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "auto" end }, D and { "END IT NOW", colors.green, nil, function() F.cmd("drill off") end } or nil })
end
-- landing flaps with bearings of their own: what they are set to now, how far they go down for a landing, what they are worth
function EZ.scrFlaps(t)
  local FR, L = A.FR, A.LEARN.fl; local set, now, full = FR.set, A.flap(), L and L.L or 0; local half = floor(full / 2 + 0.5)
  tx(t, 2, 3, "LANDING FLAPS", colors.cyan, colors.black)
  local nm = now == 0 and "UP" or full > 0 and (now >= full and "FULL" or now == half and "HALF") or now .. " of 15"
  tx(t, 2, 4, "Now: " .. nm .. (M.flapOvr and " (by hand)" or ""), colors.white, colors.black)
  local function hand(v, n) return function()
    if S.onGround then return "ONLY WHILE FLYING: THE TAKEOFF SETS THEM ITSELF" end
    if M.phase ~= "AIR" then return "NOT DURING THE LANDING" end
    if not L then return "NOT MEASURED YET: FLY STRAIGHT AND LEVEL" end
    if v and v > 0 and S.V > 1.35 * CFG.Vapp then local e = A.FR.ask("flap", "TOO FAST FOR FLAPS: SLOW DOWN FIRST"); if e then return e end end
    F.cmd(v and "flap " .. v .. " ez" or "flap"); return v and "FLAPS " .. n .. ". AUTOMATIC AGAIN FOR THE LANDING" or "FLAPS: AUTO" end end
  if full > 0 then
    local function on(v) return (M.flapOvr == v) and colors.cyan or colors.gray, (M.flapOvr == v) and colors.black or colors.white end
    local b1, f1 = on(0); btn(t, 2, 5, 6, 5, "UP", b1, f1, hand(0, "UP")); local b2, f2 = on(half); btn(t, 8, 5, 13, 5, "HALF", b2, f2, hand(half, "HALF"))
    local b3, f3 = on(full); btn(t, 15, 5, 20, 5, "FULL", b3, f3, hand(full, "FULL")); local b4, f4 = on(nil); btn(t, 22, 5, 25, 5, "AUTO", b4, f4, hand(nil))
    tx(t, 2, 7, "For landing:", colors.lightGray, colors.black)
    local function ldg(v, n) return function()
      if M.phase == "APPROACH" or M.phase == "FLARE" then return "NOT DURING THE LANDING" end
      if set.flL == v then return "THAT IS SET ALREADY" end; F.cmd("flap ldg " .. (v or "full")); return "LANDINGS WITH FLAPS " .. n end end
    for i, q in ipairs({ { 0, "UP", 2, 6 }, { 1, "HALF", 8, 13 }, { nil, "FULL", 15, 20 } }) do local v = q[1]; if i == 3 then v = nil end
      btn(t, q[3], 8, q[4], 8, q[2], set.flL == v and colors.green or colors.gray, colors.white, ldg(v, q[2])) end
    local b0 = FR.nrm.Vapp; local d = FR.lfDV()
    tx(t, 2, 10, d > 0 and ("Final approach %d m/s,"):format(b0 - d) or ("Final approach %d m/s."):format(b0), colors.white, colors.black)
    if d > 0 then tx(t, 2, 11, ("%d slower than without."):format(d), colors.white) end
    if FR.lfBad then tx(t, 2, 12, "Uneven: up for this trip", colors.orange) end
  else
    local W = { ["WRONG WAY ROUND"] = { "They go up, not down.", "Run setup again." }, UNEVEN = { "Only one of them works.", "Repair it, then measure." }, ["TOO SMALL"] = { "Too small to help.", "Add sails to them, or a", "bigger angle (25 is good)." },
      ["PULL TOO HARD"] = { "They pull the nose too", "hard. Move them nearer to", "the balance point." }, ["TOO MUCH DRAG"] = { "They brake too hard for", "the engines. Set a smaller", "angle on the bearings." } }
    local T = FR.lfT and { "Being measured now." } or not L and { "Not measured yet. Fly", "straight and level for", "half a minute: it goes", "by itself. UP, HALF and", "FULL are here after that." } or W[L.why or ""] or { "Could not be measured." }
    if L then tx(t, 2, 6, "They stay up:", colors.yellow, colors.black) end
    for i, l in ipairs(T) do tx(t, 2, 6 + i, l, colors.lightGray, colors.black) end
  end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "auto" end }, L and { ezArmed("flm") and "TAP AGAIN" or "MEASURE AGAIN", ezArmed("flm") and colors.orange or colors.blue, nil,
    function() if M.phase == "APPROACH" or M.phase == "FLARE" then return "NOT DURING THE LANDING" end; if not ezArm("flm") then return "FORGETS WHAT IT KNOWS ABOUT THE FLAPS - TAP AGAIN" end; F.cmd("flap test"); return "THEY ARE TRIED IN THE NEXT LEVEL FLIGHT" end } or nil })
end
-- CONTROLS: look at one group or one flap while parked and turn it round, without the whole setup
function EZ.scrCtl(t)
  local FR = A.FR; tx(t, 2, 3, "CONTROLS", colors.cyan, colors.black)
  local ch = FR.ctAny(); tx(t, 12, 3, ch and "not as in setup" or "as in setup", ch and colors.yellow or colors.lightGray, colors.black)
  tx(t, 2, 4, "Tap one, look from outside", colors.lightGray, colors.black)
  local function turn(y, id, rev, fn) local on = ezArmed(id)
    btn(t, 15, y, 25, y, on and "TAP AGAIN" or "TURN ROUND", on and colors.orange or rev and colors.yellow or colors.gray, rev and not on and colors.black or colors.white, function()
      if not ezArm(id) then return "ONLY IF IT WENT THE WRONG WAY. TAP AGAIN" end; EZ.arm = nil; return fn() end); EZ.hits[#EZ.hits][6] = "TURN " .. id end
  local y = 5
  for _, ax in ipairs({ "pitch", "roll", "yaw" }) do if #(CFG.surfaces[ax] or {}) > 0 then local n = FR.ctN[ax]
    btn(t, 2, y, 13, y, n, FR.ct and FR.ct.ax == ax and not FR.ct.one and colors.green or colors.blue, colors.white, function() return FR.ctMove(ax) end)
    turn(y, n, FR.ctRev(ax), function() return FR.ctTurn(ax) end); y = y + 1 end end
  local L = FR.ctList(); local i = (EZ.ctI or 1); if i > #L then i = 1 end; local e = L[i]
  if e then
    tx(t, 2, 9, "Only one of them:", colors.lightGray, colors.black)
    btn(t, 2, 10, 25, 10, ("%d of %d, %s \16"):format(i, #L, e.side), colors.gray, colors.white, function() EZ.ctI = i % #L + 1; local q = L[EZ.ctI]; return FR.ctMove(q.ax, q.k) end); EZ.hits[#EZ.hits][6] = "NEXT FLAP"
    btn(t, 2, 11, 13, 11, "MOVE IT", FR.ct and FR.ct.one == e.k and colors.green or colors.blue, colors.white, function() return FR.ctMove(e.ax, e.k) end)
    turn(11, "FLAP", e.rev, function() return FR.ctOne(e.k, e.ax) end)
  end
  local h = round(S.hdg or 0) % 360; local w = ({ "NORTH", "EAST", "SOUTH", "WEST" })[floor(h / 90 + 0.5) % 4 + 1]
  tx(t, 2, 13, "Nose: " .. w, colors.white, colors.black)
  local on = ezArmed("nose"); btn(t, 15, 13, 25, 13, on and "TAP AGAIN" or "IT IS NOT", on and colors.orange or colors.gray, colors.white, function()
    if not ezArm("nose") then return "TURNS IT A QUARTER TO THE RIGHT. TAP AGAIN" end; EZ.arm = nil; return FR.ctNose(1) end); EZ.hits[#EZ.hits][6] = "TURN NOSE"
  local fx = FR.set.fix; tx(t, 2, 15, "Auto-fix", colors.lightGray, colors.black)
  btn(t, 15, 15, 25, 15, fx and "ON" or "OFF", fx and colors.green or colors.gray, colors.white, function() return FR.setFix(not fx) end); EZ.hits[#EZ.hits][6] = "AUTO-FIX"
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "auto" end },
    { "NUMBERS", colors.blue, nil, function() local v = FR.ctNow(); if type(v) == "string" then return v end; EZ.ctV, EZ.ctW = v, {}; for k, x in pairs(v) do EZ.ctW[k] = x end; EZ.scr = "ctnum" end },
    ch and { ezArmed("ctb") and "TAP AGAIN" or "AS IN SETUP", ezArmed("ctb") and colors.orange or colors.gray, nil, function() if not ezArm("ctb") then return "TAKES BACK EVERY CHANGE SINCE SETUP. TAP AGAIN" end; EZ.arm = nil; return FR.ctBack() end } or nil })
end
function EZ.scrCtNum(t)      -- the numbers setup asked for, one by one
  local FR, V, W = A.FR, EZ.ctV, EZ.ctW; if not W then EZ.scr = "ctl"; return end
  tx(t, 2, 3, "NUMBERS FROM SETUP", colors.cyan, colors.black); tx(t, 2, 4, "Blocks, from the middle", colors.lightGray, colors.black)
  local ch
  for i, q in ipairs(FR.ctV) do local k, v = q[1], W[q[1]]; if v ~= V[k] then ch = true end
    if k == "steer" then tx(t, 2, 12, "Nose wheel", v ~= V[k] and colors.yellow or colors.lightGray, colors.black)
      btn(t, 15, 12, 25, 12, "TURN ROUND", v ~= V[k] and colors.yellow or colors.gray, v ~= V[k] and colors.black or colors.white, function() W[k] = -v; return "STEERS THE OTHER WAY AFTER SAVE" end); EZ.hits[#EZ.hits][6] = "TURN WHEEL"
    elseif v then local function put(d) return function() W[k] = clamp(round((v + d * q[3]) * 10) / 10, q[4], q[5]) end end
      stepRow(t, 4 + i, q[2], fmt(v % 1 == 0 and "%d" or "%.1f", v), put(-1), put(1), v ~= V[k] and colors.yellow or colors.white); EZ.hits[#EZ.hits][6] = q[2] .. " +"; EZ.hits[#EZ.hits - 1][6] = q[2] .. " -" end end
  tx(t, 2, 14, "SAVE restarts the", colors.lightGray, colors.black); tx(t, 2, 15, "computer.", colors.lightGray, colors.black)
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.ctW = nil; EZ.scr = "ctl" end },
    ch and { ezArmed("cts") and "TAP AGAIN" or "SAVE", ezArmed("cts") and colors.orange or colors.green, nil, function() if not ezArm("cts") then return "SAVES THEM AND RESTARTS THE COMPUTER. TAP AGAIN" end; EZ.arm = nil; return FR.ctSave(W) end } or nil })
end
local function scrAuto(t)
  local FR = A.FR or {}
  local set = FR.set or {}
  tx(t, 2, 3, "SYSTEMS", colors.cyan, colors.black)
  local snd = set.sound ~= false
  tx(t, 2, 5, "Tones", colors.lightGray, colors.black)
  btn(t, 10, 5, 25, 5, (FR.spk == false) and "NO SPEAKER" or (snd and "ON" or "OFF"), (snd and FR.spk) and colors.green or colors.gray, colors.white, function() F.cmd("sound " .. (snd and FR.spk and "off" or "on")); return tostring(M.msg) end)
  -- wing flaps by hand; automatic again for every landing
  local fl = M.flapOvr
  local function flap(d) return function()
    if S.onGround then return "ONLY WHILE FLYING: THE TAKEOFF SETS THEM ITSELF" end
    if M.phase ~= "AIR" then return "NOT DURING THE LANDING" end
    local v = clamp((floor((fl or A.flap()) / 3 + 0.5) + d) * 3, 0, 15); F.cmd("flap " .. v .. " ez"); return "FLAPS " .. v .. " OF 15. AUTOMATIC AGAIN FOR THE LANDING" end end
  if CFG.surfaces.flap then tx(t, 2, 6, "Flaps", colors.lightGray, colors.black); btn(t, 10, 6, 25, 6, "LANDING FLAPS \16", colors.blue, colors.white, function() EZ.scr = "flaps" end)
  else EZ.setRow(t, 6, "Flaps", fl or A.flap(), fl ~= nil, flap(-1), flap(1), function() F.cmd("flap"); return "FLAPS: AUTO" end) end
  local off = set.noEng      -- (the watch over the engines: with it off a stopped engine is not noticed)
  tx(t, 2, 7, "Engines", colors.lightGray, colors.black)
  btn(t, 10, 7, 25, 7, ezArmed("eng") and "TAP AGAIN: OFF" or off and "CHECK OFF" or "CHECK ON", ezArmed("eng") and colors.orange or off and colors.gray or colors.green, colors.white, function()
    if not off and not ezArm("eng") then return "A STOPPED ENGINE IS THEN NOT NOTICED. TAP AGAIN" end; return FR.setEng(off) end); EZ.hits[#EZ.hits][6] = "ENGINE CHECK"
  if S.onGround then
    tx(t, 2, 8, "Wrong way?", colors.lightGray, colors.black); btn(t, 13, 8, 25, 8, "CONTROLS \16", colors.blue, colors.white, function() EZ.scr = "ctl" end); EZ.hits[#EZ.hits][6] = "CONTROLS"
    tx(t, 2, 9, "CONTROLS CHECK: a short", colors.lightGray, colors.black); tx(t, 2, 10, "roll ahead to test them.", colors.lightGray)
  else
    tx(t, 2, 8, "Wrong way?", colors.lightGray, colors.black); btn(t, 13, 8, 25, 8, "CONTROLS \16", colors.blue, colors.white, function() EZ.scr = "ctl" end); EZ.hits[#EZ.hits][6] = "CONTROLS"
    tx(t, 2, 9, "TUNE: small movements fit", colors.lightGray, colors.black); tx(t, 2, 10, "the autopilot to it.", colors.lightGray)
  end
  tx(t, 2, 12, "Speeds, angles, bank and", colors.lightGray, colors.black); tx(t, 2, 13, "approaches: page PERF", colors.lightGray)
  local b = { { "BACK", colors.gray, nil, function() EZ.scr = EZ.bk end } }
  if not S.onGround then
    b[#b + 1] = { "LEVEL OFF", colors.orange, colors.black, function() F.cmd("level"); return tostring(M.msg) end }
    b[#b + 1] = { FR.tune and "TUNING..." or (ezArmed("tune") and "TAP AGAIN" or "TUNE"), ezArmed("tune") and colors.orange or colors.blue, nil,
      function() if not FR.tune and not ezArm("tune") then return "ROCKS THE PLANE FOR 30 S TO LEARN - TAP AGAIN" end; F.cmd("tune"); return tostring(M.msg) end }
    if #(CFG.engines or { 1, 2 }) > 1 and not off then b[#b + 1] = { "ENG. DRILL", colors.gray, nil, function() EZ.scr = "drill" end } end
  elseif M.phase == "PARKED" then
    b[#b + 1] = { ezArmed("chk") and "TAP AGAIN" or "CONTROLS CHECK", ezArmed("chk") and colors.orange or colors.blue, nil,
      function() if not ezArm("chk") then return "ROLLS 600 m STRAIGHT AHEAD - ALL FREE? TAP AGAIN" end; F.cmd("ctlchk"); return tostring(M.msg) end }
    -- changed on purpose, and the player knows what it does: no check needed
    if FR.st and FR.st.s == "CHANGED" then b[#b + 1] = { ezArmed("fine") and "TAP AGAIN" or "IT IS FINE", ezArmed("fine") and colors.orange or colors.gray, nil,
      function() if not ezArm("fine") then return "FLY THE PLANE AS IT IS NOW? TAP AGAIN" end; F.cmd("parts ok"); return tostring(M.msg) end } end
  end
  bottom(t, b)
end
-- what a pilot must know about one runway direction: hill before it, steep approach, one-way
local function scrRules(t)
  local id = EZ.rid; local r = id and APTS[id]
  if not r then EZ.scr = nil; return end
  local apt = r.apt or id:match("^[^/]+")
  local a = r.app or {}
  tx(t, 2, 3, "RULES " .. apt .. " " .. rwyNm(id), colors.cyan, colors.black)
  local other = A.FR.oppRwy(id)
  if other then btn(t, 18, 3, 25, 3, "TO " .. rwyNm(other), colors.blue, colors.white, function() EZ.rid = other end) end
  local function put(k, v)
    r.app = r.app or {}; r.app[k] = v; if k == "obsD" or k == "obsH" then r.tops = nil end; A.saveApts()
    if id == PLAN.dest and (M.phase == "PARKED" or M.phase == "AIR") then A.replan() end
  end
  local Ap = A.APP(r)
  btn(t, 2, 5, 25, 5, fmt("APPROACH: %.1f\176, %d m/s", Ap.gs, round(Ap.vapp)), colors.blue, colors.white, function() EZ.scr = "app"; EZ.apB = "rules"; EZ.apId = id end); EZ.hits[#EZ.hits][6] = "APPROACH SETUP"
  local d, h = a.obsD or 0, a.obsH or 0
  stepRow(t, 7, "Hill before", (h > 0) and (d .. "m") or "none", function() if d <= 100 then put("obsD", nil); put("obsH", nil) else put("obsD", d - 100) end end,
    function() put("obsD", min(d + 100, 6000)); if h == 0 then put("obsH", 20) end end)
  stepRow(t, 9, " its height", (h > 0) and (h .. "m") or "-", function() if d <= 0 then return "FIRST SET HOW FAR BEFORE THE RUNWAY IT IS" end; if h > 5 then put("obsH", h - 5) end end,
    function() if d <= 0 then return "FIRST SET HOW FAR BEFORE THE RUNWAY IT IS" end; put("obsH", min(h + 5, 600)) end)
  if h > 0 then
    if Ap.obsBad or Ap.tooShort then tx(t, 2, 10, Ap.nfBad and "no-fly zone in the way" or "cannot land over that", colors.red, colors.black)
    else tx(t, 2, 10, fmt("ok: %.1f\176, lands %d m in", Ap.gs, A.FR.tdOf(Ap)), colors.lime, colors.black) end
  end
  btn(t, 2, 12, 12, 13, a.noLdg and "NO LANDING" or "LANDING OK", a.noLdg and colors.red or colors.green, colors.white, function() put("noLdg", (not a.noLdg) or nil) end)
  btn(t, 14, 12, 25, 13, a.noTo and "NO TAKEOFF" or "TAKEOFF OK", a.noTo and colors.red or colors.green, colors.white, function() put("noTo", (not a.noTo) or nil) end)
  tx(t, 2, 15, "only when flying " .. EZDIR[floor(((r.crs or 0) % 360 + 22.5) / 45) % 8 + 1], colors.lightGray, colors.black)
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "rwy" end },
    { "HILLTOP", colors.blue, nil, function() EZ.hq = { hill = true, id = id, back = "rules", x = "", y = "", z = "", focus = "x" }; EZ.padOff = true; EZ.scr = "hill" end },
    { ezArmed("crul") and "TAP AGAIN" or "CLEAR RULES", ezArmed("crul") and colors.orange or colors.gray, nil, function() if not ezArm("crul") then return "FORGETS ALL RULES AND THE HILL HERE. TAP AGAIN" end; for _, k in ipairs({ "gs", "dV", "vT", "obsD", "obsH", "noLdg", "noTo", "note" }) do put(k, nil) end; return "RULES CLEARED" end } })
end

-- this plane: what it needs, and the air it flies in
local function scrPlane(t)
  local L, AIR = A.LPERF, A.AIR or {}
  tx(t, 2, 3, "AIRCRAFT", colors.cyan, colors.black)
  local function row(y, k, v, c) tx(t, 2, y, k, colors.lightGray, colors.black); tx(t, 26 - #v, y, v, c or colors.white) end
  row(4, "Landing dist", A.ldgNeed(A.APPDEF.aim, false) .. " m")
  row(5, " short field", min(A.ldgNeed(A.APPDEF.aim, false), A.ldgNeed(0, true)) .. " m")
  local toMin = A.toNeedMin and A.toNeedMin() or A.toNeed()
  row(6, "Takeoff dist", toMin .. " m")
  local dT, dL = L.def and (L.def.to or L.def.roll), L.def and L.def.roll
  if A.FR.lrW then row(7, "No longer matches", A.FR.lrW, colors.orange)
  elseif dT and dL then row(7, "Not flown yet:", "estimates", colors.orange)
  else local n = dL and 0 or #(L.roll or {}) + #(L.rollS or {}); row(7, "Learned from", n .. ((n == 1) and " landing" or " landings")) end
  tx(t, 2, 9, "AIR", colors.cyan, colors.black)
  row(10, "Air pressure", fmt("%.2f", S.press or 0), ((S.press or 1) < (AIR.minP or 0.51) + 0.05) and colors.orange or colors.white)
  row(11, "Ceiling", AIR.ceil and hgt(AIR.ceil) or "?")
  local g = S.grav; if type(g) == "table" then g = g.y or g[2] end
  row(12, "Gravity", tonumber(g) and fmt("%.1f", abs(g)) or "?")
  if AIR.err then row(13, "Air curve", AIR.err:sub(1, 14), colors.red)
  else row(13, (AIR.match == false) and "Air differs!" or "Air curve", AIR.sel, (AIR.match == false) and colors.orange or colors.lime) end
  -- the four distance sensors (nose, tail, wing tips): room to the ground right now
  local function dv(v) return v and fmt("%.1f", v) or "-" end
  local function dw(v) return v and v >= 10 and fmt("%.0f", v) or dv(v) end
  row(14, "Under nose tail", dw(S.dnose) .. " " .. dw(S.dtail), (S.dnose and not S.optOk) and colors.orange or colors.white)
  row(15, "Under wing tips", dw(S.dwl) .. " " .. dw(S.dwr), (S.dwl and not S.optOk) and colors.orange or colors.white)
  local TL = A.TAIL or {}
  if TL.to or TL.ldg then
    local function tv(v) return v and fmt("%.1f", v.h) or "-" end
    local low = min(TL.to and TL.to.h or 9, TL.ldg and TL.ldg.h or 9)
    row(8, "Tail clearance", tv(TL.to) .. " " .. ((M.phase == "FLARE") and "-" or tv(TL.ldg)), low < 0.4 and colors.red or (low < 0.8 and colors.yellow or colors.lime))
  end
  bottom(t, {
    { "FLIGHT DATA", colors.blue, nil, function() EZ.scr = "data" end },
    { "AIR CURVES", colors.blue, nil, function() EZ.scr = "air"; EZ.pg = 0; EZ.airL = nil end },
    { A.FR.set.noLrn and "LEARNING OFF" or "LEARNING ON", A.FR.set.noLrn and colors.gray or colors.green, nil, function() return A.FR.setLrn(A.FR.set.noLrn) end },
    { ezArmed("lp") and "TAP AGAIN" or "FORGET", ezArmed("lp") and colors.orange or colors.gray, nil,
      function() if ezArm("lp") then F.cmd("lperf reset"); return "LEARNED DISTANCES FORGOTTEN" end end },
  })
end
-- the numbers behind the flight (PROG and POS of the PRO mode), only to look at
function EZ.scrData(t)
  tx(t, 2, 3, "FLIGHT DATA", colors.cyan, colors.black)
  local y = 3
  local function row(k, v) y = y + 1; v = tostring(v); tx(t, 2, y, k, colors.lightGray, colors.black); tx(t, 26 - #v, y, v, colors.white) end
  local nav = M.phase ~= "PARKED" and not S.onGround and (M.lat == "LNAV" or M.lat == "LOC")
  local hT = nav and (M.vert == "VNAV" or M.vert == "GS") and NAV.hTgt
  row("Position", round(S.x) .. " " .. round(S.z))
  row("Altitude", hgt(S.y)); row("Above ground", round(S.ra or 0) .. " m")
  row("Heading", fmt("%03d", round(S.hdg or 0) % 360)); row("Track", fmt("%03d", round(S.trk or S.hdg or 0) % 360))
  row("Ground speed", fmt("%.1f m/s", S.gs or 0)); row("Vertical", fmt("%+.1f m/s", S.vs or 0))
  row("Off the route", nav and fmt("%+d m", round(NAV.xtk or 0)) or "-")
  row("Off the path", hT and fmt("%+d m", round(S.y - hT)) or "-")
  local dtg = nav and NAV.dtg
  row("Descent in", dtg and NAV.todDist and dtg > NAV.todDist and kmTxt(dtg - NAV.todDist) or "-")
  row("Flaps", A.flap() .. " of 15"); row("Control power", F.FUEL.hydOk and "OK" or "NONE")
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil end } })
end
-- air curves: the mod's default, the server's own, and every imported file; tap one to use it
local function scrAir(t)
  local AIR = A.AIR or {}
  tx(t, 2, 3, "AIR CURVES", colors.cyan, colors.black)
  if not EZ.airL or ezNow() - (EZ.airT or 0) > 3 then EZ.airL = A.airList(); EZ.airT = ezNow() end
  local l = EZ.airL
  local per = 4
  pager(t, #l, per)
  tx(t, 2, 4, (AIR.srvIsDefault == nil) and "Tap one to use it" or (AIR.srvIsDefault and "World: the mod's default" or "World: its own air curve"),
    colors.lightGray, colors.black)
  for i = 1, per do
    local a = l[EZ.pg * per + i]; local y = 2 + i * 3
    if a then
      local bg = a.sel and colors.green or colors.gray
      btn(t, 2, y, a.builtin and 25 or 20, y + 1, "", bg, colors.white, function()
        if a.err then return a.name .. ": " .. a.err end
        EZ.airL = nil; return A.airUse(a.name) end)
      tx(t, 3, y, a.name, colors.white, bg)
      if a.sel then tx(t, (a.builtin and 25 or 20) - 6, y, "IN USE", colors.white, bg) end
      if a.err then tx(t, 3, y + 1, tostring(a.err):sub(1, 17), colors.red, bg)
      else
        local fits = a.diff and a.diff < 0.02
        tx(t, 3, y + 1, fmt("top %s", a.top and hgt(a.top) or "?"), a.sel and colors.white or colors.lightGray, bg)
        if a.diff then tx(t, 14, y + 1, fits and "fits" or "differs", fits and colors.lime or colors.orange, bg) end
      end
      if not a.builtin then
        local k = "ad" .. a.name
        btn(t, 22, y, 25, y + 1, ezArmed(k) and "SURE" or "X", ezArmed(k) and colors.orange or colors.red, colors.white, function()
          if ezArm(k) then EZ.airL = nil; return A.airDelete(a.name) end end)
      end
    end
  end
  bottom(t, {
    { "BACK", colors.gray, nil, function() EZ.scr = nil end },
    { "ADD A FILE", colors.blue, nil, function() return "DRAG A SABLE .JSON FILE ONTO THIS SCREEN" end },
  })
end
local function scrPick(t, title, back, hello)
  local FR = A.FR or {}
  local l = aptList()
  local here = hereApt()
  local list = {}
  for _, a in ipairs(l) do if a.apt ~= here then list[#list + 1] = a end end
  local per, all = 4, #list; if here and all > 0 then table.insert(list, 1, l[1]) end      -- (where it stands comes first: a round trip)
  hello = #list <= per and hello or nil
  tx(t, 2, 3, hello or #list > per and title:gsub("?", "") or title, hello and colors.lime or colors.cyan, colors.black)
  list = EZ.find(t, "pick", list, function(a) return a.apt end); pager(t, #list, per)
  for i = 1, per do
    local a = list[EZ.pg * per + i]
    local y = 3 + i * 3 - 1
    if a then
      local at = a.apt == here; local sel = aptOf(PLAN.dest) == a.apt and (not at or EZ.round == PLAN.dest)
      btn(t, 2, y, 19, y + 1, "", sel and colors.green or colors.gray, colors.white, function() ezGo(a.apt) end); EZ.hits[#EZ.hits][6] = "FLY TO " .. a.apt
      tx(t, 3, y, a.apt, colors.white, sel and colors.green or colors.gray)
      local bad = aptBad(a.apt); local km = at and "here" or kmTxt(a.d); tx(t, 19 - #km, y, km, sel and colors.white or colors.lightGray)
      tx(t, 3, y + 1, bad or at and "round trip" or EZ.way(a.apt, a.d), bad and (sel and colors.orange or colors.red) or sel and colors.white or colors.lightGray)
      btn(t, 21, y, 25, y + 1, "RWY", colors.blue, colors.white, function() EZ.rwA = a.apt; EZ.rwP = EZ.pg; EZ.pg = 0; EZ.scr = "pickrw" end); EZ.hits[#EZ.hits][6] = "RWY " .. a.apt
    end
  end
  -- a circuit: take off, fly round and land on the same runway (the first flight of a new aircraft, or for practice)
  if all == 0 then
    if here then
      tx(t, 2, 6, FR.first and "FIRST FLIGHT" or "Only this airport saved.", FR.first and colors.lime or colors.lightGray, colors.black)
      tx(t, 2, 7, "Take off, fly round and", colors.lightGray); tx(t, 2, 8, "land here again:", colors.lightGray)
      btn(t, 2, 10, 25, 11, "ROUND TRIP FROM HERE", colors.green, colors.white, function() ezGo(here) end)
      if not select(2, EZ.hereRw(here)) then tx(t, 2, 13, "Then turn it along the", colors.orange, colors.black); tx(t, 2, 14, "runway.", colors.orange) end
    else
      tx(t, 2, 6, "No airports yet.", colors.lightGray, colors.black); tx(t, 2, 7, "Save the runway you", colors.lightGray); tx(t, 2, 8, "are standing on:", colors.lightGray)
      btn(t, 2, 10, 25, 11, "SAVE RUNWAY", colors.green, colors.white, function() openRwyForm(nil) end)
      if A.FR.vt then btn(t, 2, 13, 25, 14, "SAVE LANDING PAD", colors.green, colors.white, function() EZ.vp = {}; EZ.scr = "vpad" end) end
    end
  end
  local b = {}
  if back then b[#b + 1] = { "BACK", colors.gray, nil, function() EZ.scr = nil end } end
  if S.onGround then b[#b + 1] = { "MORE", colors.gray, nil, function() EZ.scr = "more" end } end
  local L = A.FR.legs()
  if S.onGround and M.phase == "PARKED" and L[1] and here == aptOf(PLAN.dest) then b[#b + 1] = { "GO ON TO " .. L[1], colors.green, nil, function() EZ.scr = nil; A.FR.last = nil; return A.FR.legNext() end } end
  if all > 0 and M.phase == "PARKED" and not A.rwyUnder(40, 400) and not here then b[#b + 1] = A.FR.vt and { "+ PAD HERE", colors.blue, nil, function() EZ.vp = {}; EZ.scr = "vpad" end } or { "+ RUNWAY HERE", colors.blue, nil, function() openRwyForm(nil) end } end
  if S.onGround and M.phase == "PARKED" and #b < 4 and not back then b[#b + 1] = EZ.mnBtn() end
  if M.phase == "PARKED" or M.phase == "AIR" then b[#b + 1] = { "ANY PLACE", colors.blue, nil, EZ.goFree }; EZ.anyP = nil end
  if not S.onGround then b[#b + 1] = { ezArmed("near") and "TAP AGAIN" or "LAND NEAREST", ezArmed("near") and colors.orange or colors.blue, nil, ezNearest } end
  if #b > 0 then bottom(t, b) end
end

-- DIVERT TO? / DESTINATION? > RWY: the runways of one airport, to land on this one and no other. (A tap on the airport itself takes the best one)
-- Always in the same order: sorted by the way there, the rows would change places under the finger
function EZ.scrPickRw(t)
  local apt = EZ.rwA; local l = apt and rwysOf(apt) or {}; if #l == 0 then EZ.scr = "pick"; EZ.pg = 0; return end
  local per = 4; tx(t, 2, 3, apt, colors.cyan, colors.black); tx(t, 2, 4, "Land on which runway?", colors.lightGray); pager(t, #l, per); local best = bestRwy(apt)
  for i = 1, per do local id = l[EZ.pg * per + i]; local y = 2 + i * 3
    if id then
      local r = APTS[id]; local why = A.FR.noUse(id); local bad = why and (EZ.rwBad(id) or "cannot land"); local on = PLAN.dest == id; local bg = on and colors.green or colors.gray
      btn(t, 2, y, 25, y + 1, "", bg, colors.white, function()
        if why then local e = A.FR.ask("land" .. id, why); if e then return e end end
        if on and not M.hold and M.lat ~= "HDG" then return "THAT IS WHERE IT LANDS NOW" end
        if not S.onGround and M.phase == "AIR" and M.lat == "LNAV" and not M.hold and PLAN.dest and aptOf(PLAN.dest) == apt and not A.FR.late() then      -- the same place, another runway: the trip stays as it is
          F.cmd("dest " .. id); if PLAN.dest ~= id then return tostring(M.msg) end
          EZ.tripLen = nil; EZ.scr = nil; return "IT WILL LAND ON RUNWAY " .. rwyNm(id) end
        ezGo(apt, nil, id); if PLAN.dest == id and not S.onGround then ezToast("NOW FLYING TO " .. apt .. ", RUNWAY " .. rwyNm(id)) end end)
      EZ.hits[#EZ.hits][6] = "RUNWAY " .. rwyNm(id)
      tx(t, 3, y, EZ.rn(id), colors.white, bg); local m = on and "CHOSEN" or id == best and not bad and "BEST" or ""; tx(t, 25 - #m, y, m, on and colors.white or colors.lime, bg)
      local d = EZDIR[floor(((r.crs or 0) % 360 + 22.5) / 45) % 8 + 1]; local fg = bad and (on and colors.orange or colors.red) or on and colors.white or colors.lightGray
      tx(t, 3, y + 1, bad or (S.onGround and "" or mins(A.FR.wayTo(id)) .. ", ") .. (r.pad and "straight down" or "flying " .. d), fg, bg)
      if r.len then local n = r.len .. "m"; tx(t, 25 - #n, y + 1, n, fg, bg) end
    end
  end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "pick"; EZ.pg = EZ.rwP or 0 end }, { "BEST ONE", colors.blue, nil, function() ezGo(apt) end } })
end

-- what the self-test found wrong, worst first: s = words for the line, l = words for the list
local function checkList()
  local FR = A.FR or {}; local st, L, n = FR.st or {}, {}, 0
  for _, p in ipairs(st.bad or {}) do if p.kind == "bearing" then n = n + 1 end end
  if n > 0 then L[1] = { s = n .. (n > 1 and " CONTROLS MISSING" or " CONTROL MISSING") } end
  for _, p in ipairs(st.bad or {}) do if p.kind ~= "bearing" then L[#L + 1] = { s = p.id .. " MISSING" } end end
  for _, i in ipairs(FR.stFuel and FR.stFuel() or {}) do L[#L + 1] = { s = "ENGINE " .. i .. " NO FUEL", fuel = true } end
  return L
end
local function scrCheck(t)
  local l, fuel, part = {}, false, false
  for _, p in ipairs(A.FR.st.bad) do l[#l + 1] = p.id .. " MISSING"; part = true end
  for _, q in ipairs(checkList()) do if q.fuel then l[#l + 1] = q.s; fuel = true end end
  if not S.onGround or #l == 0 then EZ.scr = nil; ezToast("ALL OF THAT IS FINE AGAIN") return end
  tx(t, 2, 3, "NOT RIGHT", colors.cyan, colors.black)
  local per = 6
  pager(t, #l, per)
  for i = 1, per do local s = l[EZ.pg * per + i]; if s then tx(t, 2, 4 + i, "! " .. s, colors.red, colors.black) end end
  if part then
    tx(t, 2, 12, "Build it back, or hold", colors.lightGray, colors.black); tx(t, 2, 13, "Ctrl+T, then type: setup", colors.lightGray)
  end
  if fuel then tx(t, 2, 14, "Fill up that engine.", colors.lightGray, colors.black) end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil end } })
end

function EZ.hillPage(s) EZ.hq = { hill = true, id = PLAN.dest, trip = true, x = "", y = "", z = "", focus = "x" }; EZ.padOff = true; EZ.scr = "hill"; return s end
-- the last takeoff was stopped, or the last flight ended with a dead engine: it said SYSTEMS OK and offered TAKE OFF again
function EZ.lastBad()
  local H = A.FR.hist or {}
  for i = #H, 1, -1 do local h = H[i]; if h.t < (EZ.tStart or 0) then return end
    if h.w:find("^TAKEOFF REJECTED:") then return "! LAST TAKEOFF STOPPED" elseif h.w:find("AN ENGINE STOPPED IN FL", 1, true) then return "! ENGINE HAD STOPPED" end end
end
local function scrReady(t)
  local apt = aptOf(PLAN.dest)
  local rw = APTS[PLAN.dest]
  local rem, lx, lz = 0, S.x, S.z
  local pts = {}
  for _, w in ipairs(PLAN.wps) do pts[#pts + 1] = w end
  for _, w in ipairs(approachItems(PLAN)) do pts[#pts + 1] = w end
  for _, w in ipairs(pts) do rem = rem + sqrt((w.x - lx) ^ 2 + (w.z - lz) ^ 2); lx, lz = w.x, w.z end
  local lg = A.FR.lg; local run = lg and lg.left; local hillBad = rw and not A.FR.unk(PLAN.dest) and A.APP(rw).obsBad and not A.APP(rw).nfBad and not (A.FR.hmOpp and A.FR.hmOppD == PLAN.dest and APTS[A.FR.hmOpp]); local znBad = rw and A.FR.nfBad(PLAN.dest)
  EZ.keepW = nil; local W = EZ.lst(); local cT = A.FR.circT(PLAN.wps)
  tx(t, 2, 3, run and "NEXT LANDING" or apt and EZ.round == PLAN.dest and "ROUND TRIP, BACK TO" or "READY TO FLY TO", colors.lightGray, colors.black)
  tx(t, 2, 5, " " .. (apt or tostring(W.name)) .. " ", colors.black, colors.cyan)
  if W then tx(t, 2, 6, EZ.patTx(W):sub(1, 24), colors.white, colors.black); tx(t, 25, 6, "\16", colors.cyan); EZ.hits[#EZ.hits + 1] = { 2, 6, 25, 6, function() if W.hold then EZ.scr = "circ"; EZ.circ = W.id else EZ.scr = "stop"; EZ.stop = W.id end end, "PATTERN" } end
  if EZ.thenTo(24) then tx(t, 2, 6, EZ.thenTo(24), colors.lightGray, colors.black) end
  if lg and lg.sink then local v = lg.sink
    tx(t, 2, 4, (lg.from .. ": " .. ((v < 1 and "very soft") or (v < 2 and "soft") or (v < 3 and "firm") or "hard") .. fmt(" (%.1f)", v)):sub(1, 24), v < 3 and colors.lime or colors.orange, colors.black) end
  tx(t, 2, 7, kmTxt(rem) .. "  \7  about " .. mins(rem, PLAN.wps), colors.white, colors.black)
  if W then tx(t, 2, 9, "\4 Runway: pick it later", colors.lightGray); tx(t, 25, 9, "\16", colors.cyan); EZ.hits[#EZ.hits + 1] = { 2, 9, 25, 9, function() EZ.keepW = true; EZ.scr = "pick"; EZ.pg = 0; return "LANDS THERE AFTER " .. tostring(W.name) end, "PICK RUNWAY" } else tx(t, 2, 9, "\4 Lands on " .. EZ.rn(PLAN.dest, true), colors.lightGray); EZ.toLand(t, 9) end
  EZ.crzRow(t, 10, max(PLAN.crz or CFG.crzAlt, A.FR and A.FR.terrFloor and A.FR.terrFloor() or -1e9))
  local nw = #PLAN.wps - (W and 1 or 0); if nw > 0 then tx(t, 2, 11, "\4 " .. nw .. (nw == 1 and " wpt" or " wpts") .. " on the way", colors.lightGray) end
  local fuelShort
  do    -- how far the fuel goes, from what the last flight burnt
    local FR = A.FR or {}; local tot, burn = FR.fuelAll and FR.fuelAll(), FR.fuelB and FR.fuelB()
    if tot and burn and burn > 0 then
      local r = tot / burn * (CFG.Vcrz or 85) * 0.9
      if r < 1.3 * (rem + cT * (CFG.Vcrz or 85)) then fuelShort = true; tx(t, 2, 12, ("! Fuel for " .. kmTxt(r) .. " only"):sub(1, 24), colors.orange, colors.black) end
    end
  end
  -- standing on a runway? If not, TAKE OFF rolls straight ahead across whatever is there
  local onRwy, _, room = A.rwyUnder(15, 30)
  for _, r in pairs(APTS) do if not r.len and dist(r.x, r.z) < 300 then onRwy = true end end      -- (length not known: cannot tell)
  local up = A.FR.vt and A.FR.vt.mode() == "up"; if up then onRwy, room = true, nil end      -- (straight up: no runway needed)
  if A.FR.vt then tx(t, 2, 8, up and "\4 Takes off straight up" or "\4 Takes off on the runway", colors.white, colors.black); tx(t, 25, 8, "\16", colors.cyan); EZ.hits[#EZ.hits + 1] = { 2, 8, 25, 8, function() EZ.scr = "vto" end, "TAKEOFF WAY" } end
  if F.FUEL.hydOk then
    -- one line says how the plane is: OK only when nothing at all speaks against going. ALL = every part was compared with the last good landing
    local FR = A.FR or {}; local st = FR.st or {}
    local L, sub = checkList(), nil; local bad = EZ.lastBad()
    local function row(s, c, fn) tx(t, 2, 13, s, c); if fn then tx(t, 25, 13, "\16", colors.cyan); EZ.hits[#EZ.hits + 1] = { 2, 13, 25, 13, fn, "CHECKLIST" } end end
    if L[1] then row("! " .. L[1].s .. (#L > 1 and " +" .. #L - 1 or ""), colors.red, function() EZ.scr = "check"; EZ.pg = 0 end)
    elseif st.chg then row("! PLANE WAS CHANGED", colors.orange, function()
      EZ.go("auto"); local k = st.kg or {}
      return st.chg == "WEIGHT" and k[1] and k[2] and fmt("WEIGHT WAS %d, NOW %d: DO A CONTROLS CHECK", round(k[1]), round(k[2]))
        or st.noSurf and "THE CONTROLS ARE NOT WHERE THEY WERE: RUN SETUP" or "PARTS WERE CHANGED: DO A CONTROLS CHECK" end)
    elseif znBad then sub = "change it or the trip"; row("! NO-FLY ZONE " .. znBad, colors.red, function() EZ.scr = "zones"; EZ.pg = 0; EZ.zf = nil end)
    elseif hillBad then sub = "other side, or CHANGE"; row("! HILL THERE TOO HIGH", colors.red, function() return EZ.hillPage() end)
    elseif FR.hmOpp and FR.hmOppD == PLAN.dest and APTS[FR.hmOpp] then local o = FR.hmOpp; sub = ("tap: land on " .. rwyNm(o)):sub(1, 22)      -- (the map shows that the other end is free)
      row(#(A.FR.nfA or {}) > 0 and "! NO WAY: PEAKS, ZONES" or "! PEAKS IN THE WAY", colors.red, function() local e = easyEdit(function(P2) P2.dest = o end); if type(e) == "string" then return e end; EZ.arm = nil; return "NOW LANDING ON RUNWAY " .. rwyNm(o) .. " OF " .. aptOf(o) end); local h = EZ.hits[#EZ.hits]; h[4] = 14; h[6] = "OTHER END"
    elseif bad then row(bad, colors.orange, function() EZ.go("msgs"); EZ.pg = 0 end); sub = "why: tap here"
    elseif not onRwy then local at = hereApt() and not EZ.draft; sub = at and "taxi onto it, line up" or "tap here to save it"
      row("! NOT ON A RUNWAY", colors.orange, function() if at then EZ.go("drive") else openRwyForm(nil) end end)
    elseif room and FR.toPick and not FR.toPick(room) then sub = fmt("%d m left, needs %d", round(room), A.toNeedMin())
      row("! RUNWAY TOO SHORT", colors.orange, function() EZ.go("drive"); return "TURN ROUND, OR TAXI BACK FOR MORE RUNWAY" end)
    elseif fuelShort then row("! FUEL MAY NOT REACH", colors.orange); sub = "fill the tanks first"
    elseif FR.terr and not FR.terr.kind then row("How high is the land?", colors.orange)
    elseif st.s == "CHECKING" then row("CHECKING ...", colors.lightGray)
    else row(st.all and "\7 ALL SYSTEMS OK" or "\7 SYSTEMS OK", colors.lime) end
    if sub and not (lg and lg.why) and FR.terr.kind then tx(t, 4, 14, sub, colors.lightGray, colors.black); onRwy = onRwy and 0 end      -- (0: the line for the thrust is taken)
  else tx(t, 2, 13, CFG.steam and "! NO STEAM POWER" or "! NO CONTROL POWER", colors.red); tx(t, 2, 14, "  controls won't move", colors.red) end
  if F.FUEL.hydOk and A.FR and A.FR.terr and not A.FR.terr.kind then      -- (row 16 is the message line: it would cover the answers)
    tx(t, 2, 14, "Not sure? Tap HILLS.", colors.white, colors.black)
    btn(t, 23, 15, 25, 15, "Y=?", colors.orange, colors.black, function() EZ.scr = "tline"; EZ.dl = nil end); EZ.hits[#EZ.hits][6] = "TERRAIN LINE"      -- the exact number
    for i, k in ipairs({ "flat", "hills", "mountains" }) do
      local x = ({ 2, 7, 13 })[i]; btn(t, x, 15, x + #k - 1, 15, LAND[k], colors.orange, colors.black, function() F.cmd("land " .. k); return i == 1 and "FLAT: NO HILLS EXPECTED. CHANGE: PERF > VERTICAL" or tostring(M.msg) end)
    end
  end
  if F.FUEL.hydOk and onRwy and onRwy ~= 0 and room and not run and not (lg and lg.why) and A.FR.set.toThr == "flex" and A.FR.terr and A.FR.terr.kind then      -- how much thrust it will take off with
    local x = A.FR.toFlex((A.rwyUnder(15, 30)), room); tx(t, 2, 14, x and "Thrust: FLEX " .. A.FR.toPct(x) .. " %" or "Thrust: full this time", colors.lightGray, colors.black)
  end
  if run then      -- it goes by itself: how long still, and the three things to do about it
    tx(t, 2, 14, lg.new and "It is still rolling" or lg.soon and lg.left <= 10 and "Takes off after checking" or "TAKES OFF IN " .. math.ceil(lg.left) .. " s", colors.orange, colors.black)
    bar(t, 2, 15, 24, lg.left / 30, colors.orange, colors.gray)
    bottom(t, {
      { "DON'T GO", colors.red, nil, function() A.FR.leg("stop"); return "IT STAYS HERE UNTIL YOU TAP TAKE OFF" end },
      { "WAIT 1 MIN MORE", colors.blue, nil, function() A.FR.leg("wait"); return "IT WAITS ONE MINUTE LONGER" end },
      { ezArmed("gon") and "TAP AGAIN" or "GO NOW", ezArmed("gon") and colors.orange or colors.green, ezArmed("gon") and colors.black or colors.white,
        function() if ezArm("gon") then local e = A.FR.legGo(); return e and "NOT YET: " .. e end end } })
    return
  end
  if lg and lg.why and F.FUEL.hydOk and A.FR.terr and A.FR.terr.kind then
    for i, q in ipairs(EZ.wrap("Waits: " .. lg.why, 24)) do if i < 3 then tx(t, 2, 13 + i, q, colors.orange, colors.black) end end
  end
  bottom(t, {
    { "CHANGE", colors.gray, nil, function() EZ.scr = "pick" end },
    { "MORE", colors.gray, nil, function() EZ.scr = "more" end },
    EZ.mnBtn(),
    { ezArmed("to") and (EZ.any and "GO ANYWAY" or "TAP AGAIN") or "\16 TAKE OFF", ezArmed("to") and colors.orange or colors.green, ezArmed("to") and colors.black or colors.white,
      function()
        if not F.FUEL.hydOk and not A.FR.ov("hyd") then ezToast(CFG.steam and "NO STEAM POWER: LIGHT THE BOILER, FILL IN WATER" or "NO CONTROL POWER: THE CONTROLS CANNOT MOVE"); return end
        if A.FR and A.FR.terr and not A.FR.terr.kind then return "FIRST SAY HOW HIGH THE LAND IS. NOT SURE: HILLS" end
        if A.FR.unk(PLAN.dest) and A.FR.unkOk ~= PLAN.dest then return EZ.hillPage("ONE QUESTION ABOUT THE LANDING") end
        if hillBad and A.FR.hmId and not (rw.tops and #rw.tops > 0) then A.FR.hmPre(); if A.FR.hmOpp then return "PEAKS IN THE WAY: BETTER " .. A.FR.hmOpp end end      -- (the map knows the hill, and that the other end is free)
        if hillBad then return EZ.hillPage("HILL TOO HIGH: OTHER SIDE, OR BACK AND CHANGE") end
        if ezArm("to") then
          EZ.tripLen = nil; EZ.any = nil; F.cmd("auto")
          local m = tostring(M.msg)
          if M.phase == "TAKEOFF" or M.phase == "VERT" then return end
          if m:find("AGAIN = GO", 1, true) or m:find("RWY SHORT") or m:find("^NO TAKEOFF THIS") or m:find("^HILL AHEAD") then ezArm("to"); EZ.any = true end      -- a warning, not a refusal: the button says so
          if m:find("^NO WAY TO") or m:find("^CIRCLE ROUND") then return m end
          if m:find("AGAIN = GO)", 1, true) and m:find(", BETTER ") then return "PEAKS IN THE WAY: BETTER " .. m:match(", BETTER (%S+)") .. ". AGAIN = GO" end
          if m:find("AGAIN = GO)", 1, true) and m:find("MSA %d") then return "MSA " .. m:match("MSA (%d+)") .. " IS TOO HIGH FOR THIS AIR. AGAIN = GO" end
          if m:find("AGAIN = GO)", 1, true) then return "TOO HIGH FOR THIS AIR. TAKE OFF AGAIN = GO" end
          if m:find("^NO TAKEOFF THIS WAY") then return "RULE: NO TAKE-OFF THIS WAY. TAKE OFF AGAIN = GO" end
          if m:find("^HILL AHEAD") then return "HILL AHEAD TOO HIGH. TAKE OFF AGAIN = GO ANYWAY" end
          if not m:find("RWY SHORT") then return m else return ("RUNWAY TOO SHORT: %s m, NEEDS %s"):format(m:match("(%d+)<(%d+)")) end
          return
        end
        EZ.any = nil
        if not onRwy then return "NOT ON A RUNWAY: ROLLS STRAIGHT AHEAD - TAP AGAIN" end
      end },
  })
end

local function scrCard(t)
  local L = A.FR.last
  local fld = L.dest == "FIELD"      -- it came down on open ground because the fuel ended
  tx(t, 2, 3, fld and "LANDED IN A FIELD" or ("WELCOME TO " .. aptOf(L.dest) .. "!"):sub(1, 24), fld and colors.orange or colors.lime, colors.black)
  local function row(y, a, b, c) tx(t, 2, y, a, colors.lightGray, colors.black); tx(t, 10, y, b, c or colors.white, colors.black) end
  local v = L.sink or 0
  row(5, "Landing", ((v < 1 and "very soft") or (v < 2 and "soft") or (v < 3 and "firm") or "hard") .. fmt(", %.1f", v), v < 3 and colors.lime or colors.orange)
  row(6, "Centre", fmt("%.1f m off", L.side or 0))
  row(7, "Trip", kmTxt(L.d or 0) .. fmt(", %d min", max(1, round((not A.FR.set.gt and L.rt or L.t or 0) / 60))))
  if L.fuel then row(8, "Fuel", fmt("%.1f buckets used", L.fuel / 1000)) end
  local _, _, rem = A.rwyUnder(20, 30)
  if type(rem) == "number" then
    local ok = rem >= A.toNeedMin()
    tx(t, 2, 10, fmt("%d m of runway ahead:", round(rem)), colors.lightGray, colors.black)
    tx(t, 2, 11, ok and "OK to take off again" or "turn the plane round", ok and colors.lime or colors.orange)
    if not ok then tx(t, 2, 12, "before you take off", colors.orange) end
  elseif fld then
    tx(t, 2, 10, "The fuel was too low.", colors.lightGray, colors.black); tx(t, 2, 11, "Fill the tanks, then tap", colors.white, colors.black)
    tx(t, 2, 12, "WHERE NEXT?", colors.white, colors.black)
  end
  local b = { { "WHERE NEXT?", colors.green, nil, function() A.FR.last = nil end } }
  if type(rem) == "number" and rem < A.toNeedMin() then b[#b + 1] = { "TAXI", colors.gray, nil, function() EZ.go("drive") end } end
  if not fld and L.from and L.from ~= aptOf(L.dest) and bestRwy(L.from) then b[#b + 1] = { "BACK TO " .. L.from, colors.blue, nil, function() A.FR.last = nil; ezGo(L.from) end } end
  bottom(t, b)
end
function EZ.fuelTx(m, left, low)      -- left = minutes still in the tanks after the landing; low = the computer warns (full thrust in the climb alone is no reason)
  if not left or m > 999 or left < 0 and not low then return fmt("fuel for %d min", m) end
  return (left < 0) and fmt("fuel %d min, needs %d", m, m - left) or fmt((m > 99) and "fuel %d min, %d spare" or "fuel %d min, %d to spare", m, left)
end
local function scrFly(t)
  local st, col = flyStatus()
  tx(t, 2, 3, st:sub(1, 24), col, colors.black)
  local FR = A.FR or {}
  if M.phase == "AIR" and M.lat == "LNAV" and FR.legs()[1] and #st + 3 + #FR.legs()[1] <= 24 then tx(t, 3 + #st, 3, "\26 " .. FR.legs()[1], colors.lightGray) end
  local al, alc = flyAlert(); if al then tx(t, 2, 4, al:sub(1, 25), alc or colors.red, colors.black) end
  local rem = not FR.em and routeRemaining() or nil
  if rem then EZ.tripLen = max(EZ.tripLen or 0, rem) end
  local tot = max(EZ.tripLen or 1, 1)
  if rem and PLAN.dest then
    bar(t, 2, 5, 24, 1 - rem / tot, colors.cyan, colors.gray)
    tx(t, 2, 6, kmTxt(rem) .. " to go  \7  " .. (M.hold and "-" or mins(rem, F.ROUTE())), colors.white, colors.black)
    local U = FR.fuel or {}
    if U.endur and U.endur < 36000 then tx(t, 2, 7, EZ.fuelTx(floor(FR.rt(U.endur) / 60), not M.hold and floor(FR.rt(U.endur - A.FR.timeTo(rem)) / 60), U.said or U.low), (U.said or U.low) and colors.orange or colors.lightGray, colors.black) end
    if not al and M.phase == "AIR" and M.lat == "LNAV" and not M.hold then
      local Rt, li = F.ROUTE(); local cur = Rt and Rt[li]; local nx
      if M.vert == "VNAV" and S.vs > 3 and NAV.hTgt then nx = "climb to " .. hgt(NAV.hTgt)
      elseif cur and cur.kind == "avd" then nx = "going round a hill"
      elseif cur and cur.kind == "wp" and NAV.wpDist then nx = "next: " .. tostring(cur.name):sub(1, 9) .. ", " .. fmt("%d min", max(1, round(FR.rt(NAV.wpDist / max(S.gs, 5)) / 60)))
      elseif cur and cur.kind == "ma" then nx = "missed approach"      -- (it said "descending" while the engines caught it after an abort)
      elseif M.vert == "VNAV" and S.vs < -3 then nx = "descending"
      elseif M.vert == "VNAV" and NAV.todDist and NAV.hTgt and cur and cur.kind ~= "ma" then      -- where the way down begins; as low as the approach already: at its final
        local d = rem - ((NAV.hTgt > (NAV.fafAlt or 0) + 10) and NAV.todDist or A.APP(APTS[PLAN.dest]).fafDist)
        if d > 0 then nx = (d < 60 * S.gs) and "top of descent now" or fmt("descent in %d min", max(1, round(FR.rt(d / max(S.gs, 5)) / 60))) end
      end
      if nx then tx(t, 2, 4, nx:sub(1, 24), colors.lightGray, colors.black) end
    end
  end
  -- the trip waits while the plane holds a heading set by hand: say how to go on
  if M.ap and M.phase == "AIR" and M.lat == "HDG" and not FR.em and (PLAN.dest or #PLAN.wps > 0) then
    tx(t, 2, 5, ("F-PLN " .. (PLAN.dest and aptOf(PLAN.dest) .. " " or "") .. "is waiting:"):sub(1, 25), colors.lightGray, colors.black)
    tx(t, 2, 6, "tap AUTO at HDG", colors.lightGray)
  elseif M.ap and M.phase == "AIR" and not FR.em and not PLAN.dest then
    local L, W, U = FR.arCur(), EZ.lst(), FR.fuel or {}; local c = W and colors.lightGray or colors.orange
    if L then bar(t, 2, 5, 24, (L.ar - 1) / max(L.arN, 1), colors.cyan, colors.gray); local a = FR.arLeft and FR.arLeft(); tx(t, 2, 6, a and fmt("%d min left in the area", max(1, round(a / 60))) or "over the area", colors.white, colors.black)
    elseif W and not M.hold and rem then tx(t, 2, 5, kmTxt(rem) .. " to go", colors.white, colors.black); tx(t, 2, 6, (EZ.patTx(W) or ""):sub(1, 24), c)
    else tx(t, 2, 5, W and "Ready to land? DIVERT" or "No destination chosen:", c, colors.black); tx(t, 2, 6, W and "chooses the runway." or "tap DIVERT", c) end
    if U.endur and U.endur < 36000 then tx(t, 2, 7, EZ.fuelTx(floor(FR.rt(U.endur) / 60)), U.low and colors.orange or colors.lightGray, colors.black) end
  end
  local panel = M.ap and M.phase == "AIR" and not M.hold and not FR.em
  if panel then apPanel(t) else
  tx(t, 2, 8, "ALT", colors.lightGray, colors.black)
  tx(t, 9, 8, hgt(S.y), colors.white)
  local trend = (S.vs > 1.5) and "\24 climbing" or ((S.vs < -1.5) and "\25 descending" or "  level")
  tx(t, 15, 8, trend, colors.lightGray)
  tx(t, 2, 9, "SPEED", colors.lightGray)
  tx(t, 9, 9, fmt("%4d", round(S.V)), colors.white); tx(t, 15, 9, "m/s", colors.lightGray)
  local v0 = CFG.Vapp * 0.6; bar(t, 2, 10, 24, (S.V - v0) / max((CFG.Vmo or 130) - v0, 1), (S.V < CFG.Vapp * 0.88) and colors.red or colors.lime, colors.gray)
  tx(t, 2, 11, round(S.ra or 0) .. " m radio altitude", colors.lightGray, colors.black)
  local nxt
  if FR.em then nxt = "Too little engine power"
  elseif M.phase == "APPROACH" or M.phase == "FLARE" then nxt = "Autoland active"
  elseif M.hold then nxt = M.holdExit and "Exits after this lap" or FR.holdLast() and "Circles until you choose" or "EXIT HOLD = fly on"
  elseif not M.ap then nxt = nil
  elseif PLAN.dest then nxt = "Then lands on " .. EZ.rn(PLAN.dest, true) end
  if nxt then tx(t, 2, 12, nxt:sub(1, 24), colors.lightGray, colors.black) end
  if M.hold and M.ap and not FR.em then btn(t, 2, 14, 25, 14, "HOLD PATTERN", colors.blue, colors.white, function() EZ.scr = "circ"; EZ.circ = nil end) end
  end
  if not M.ap then
    if FR.mlOn() then return EZ.scrHand(t) end
    tx(t, 2, 12, "W / S", colors.orange, colors.black); tx(t, 8, 12, "nose down / up", colors.white)
    tx(t, 2, 13, "A / D", colors.orange); tx(t, 8, 13, "bank left / right", colors.white)
    if M.athr == "SPD" then tx(t, 2, 15, "Autothrust holds speed.", colors.lightGray) end
    bottom(t, { EZ.mnBtn() })
    return
  end
  if M.phase == "APPROACH" or M.phase == "FLARE" then
    bottom(t, { { ezArmed("ga") and "TAP AGAIN" or "GO AROUND", ezArmed("ga") and colors.orange or colors.brown, nil,
      function() if ezArm("ga") then F.cmd("ga"); ezToast("MISSED APPROACH - WILL TRY AGAIN") end end } })
    return
  end
  if M.phase == "TAKEOFF" then return end
  if FR.em then bottom(t, { EZ.mnBtn() }); return end
  local U = FR.fuel or {}
  bottom(t, {
    (M.hold and M.holdExit) and { "KEEP HOLDING", colors.purple, colors.black, function() F.cmd("hold resume"); ezToast("HOLDING ON - TAP EXIT HOLD TO LEAVE") end }
      or (M.hold and FR.holdLast()) and { "NEXT PLACE", colors.green, nil, EZ.goFree }
      or FR.arCur() and { ezArmed("ars") and "TAP AGAIN" or "STOP AREA", ezArmed("ars") and colors.orange or colors.purple, colors.black, function() if not ezArm("ars") then return "LEAVES THE LANES THAT ARE NOT FLOWN YET. TAP AGAIN" end; F.cmd("hold exit"); return tostring(M.msg) end }
      or M.hold and { "EXIT HOLD", colors.green, nil, function() F.cmd("hold exit"); ezToast("FLYING ON AFTER THIS LAP - UP TO 3 MIN") end }
      or holdAhead() and { "EXIT HOLD", colors.green, nil, function() F.cmd("hold exit"); ezToast("HOLD CANCELLED - FLYING ON") end }
      or { "HOLD HERE", colors.purple, colors.black, function()
          if A.FR.vt then EZ.scr = "vhold"; return end
          F.cmd("hold here ask")
          ezToast((M.msg == "HOLD HERE") and "HOLDING JUST AHEAD - TAP EXIT HOLD TO LEAVE" or tostring(M.msg))
        end },
    { "DIVERT", colors.blue, nil, function() EZ.scr = "pick" end },
    { ezArmed("near") and "TAP AGAIN" or "LAND NEAREST", ezArmed("near") and colors.orange or (U.low or U.said or (FR.deadN or 0) > 0) and colors.green or colors.blue, nil, ezNearest },      -- (green = the thing to do now)
    EZ.mnBtn(),
  })
end

local function scrMore(t)
  tx(t, 2, 3, "MORE", colors.cyan, colors.black)
  tx(t, 2, 4, EZ.touch and "Name to save (tap it):" or "Name to save (type it):", colors.lightGray)
  fill(t, 2, 5, 25, 5, colors.gray); EZ.hits[#EZ.hits + 1] = { 2, 5, 25, 5, function() EZ.nameOn = true end }
  tx(t, 3, 5, (EZ.name ~= "" and EZ.name or "auto") .. ((floor(ezNow() * 2) % 2 == 0) and "_" or " "), EZ.name ~= "" and colors.white or colors.lightGray, colors.gray)
  local function nm(base) local n = EZ.name; EZ.name = ""; if n == "" then n = genName(base) end; return n end
  btn(t, 2, 7, 12, 8, "SAVE WPT", colors.blue, colors.white, function()
    local n = nm("PT"); WPDB[n] = { x = round(S.x), z = round(S.z) }; A.saveWpdb(); ezToast("SAVED WAYPOINT " .. n) end)
  if S.onGround then
    btn(t, 14, 7, 25, 8, "NEW RUNWAY", colors.blue, colors.white, function()
      local n = EZ.name; EZ.name = ""; openRwyForm(nil); if n ~= "" then EZ.form.name = n:sub(1, 6) end end)
    tx(t, 14, 9, "start + end", colors.lightGray, colors.black)
  end
  local n = #sortedKeys(ROUTES)
  btn(t, 2, 11, 25, 12, "SAVED F-PLANS (" .. n .. ")", n > 0 and colors.blue or colors.gray, colors.white, function() EZ.scr = "trips"; EZ.pg = 0 end)
  btn(t, 2, 14, 12, 14, "LOGBOOK", colors.blue, colors.white, function() EZ.scr = "log"; EZ.pg = 0; EZ.log = nil end)
  btn(t, 14, 14, 25, 14, "MESSAGES", colors.blue, colors.white, function() EZ.go("msgs"); EZ.pg = 0 end)
  local b = { { "BACK", colors.gray, nil, function() EZ.scr = nil end } }
  if S.onGround then b[2] = { "TAXI", colors.blue, nil, function() if M.phase ~= "PARKED" and M.phase ~= "TAXI" and not A.FR.mn then return "ONLY WHEN PARKED" end; EZ.go("drive") end } end
  b[#b + 1] = { "SYSTEMS", colors.blue, nil, function() EZ.go("auto") end }
  b[#b + 1] = { "EXTRAS", colors.blue, nil, function() EZ.scr = "extra" end }
  if A.FR and A.FR.ao and #A.FR.ao.list > 0 then b[#b + 1] = { "ADD-ONS", colors.blue, nil, function() EZ.scr = "ext" end } end
  bottom(t, b)
end
-- the add-ons (radio link, timetable, voice, head-up display): a list, and the page each of them draws itself with these helpers
EZ.kit = { tx = tx, btn = btn, bar = bar, bottom = bottom, fill = fill, arm = ezArm, EZ = EZ }
function EZ.scrExt(t, n)
  local FR = A.FR or {}; local X = FR.ao or { list = {}, mods = {}, bad = {} }
  if n and X.mods[n] then
    local ok, err = pcall(function() X.mods[n].page(t, EZ.kit) end)
    if not ok then fill(t, 1, 3, 26, 15, colors.black); tx(t, 2, 4, "THIS PAGE FAILED", colors.red, colors.black); tx(t, 2, 6, tostring(err):gsub("^.-:%d+: ", ""):sub(1, 24), colors.lightGray, colors.black)
      bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "ext" end } }) end
    return
  end
  tx(t, 2, 3, "ADD-ONS", colors.cyan, colors.black)
  for i, k in ipairs(X.list) do
    local m, y = X.mods[k], 2 + i * 3; local off = (X.bad[k] or 0) >= 5
    btn(t, 2, y, 14, y + 1, m.title or k:upper(), off and colors.red or colors.blue, colors.white, function() if m.page then EZ.scr = "ext:" .. k else return "NOTHING TO SET HERE" end end)
    tx(t, 16, y, off and "FAILED" or tostring(FR.aoCall(k, "status") or ""):sub(1, 11), colors.lightGray, colors.black)
  end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "more" end } })
end
-- the last landings, newest first (/logbook.txt)
function EZ.scrLog(t)
  tx(t, 2, 3, "LOGBOOK", colors.cyan, colors.black)
  if not EZ.log then
    local ok, l = pcall(function() local f = fs.open("/logbook.txt", "r"); local q = textutils.unserialize(f.readAll()); f.close(); return q end)
    EZ.log = ok and type(l) == "table" and l or {}
  end
  local l, per = EZ.log, 4
  pager(t, #l, per)
  for k = 1, per do
    local L = l[#l - EZ.pg * per - k + 1]; local y = 2 + k * 3
    if type(L) == "table" then
      local v = tonumber(L.sink) or 0
      local w = (v < 1 and "very soft") or (v < 2 and "soft") or (v < 3 and "firm") or "hard"
      tx(t, 2, y, ((L.from and L.from ~= aptOf(L.dest)) and (L.from .. "\16") or "") .. tostring(aptOf(L.dest) or "?"), colors.white, colors.black)
      tx(t, 26 - #w, y, w, v < 3 and colors.lime or colors.orange)
      tx(t, 2, y + 1, fmt("%s %dmin, %.1fm off", (kmTxt(tonumber(L.d) or 0):gsub(" ", "")), max(1, round((not A.FR.set.gt and tonumber(L.rt) or tonumber(L.t) or 0) / 60)), tonumber(L.side) or 0):sub(1, 24), colors.lightGray)
    end
  end
  if #l == 0 then tx(t, 2, 5, "No landings yet.", colors.lightGray, colors.black) end
  local st = A.FR and A.FR.stor and A.FR.stor()
  if st then tx(t, 2, 4, st == "save" and "STORAGE FULL: NOT SAVING" or "STORAGE FULL: NOT LOGGED", colors.orange, colors.black) end
  local FR = A.FR; local off = not FR.set.log
  tx(t, 2, st and 16 or 4, off and "Flights aren't recorded" or "Old logs are overwritten", colors.lightGray, colors.black)      -- (line 16 is where messages appear)
  local kb = math.ceil(FR.logSize() / 1000); local ar = ezArmed("lgd")
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "more" end },
    { off and "RECORD OFF" or "RECORD ON", off and colors.gray or colors.green, nil, function() return FR.setLog(off) end },
    kb > 0 and { ar and "TAP AGAIN" or "DELETE " .. kb .. " KB", ar and colors.orange or colors.brown, nil, function() if not ezArm("lgd") then return "DELETE THE RECORDED FLIGHTS? TAP AGAIN" end; return FR.logClear() end } or nil })
end
-- what the computer said, newest first; a computer problem with its full text
function EZ.wrap(s, w)
  local out, line = {}, ""
  for wd in tostring(s):gmatch("%S+") do
    local word = wd
    while #word > w do      -- a file name or the like: broken where the line ends
      local room = w - #line - ((line == "") and 0 or 1); if room < 4 then out[#out + 1] = line; line = ""; room = w end
      line = line .. ((line == "") and "" or " ") .. word:sub(1, room); word = word:sub(room + 1); out[#out + 1] = line; line = ""
    end
    if word == "" then
    elseif line == "" then line = word
    elseif #line + 1 + #word <= w then line = line .. " " .. word
    else out[#out + 1] = line; line = word end
  end
  if line ~= "" then out[#out + 1] = line end
  return out
end
function EZ.scrMsgs(t)
  tx(t, 2, 3, "MESSAGES", colors.cyan, colors.black)
  local H, pages, y = A.FR.hist or {}, { {} }, 4
  for i = #H, 1, -1 do
    local h = H[i]; local L = EZ.wrap(h.raw and "COMPUTER PROBLEM" .. (h.n > 1 and " x" .. min(h.n, 999) or "") .. ": " .. h.raw or h.w, 19)
    if y + #L > 16 and y > 4 then pages[#pages + 1] = {}; y = 4 end
    pages[#pages][#pages[#pages] + 1] = { h = h, L = L, y = y }; y = y + #L
  end
  pager(t, #pages, 1)
  for _, q in ipairs(pages[EZ.pg + 1] or {}) do
    local a = max(0, ezNow() - q.h.t)
    tx(t, 2, q.y, (a < 60 and fmt("%ds", floor(a))) or (a < 3600 and fmt("%dm", floor(a / 60))) or fmt("%dh", min(floor(a / 3600), 99)), colors.lightGray, colors.black)
    for k, s in ipairs(q.L) do if q.y + k - 1 <= 15 then tx(t, 7, q.y + k - 1, s, (q.h.raw and colors.orange) or (q.h.lv == 3 and colors.red) or (q.h.lv == 2 and colors.orange) or colors.lightBlue) end end
  end
  if #H == 0 then tx(t, 2, 5, "Nothing was said yet.", colors.lightGray, colors.black) end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = EZ.bk end } })
end
-- the ? at the top left: what this page is for, and what the words of the pilots mean
EZ.HELP = {
  fly0 = "Tap where you want to go, then TAKE OFF twice. It takes off, flies and lands by itself. Nothing in the list? Stand on a runway and save it: AIRPORTS, + NEW RUNWAY.",
  fly1 = "It flies by itself. DIVERT: another airport. LAND NEAREST: the runway it can be on soonest. HOLD HERE: circles and waits. - and + change speed, heading or altitude, AUTO gives it back.",
  map = "Tap an airport, then FLY HERE. Tap an empty place to fly over it on the way. + and - zoom, ALL shows the whole trip. ZONES: places it must not fly over.",
  route = "The trip from top to bottom. Tap a waypoint to edit it, the arrows move it, X removes it. Tap LAND to choose the runway.",
  places = "All saved runways. Tap one to fly there. SEARCH finds a name. Green length: long enough. Red: this plane cannot land there. + NEW RUNWAY saves the one you stand on.",
  perf = "Nothing here has to be set. Light blue: the computer decides. Yellow with a dot: your own number. Tap the number and it is automatic again.",
  plane = "What this plane needs and what it has learned about itself. Only to look at.",
  more = "Saved plans, logbook, messages. TAXI rolls slowly on the ground, SYSTEMS checks the plane. Type a name first if you want your own.",
  rwy = "Stand at the start of the runway and look along it: only set the length. Or tap HERE at both ends. Then SAVE.",
  auto = "Sound, flaps and the test of the controls. After a rebuild do CONTROLS CHECK once: it needs 600 m of free ground ahead.",
  ctl = "Moves the controls while you look from outside. If one goes the wrong way, tap TURN ROUND beside it. Auto-fix ON: the computer swaps a reversed control by itself, also in flight.",
  ctnum = "The sizes from setup. Change what is wrong and tap SAVE twice. What the plane has learned stays.",
  ml = "You fly with the keys or a joystick. These switches keep you from crashing it. Two taps switch one off, one tap switches it on. They have nothing to do with OVERRIDE.",
  jy = "Place four redstone link receivers, one for each direction, beside the computer or a redstone relay. Then SET UP and tilt the stick the way it asks.",
  drive = "Moves the plane on the ground. TURN ROUND makes a half circle and lines up again. ROLL goes straight on for 30 s. STOP ends it.",
  land = "Choose the end of the runway it lands on. Steeper glideslope: better over hills, needs more runway.",
  stops = "Tap a saved place (SEARCH finds a name), or TYPE X AND Z of any place (F3 shows them). X deletes a saved one.",
  circ = "What it does at this place. OVER IT: holds above it. ROUND IT: a circle with the place in the middle. AREA: flies over all of it in lanes, for example to map it.",
  extra = "OVERRIDE ON: what it refuses (short runway, hill, speeds and angles beyond the limits) becomes a warning. The same tap again does it. It can crash. OFF: normal limits come back.",
  pickrw = "Tap the runway it shall land on. BEST ONE: the plane chooses. Red: it cannot land there, a tap says why.",
  pick = "Tap an airport to fly there, or RWY to choose the runway. SEARCH: type a part of its name. ANY PLACE: fly to any place first, circle it or sweep an area, and choose where to land later with DIVERT.",
  hill = "The computer cannot see hills. Low land there: tap NO. Else go to the top of the hill, press F3 and type X Y Z here. Not sure: I DON'T KNOW, it comes in steep.",
  zones = "Places it must not fly over, for example guns. It flies round them. Tap the map where one is, then NO-FLY ZONE: a circle, or tap its CORNERS. HEIGHT: above that it may fly.",
  other = "BACK goes one page back. The top row always works. Ask for a word below: WORDS." }
EZ.WORDS = { { "AUTO", "the computer decides" }, { "LNAV", "follows the flight plan" }, { "VNAV", "flies the heights by itself" }, { "HDG", "heading: 0 north, 90 east" }, { "ALT", "altitude, the Y of F3" }, { "RA", "height above the ground" },
  { "V/S", "climb or sink in metres a second" }, { "FPA", "angle of climb or descent" }, { "G/S", "the path down to the runway" }, { "Vr", "speed where the nose comes up" }, { "V2", "lowest safe climb speed" }, { "Vapp", "speed of the approach" },
  { "VMO", "top speed of the plane" }, { "MSA", "lowest altitude over the hills" }, { "TOGA", "full thrust" }, { "FLEX", "takeoff with less thrust" }, { "WPT", "waypoint: a place on the way" }, { "F-PLN", "flight plan: the trip" } }
function EZ.help()
  if EZ.scr == "help" then EZ.scr = EZ.hb.scr; EZ.pg = EZ.hb.pg; return end
  EZ.hb = { scr = EZ.scr, pg = EZ.pg }; EZ.scr = "help"; EZ.pg = 0; EZ.hw = nil
end
function EZ.scrHelp(t)
  local q, tab = EZ.hb.scr, EZ.tab or "fly"; local k = q == "pick" and "pick" or (not q) and ((tab == "fly") and (S.onGround and "fly0" or "fly1") or tab) or (q == "app" or q == "app2" or q == "dial") and "perf" or EZ.HELP[q] and q or "other"
  tx(t, 2, 3, EZ.hw and "WORDS" or "HELP", colors.cyan, colors.black)
  if EZ.hw then pager(t, #EZ.WORDS, 6)
    for i = 1, 6 do local w = EZ.WORDS[EZ.pg * 6 + i]; if w then tx(t, 2, 2 + i * 2, w[1], colors.white, colors.black); for j, l in ipairs(EZ.wrap(w[2], 17)) do if j < 3 then tx(t, 8, 1 + i * 2 + j, l, colors.lightGray) end end end end
  else for i, l in ipairs(EZ.wrap(EZ.HELP[k] or EZ.HELP.other, 24)) do if i < 12 then tx(t, 2, 4 + i, l, colors.white, colors.black) end end end
  bottom(t, { { "BACK", colors.gray, nil, EZ.help }, { EZ.hw and "THIS PAGE" or "WORDS", colors.blue, nil, function() EZ.hw = not EZ.hw; EZ.pg = 0 end } })
end
-- rarely needed things
function EZ.riskBtn(t, y)      -- OVERRIDE: refusals become warnings. The button opens its page
  local FR = A.FR; local on = FR.set.risk; local n, m = FR.ovN()
  btn(t, 15, y, 25, y, (on and (n < m and fmt("ON %d OF %d", n, m) or "ON: ALL") or "OFF") .. " \16", on and n > 0 and colors.red or colors.gray, colors.white, function() EZ.scr = "over" end); EZ.hits[#EZ.hits][6] = "OVERRIDE"
end
-- which limits OVERRIDE may touch: red = free, green = stays safe
EZ.OVT = { land = "Runway refused", takeoff = "Takeoff refused", speed = "Speeds", vapp = "Approach speed", bank = "Bank", climb = "Climb, descent", alt = "Altitude", gs = "Glideslope", final = "Final, touchdown" }
function EZ.scrOver(t)
  local FR = A.FR; local on, ar = FR.set.risk, ezArmed("risk"); tx(t, 2, 3, "OVERRIDE", colors.cyan, colors.black)
  btn(t, 15, 3, 25, 3, ar and "TAP AGAIN" or on and "ON: DANGER" or "OFF", ar and colors.orange or on and colors.red or colors.gray, colors.white, function()
    if on then return FR.setRisk(false) end
    if not ezArm("risk") then return "IGNORE LIMITS AND WARNINGS? IT CAN CRASH. TAP AGAIN" end
    return FR.setRisk(true) end); EZ.hits[#EZ.hits][6] = "OVERRIDE SWITCH"
  tx(t, 2, 4, on and "It may change:" or "When it is on, it changes", colors.lightGray, colors.black)
  for i, v in ipairs(FR.OVL) do
    local k, y = v[1], 4 + i; local free = not (FR.set.ovN and FR.set.ovN[k])
    tx(t, 2, y, EZ.OVT[k] or k, colors.white, colors.black)
    btn(t, 20, y, 25, y, free and "FREE" or "SAFE", free and (on and colors.red or colors.gray) or colors.green, colors.white, function() return FR.setOv(k, not free) end); EZ.hits[#EZ.hits][6] = "FREE " .. v[2]
  end
  tx(t, 2, 14, "SAFE = normal limits", colors.lightGray, colors.black)
  local n = #FR.mlOff(); btn(t, 2, 15, 25, 15, "MANUAL FLIGHT" .. (n > 0 and ": " .. n .. " OFF" or "") .. " \16", n > 0 and colors.red or colors.blue, colors.white, function() EZ.mlB = "over"; EZ.scr = "ml" end); EZ.hits[#EZ.hits][6] = "MANUAL FLIGHT"
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "extra" end }, { "ALL SAFE", colors.green, nil, function() return FR.setOv(nil, false) end }, { "ALL FREE", colors.gray, nil, function() return FR.setOv(nil, true) end } })
end
-- flying by hand: what the computer still looks after. One switch each, they do not depend on OVERRIDE
EZ.MLT = { bank = "Bank angle", nose = "Nose angle", slow = "Too slow", fast = "Too fast", g = "Hard pulls", soft = "Soft landing", gnd = "Pull up" }
EZ.MLW = { bank = "IT ROLLS AS FAR AS YOU HOLD THE KEY", nose = "NO LIMIT UP OR DOWN", slow = "IT CAN STALL AND FALL", fast = "IT GETS FASTER THAN IS SAFE", g = "IT PULLS AS HARD AS IT CAN", soft = "NOTHING SOFTENS A HARD LANDING" }
function EZ.scrMl(t)
  local FR = A.FR; tx(t, 2, 3, "MANUAL FLIGHT", colors.cyan, colors.black)
  tx(t, 2, 4, "You fly. It stops you:", colors.lightGray, colors.black)
  for i, v in ipairs(FR.MLP) do
    local k, y = v[1], 5 + i; local on = FR.mp(k); local ar = ezArmed("ml" .. k)
    if k == "gnd" then      -- off is normal: it warns
      tx(t, 2, y, EZ.MLT[k], colors.white, colors.black); btn(t, 16, y, 25, y, on and "ON" or "ONLY WARNS", on and colors.green or colors.gray, colors.white, function() return FR.setMp(k, not on) end)
    else
    tx(t, 2, y, EZ.MLT[k] or k, on and colors.white or colors.red, colors.black)
    btn(t, 16, y, 25, y, ar and "TAP AGAIN" or on and "ON" or "OFF", ar and colors.orange or on and colors.green or colors.red, colors.white, function()
      if on and not ezArm("ml" .. k) then return "OFF: " .. EZ.MLW[k] .. ". TAP AGAIN" end
      return FR.setMp(k, not on) end) end; EZ.hits[#EZ.hits][6] = "PROTECT " .. v[2]
  end
  tx(t, 2, 13, "Only while you fly. The", colors.lightGray, colors.black); tx(t, 2, 14, "autopilot stays safe.", colors.lightGray)
  btn(t, 2, 15, 25, 15, "JOYSTICK: " .. (FR.set.jy and (FR.jy and "READY" or "LOST") or "NONE") .. " \16", FR.set.jy and not FR.jy and colors.red or colors.blue, colors.white, function() EZ.scr = "jy" end); EZ.hits[#EZ.hits][6] = "JOYSTICK"
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = EZ.mlB; EZ.mlB = nil end }, { "NORMAL", colors.green, nil, function() return FR.setMp(nil, true) end } })
end
-- a joystick: four redstone signals, learned by tilting it
function EZ.scrJoy(t)
  local FR = A.FR; local L, J = FR.jyL, FR.set.jy; tx(t, 2, 3, "JOYSTICK", colors.cyan, colors.black)
  if L then
    tx(t, 2, 5, L.wait and "Good. Let go." or "Now tilt it and hold:", L.wait and colors.lime or colors.white, colors.black); tx(t, 2, 7, L.wait and "" or FR.JD[L.i][2] .. (L.i == 3 and " (nose up)" or L.i == 4 and " (nose down)" or ""), colors.yellow)
    for i, v in ipairs(FR.JD) do tx(t, 2, 8 + i, v[2], colors.lightGray); tx(t, 12, 8 + i, L.got[v[1]] and "found" or i == L.i and "..." or "-", L.got[v[1]] and colors.lime or colors.white) end
    bottom(t, { { "CANCEL", colors.gray, nil, function() return FR.jyLearn(false) end } }); return
  end
  if J then
    for i, v in ipairs(FR.JD) do local n = FR.jyIn(J[v[1]]); tx(t, 2, 4 + i, v[2], colors.lightGray, colors.black); tx(t, 12, 4 + i, n and fmt("%2d ", n) .. ("\127"):rep(floor(n / 1.5)) or "NO SIGNAL", n and colors.lime or colors.red) end
    tx(t, 2, 10, "Tilt it and watch the", colors.lightGray); tx(t, 2, 11, "numbers. In flight, hold", colors.lightGray); tx(t, 2, 12, "it to take over. MANUAL", colors.lightGray); tx(t, 2, 13, "off gives it back.", colors.lightGray)
  else
    tx(t, 2, 5, "Its four signals must", colors.lightGray, colors.black); tx(t, 2, 6, "arrive at the computer or", colors.lightGray); tx(t, 2, 7, "at a redstone relay, each", colors.lightGray); tx(t, 2, 8, "at a side of its own.", colors.lightGray)
    tx(t, 2, 10, "SET UP asks you to tilt", colors.lightGray); tx(t, 2, 11, "it left, right, back and", colors.lightGray); tx(t, 2, 12, "forward.", colors.lightGray)
  end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "ml" end }, { "SET UP", colors.green, nil, function() return FR.jyLearn(true) end },
    J and { ezArmed("jyx") and "TAP AGAIN" or "FORGET", ezArmed("jyx") and colors.orange or colors.gray, nil, function() if not ezArm("jyx") then return "FORGETS THE JOYSTICK. TAP AGAIN" end; return FR.jyOff() end } or nil })
end
-- the MANUAL switch, the same one on every page: green while he flies. In the air, on takes two taps; off gives the plane to the autopilot, which goes on with the trip
function EZ.mnBtn()
  local FR, up = A.FR, not S.onGround; local on = FR.mn or up and not M.ap; local arm = ezArmed("man")
  return { arm and "TAP AGAIN" or on and "MANUAL ON" or "MANUAL", arm and colors.orange or on and colors.green or colors.gray, nil, function()
    if up and on then
      if PLAN.dest or #PLAN.wps > 0 then F.cmd("reroute " .. max(1, (type(activeId()) == "number") and findId(PLAN, activeId()) or (#PLAN.wps + 1))); F.cmd("auto")
      else F.cmd("ap hdg " .. round(S.hdg) % 360); F.cmd("ap alt " .. clamp(round(S.y), min(CLO(), CHI()), CHI())) end
      return M.ap and "MANUAL OFF: THE AUTOPILOT FLIES" or tostring(M.msg) end
    if up then if ezArm("man") then F.cmd("man") end; return end
    F.cmd(on and "man off" or "man on"); if FR.mn then EZ.scr = nil; EZ.tab = "fly"; return "YOU FLY. FULL THRUST IS A TAKEOFF" end; return tostring(M.msg) end }
end
-- MANUAL on, on the ground: taxiing, the takeoff roll, standing
function EZ.scrGnd(t)
  local FR = A.FR; local O = FR.mlOff(); local n = floor((M.thrMan or 0) * 15 + 0.5); local id, _, left = A.rwyUnder(20, 15); local vr = CFG.Vr * FR.vk()
  tx(t, 2, 3, "MANUAL FLIGHT", colors.cyan, colors.black)
  tx(t, 2, 5, fmt("%.0f m/s", S.V), colors.white); tx(t, 12, 5, fmt("nose %03d", round(S.hdg or 0) % 360), colors.lightGray)
  if FR.mlR then bar(t, 2, 6, 24, S.V / max(vr, 1), S.V >= vr and colors.lime or colors.yellow, colors.gray); t.setBackgroundColor(colors.black)
  else tx(t, 2, 6, M.phase == "PARKED" and "parked, brakes on" or "rolling", colors.lightGray) end
  tx(t, 2, 8, "A/D", colors.orange); tx(t, 8, 8, "steer", colors.white)
  tx(t, 2, 9, "SPACE", colors.orange); tx(t, 8, 9, "hold: brakes", colors.white)
  tx(t, 2, 10, "R/F", colors.orange); tx(t, 8, 10, fmt("thrust %d%%", round(n / 15 * 100)), n > 0 and colors.yellow or colors.white)
  btn(t, 20, 10, 22, 10, "-", colors.gray, colors.white, function() F.cmd("thr " .. max(n - 1, 0) / 15) end); btn(t, 23, 10, 25, 10, "+", colors.gray, colors.white, function() F.cmd("thr " .. min(n + 1, 15) / 15) end); t.setBackgroundColor(colors.black)
  tx(t, 2, 11, "S", colors.orange); tx(t, 8, 11, FR.first and "pull gently, wait" or fmt("pull at %d m/s", round(vr)), S.V >= vr and not FR.first and colors.lime or colors.white)
  tx(t, 2, 13, id and id ~= 0 and type(left) == "number" and fmt("%d m of runway ahead", max(0, round(left))) or "No runway: free ahead?", id and colors.lightGray or colors.orange)
  tx(t, 2, 15, (#O > 0 and ("OFF: " .. table.concat(O, ", ")) or "Protections on"):sub(1, 25), #O > 0 and colors.red or colors.lime)
  bottom(t, { EZ.mnBtn(), { "MORE", colors.gray, nil, function() EZ.scr = "more" end },
    M.phase ~= "PARKED" and { "STOP", colors.red, nil, function() F.cmd("thr 0"); F.cmd("park"); return "BRAKING" end } or { "TRIP", colors.blue, nil, function() EZ.scr = "pick" end },
    { #O > 0 and #O .. " OFF" or "PROTECTIONS", #O > 0 and colors.red or colors.gray, nil, function() EZ.mlB = EZ.scr; EZ.scr = "ml" end } })
end
-- the flight page while he flies by hand
function EZ.scrHand(t)
  local FR = A.FR; local L = FR.ml or {}; local id, d, off, up = FR.mlDev(); local O = FR.mlOff()
  if id then      -- lined up with a runway: where is he?
    fill(t, 1, 5, 26, 7, colors.black); local lim = max(d * 0.026, 8); local hl = max((d + 200) * 0.012, 3)
    tx(t, 2, 5, (d > 0 and "Runway in " .. (d >= 1000 and fmt("%.1f km", d / 1000) or fmt("%d m", round(d / 10) * 10)) or "Over the runway"):sub(1, 24), colors.lime, colors.black)
    tx(t, 2, 6, abs(off) < lim and "on the line" or fmt("%d m %s: go %s", round(abs(off)), off > 0 and "right" or "left", off > 0 and "left" or "right"), abs(off) < lim and colors.white or colors.orange)
    if d > 0 then tx(t, 2, 7, abs(up) < hl and "on the glide path" or fmt("%d m too %s", round(abs(up)), up > 0 and "high" or "low"), abs(up) < hl and colors.white or colors.orange) else tx(t, 2, 7, "pull gently, let it settle", colors.white) end
  end
  local lh = FR.lh; if lh then      -- landing on open ground: how high is it there?
    fill(t, 1, 5, 26, 7, colors.black); tx(t, 2, 5, S.ra < 120 and "LANDING HERE" or "LAND HERE: go down", colors.lime, colors.black); tx(t, 21, 5, fmt("%4dm", round(max(S.ra, 0))), colors.white)
    tx(t, 2, 6, fmt("Ground Y %d", lh.y or 0), lh.src == "guess" and colors.orange or colors.white); tx(t, 2, 7, ({ radar = "seen by the radar", map = "from the height map", you = "set by you" })[lh.src] or "a guess: set it", lh.src == "guess" and colors.orange or colors.lightGray)
    if lh.src ~= "radar" then for i, n in ipairs({ -10, -1, 1, 10 }) do local x = 15 + (i - 1) * 3; btn(t, x, 6, x + 1, 6, ({ "\171", "-", "+", "\187" })[i], colors.gray, colors.white, function() F.cmd("landhere by " .. n); return "GROUND Y " .. tostring(FR.lh and FR.lh.y) end); EZ.hits[#EZ.hits][6] = fmt("GROUND %+d", n) end; t.setBackgroundColor(colors.black) end
  end
  tx(t, 2, 12, "W/S", colors.orange, colors.black); tx(t, 6, 12, "nose", colors.white); tx(t, 12, 12, fmt("path %+.1f\176", (M.fpaT or 0) + 0), colors.lightGray)
  tx(t, 2, 13, "A/D", colors.orange); tx(t, 6, 13, "bank", colors.white); tx(t, 12, 13, FR.mp("bank") and L.B0 and (L.B1 - L.B0 > 2 and fmt("%d\176, max %d\176", round(L.B0), round(L.B1)) or fmt("to %d\176", round(L.B1))) or "no limit", FR.mp("bank") and colors.lightGray or colors.red)
  tx(t, 2, 14, "R/F", colors.orange); tx(t, 6, 14, M.athr == "SPD" and fmt("speed set %d", round(M.spdSel or 0)) or fmt("thrust %d%%", round((M.thrMan or 0) * 100)), colors.white)
  local function ad(n) if M.athr == "SPD" then F.cmd("spd " .. round(M.spdSel or S.V) + 2 * n) else F.cmd("thr " .. clamp((M.thrMan or 0) + n / 15, 0, 1)) end end
  btn(t, 20, 14, 22, 14, "-", colors.gray, colors.white, function() ad(-1) end); btn(t, 23, 14, 25, 14, "+", colors.gray, colors.white, function() ad(1) end); t.setBackgroundColor(colors.black)
  local w = L.why and ({ SLOW = "TOO SLOW: nose lowered", FAST = "TOO FAST: nose raised", GROUND = "GROUND: pulling up" })[L.why] or M.pullUp and (FR.mlWs == "HILL AHEAD" and "HILL AHEAD" or "TOO LOW: PULL UP") or nil
  tx(t, 2, 15, (w or #O > 0 and ("OFF: " .. table.concat(O, ", ")) or "Protections on"):sub(1, 25), w and colors.orange or #O > 0 and colors.red or colors.lime)
  bottom(t, { EZ.mnBtn(), id and PLAN.dest and { ezArmed("ga") and "TAP AGAIN" or "GO AROUND", ezArmed("ga") and colors.orange or colors.brown, nil, function() if ezArm("ga") then F.cmd("ga"); return "THE AUTOPILOT CLIMBS AND TRIES AGAIN" end end }
    or { M.athr == "SPD" and "OWN THRUST" or "AUTOTHRUST", colors.blue, nil, function() F.cmd("athr " .. (M.athr == "SPD" and "off" or "spd")); return M.athr == "SPD" and "IT KEEPS THIS SPEED" or "R AND F SET THE THRUST" end },
    { lh and "NOT HERE" or "LAND HERE", lh and colors.orange or colors.green, nil, function() F.cmd(lh and "landhere off" or "landhere"); return tostring(M.msg) end },
    { #O > 0 and #O .. " OFF" or "PROTECTIONS", #O > 0 and colors.red or colors.gray, nil, function() EZ.mlB = EZ.scr; EZ.scr = "ml" end } })
end
-- who tells how much fuel there is (nobody: it assumes enough)
function EZ.scrFuel(t)
  local FR = A.FR; local q, k = FR.fuelTold(), FR.fuelKey(); local tot, b = FR.fuelAll(), FR.fuel.burn or FR.fuelB()
  tx(t, 2, 3, "FUEL", colors.cyan, colors.black)
  local function row(y, l, v, c) tx(t, 2, y, l, colors.lightGray, colors.black); tx(t, 26 - #v, y, v, c or colors.white) end
  row(5, "Told by", q and ({ FILE = "pp_fuel.lua", EVENT = "a program", WIRE = "a computer" })[FR.fuelW] or k and "own reading" or "nobody", k and colors.lime or colors.white)
  if k then
    if q and q.cap then row(6, "In the tanks", round(100 * min(q.a / q.cap, 1)) .. "%") elseif tot and k ~= "s" then row(6, "In the tanks", tostring(round(tot))) elseif not tot then row(6, "In the tanks", "cannot tell") end
    row(7, "Lasts for", tot and b and min(floor(FR.rt(tot / b) / 60), 9999) .. " min" or "not known yet")
  else tx(t, 2, 6, "It assumes there is", colors.lightGray, colors.black); tx(t, 2, 7, "enough and never warns.", colors.lightGray) end
  tx(t, 2, 9, "Any program can tell it:", colors.lightGray, colors.black); tx(t, 2, 10, "see FUEL in the manual.", colors.lightGray)
  local on = FR.set.tank; tx(t, 2, 12, "Read tanks", colors.lightGray, colors.black)
  btn(t, 15, 12, 25, 12, on and "ON" or "OFF", on and colors.green or colors.gray, colors.white, function() return FR.setTank(not on) end); EZ.hits[#EZ.hits][6] = "READ TANKS"
  tx(t, 2, 13, "itself: counts only when", colors.lightGray, colors.black); tx(t, 2, 14, "no program tells it.", colors.lightGray)
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "extra" end } })
end
-- blocks in front of a monitor: the page keeps out of that part
function EZ.scrMons(t)
  local FR = A.FR; local L = FR.monList(); tx(t, 2, 3, "MONITORS", colors.cyan, colors.black)
  local r = L[EZ.mn or 1]; if not r then tx(t, 2, 5, "No monitor found.", colors.lightGray, colors.black); bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "extra" end } }); return end
  local s = r.nm:upper() .. " " .. r.W .. "x" .. r.H
  if #L > 1 then btn(t, 2, 5, 25, 5, s .. " \16", colors.blue, colors.white, function() EZ.mn = (EZ.mn or 1) % #L + 1 end); EZ.hits[#EZ.hits][6] = "NEXT MONITOR" else tx(t, 2, 5, s, colors.white, colors.black) end
  tx(t, 2, 6, "Blocks that cover it:", colors.lightGray, colors.black)
  local g = FR.monEdge(r.nm, r.W, r.H) or {}
  for i, q in ipairs({ { "l", "Left" }, { "r", "Right" }, { "t", "Top" }, { "b", "Bottom" } }) do local v = g[q[1]] or 0
    local function put(d) return function()
      local n = max(v + d, 0); local g2 = { l = g.l, r = g.r, t = g.t, b = g.b }; g2[q[1]] = n
      if r.touch and not FR.monScale(r.W, r.H, 51, 19, g2) and not ezArm("mon") then return "THE PAGE FITS NO MORE, INSTRUMENTS ONLY. TAP AGAIN" end
      return (FR.setMon(r.nm, q[1], n)) end end
    stepRow(t, 6 + i, q[2], fmt(v % 1 == 0 and "%d" or v % 0.5 == 0 and "%.1f" or "%.2f", v), put(-0.25), put(0.25), v > 0 and colors.yellow or colors.white) end
  tx(t, 2, 12, "Raise it until the whole", colors.lightGray, colors.black); tx(t, 2, 13, "page can be seen. The", colors.lightGray); tx(t, 2, 14, "computer shows it too.", colors.lightGray)
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "extra" end }, next(g) and { "ALL OF IT IS FREE", colors.blue, nil, function() return (FR.setMon(r.nm)) end } or nil })
end
function EZ.scrExtra(t)
  local FR = A.FR or {}
  tx(t, 2, 3, "EXTRAS", colors.cyan, colors.black)
  local dn, fw = 0, 0; for _, r in ipairs(FR.radars or {}) do if r.dir == "down" then dn = dn + 1 else fw = fw + 1 end end
  local s = (FR.radarBusy or FR.radarWant) and "searching ..." or (dn > 0 and fw > 0 and "below and ahead") or (dn > 0 and "below") or (fw > 0 and "ahead") or "none"
  tx(t, 2, 5, "Radar", colors.lightGray, colors.black); tx(t, 26 - #s, 5, s, (dn + fw > 0) and colors.lime or colors.white)
  tx(t, 2, 8, "Times", colors.lightGray, colors.black); btn(t, 15, 8, 25, 8, FR.set.gt and "GAME TIME" or "REAL TIME", FR.set.gt and colors.gray or colors.green, colors.white, function() return FR.setTimes(FR.set.gt) end); EZ.hits[#EZ.hits][6] = "TIMES SHOWN"
  btn(t, 2, 6, 25, 6, "LOOK FOR RADARS", colors.blue, colors.white, function()
    if M.phase ~= "PARKED" then return "ONLY WHEN PARKED" end
    if FR.radarBusy or FR.radarWant then return "STILL LOOKING" end
    F.cmd("radar"); return "LOOKING FOR RADARS, UP TO A MINUTE" end)
  local n = 0; for _ in pairs(FR.map or {}) do n = n + 1 end
  tx(t, 2, 9, "Ground known", colors.lightGray, colors.black); local q = n .. ((n == 1) and " spot" or " spots"); tx(t, 26 - #q, 9, q, colors.white)
  btn(t, 2, 10, 25, 11, ezArmed("gc") and "TAP AGAIN" or "FORGET THE GROUND", ezArmed("gc") and colors.orange or colors.gray, colors.white, function()
    if not S.onGround then return "ONLY ON THE GROUND" end
    if not ezArm("gc") then return "FORGETS ALL HILLS IT HAS SEEN. TAP AGAIN" end
    F.cmd("ground clear"); return "GROUND HEIGHTS FORGOTTEN" end)
  local keep = FR.set and FR.set.ground      -- (off by itself: the file takes room on the computer)
  tx(t, 2, 12, "Save ground", colors.lightGray, colors.black); btn(t, 15, 12, 25, 12, keep and "SAVE ON" or "SAVE OFF", keep and colors.green or colors.gray, colors.white, function() return FR.setGround(not keep) end)
  tx(t, 2, 13, "Override", colors.lightGray, colors.black); EZ.riskBtn(t, 13)
  tx(t, 2, 14, "Plane on map", colors.lightGray, colors.black); btn(t, 15, 14, 25, 14, EZ.icon or "ARROW", colors.blue, colors.white, EZ.iconNext); EZ.hits[#EZ.hits][6] = "MAP ICON"
  tx(t, 2, 15, "Version " .. tostring(A.VERSION), colors.lightGray, colors.black)
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = "more" end },
    { "FUEL", colors.blue, nil, function() EZ.scr = "fuel" end },
    { "MONITORS", colors.blue, nil, function() EZ.scr = "screens"; EZ.mn = nil end },
    { ezArmed("pro") and "TAP AGAIN" or "PRO MODE", ezArmed("pro") and colors.orange or colors.gray, ezArmed("pro") and colors.white or colors.lightGray,
      function() if EZ.grey() then return "PRO NEEDS CLICKS: AN ADVANCED COMPUTER" end      -- (no way back from there without a mouse)
        if ezArm("pro") then MC.setEasy(false) else return "PRO: BACK HERE WITH DATA > EASY MODE - TAP AGAIN" end end } })
end
-- driving on the ground by taps (turning round on the runway); it stops by itself when nobody taps
function EZ.scrDrive(t)
  local D = A.FR.drv; if A.FR.mn and S.onGround then return EZ.scrGnd(t) end
  if S.onGround and M.phase == "MANUAL" then
    local n = floor((M.thrMan or 0) * 15 + 0.5)
    tx(t, 2, 3, "TAXI BY HAND", colors.cyan, colors.black)
    tx(t, 2, 5, fmt("%.1f m/s", S.V), colors.white); tx(t, 12, 5, fmt("nose %03d", round(S.hdg or 0) % 360), colors.lightGray)
    tx(t, 2, 7, "A / D", colors.orange); tx(t, 8, 7, "steer left / right", colors.white)
    tx(t, 2, 8, "SPACE", colors.orange); tx(t, 8, 8, "hold: wheel brakes", colors.white)
    stepRow(t, 9, "Thrust", round(n / 15 * 100) .. "%", function() F.cmd("thr " .. max(n - 1, 0) / 15) end, function() F.cmd("thr " .. min(n + 1, 15) / 15) end, n > 0 and colors.yellow or colors.white)
    tx(t, 2, 11, "Not faster than 16 m/s.", colors.lightGray, colors.black); tx(t, 2, 12, "It rolls on after STOP.", colors.lightGray)
    local b = { { "STOP + PARK", colors.red, nil, function() F.cmd("park"); return "ROLLING TO A STOP" end }, EZ.mnBtn() }
    bottom(t, b)
    return
  end
  if not S.onGround or (M.phase ~= "PARKED" and M.phase ~= "TAXI") then EZ.scr = nil; return scrFly(t) end
  tx(t, 2, 3, "TAXI", colors.cyan, colors.black)
  tx(t, 2, 5, fmt("%.1f m/s", S.V), colors.white); tx(t, 12, 5, fmt("nose %03d %s", round(S.hdg or 0) % 360, EZDIR[floor(((S.hdg or 0) % 360 + 22.5) / 45) % 8 + 1]), colors.lightGray)
  tx(t, 2, 6, D and fmt("stops in %d s", max(0, round(D.till - S.clk))) or (S.V > 0.5 and "rolling to a stop" or "standing"), D and colors.yellow or colors.lightGray)
  local st = D and D.st or 0
  for n, q in ipairs({ { "\17 LEFT", -1 }, { "AHEAD", 0 }, { "RIGHT \16", 1 } }) do
    local x = ({ 2, 10, 18 })[n]; local on = D and st == q[2]
    btn(t, x, 8, x + 6 + ((n == 3) and 1 or 0), 9, q[1], on and colors.green or colors.gray, D and colors.white or colors.lightGray, function()
      if not D then return "FIRST TAP ROLL" end
      F.cmd("drive " .. q[2]) end)
  end
  tx(t, 2, 11, "It rolls slowly for 30 s", colors.lightGray, colors.black); tx(t, 2, 12, "ROLL ON: 30 s more.", colors.lightGray); tx(t, 2, 13, "STOP: it rolls on a bit", colors.lightGray)
  local ar = ezArmed("trn")
  btn(t, 2, 14, 13, 14, D and (D.turn and "TURNING..." or D.line and "LINING UP") or ar and "TAP AGAIN" or "TURN ROUND", D and (D.turn or D.line) and colors.green or ar and colors.orange or D and colors.gray or colors.blue, colors.white, function()
    if not D then if not ezArm("trn") then return "ROLLS A WIDE HALF CIRCLE. ROOM AT THE SIDE? AGAIN" end; F.cmd("drive go"); D = A.FR.drv; if not D then return tostring(M.msg) end end
    F.cmd("drive turn"); return D.line and "TURNS, THEN BACK ON THE RUNWAY. NEEDS ROOM" or "TURNS ROUND AND STOPS. NEEDS ROOM AT THE SIDE" end)
  bottom(t, {
    { "BACK", colors.gray, nil, function() if A.FR.drv then F.cmd("drive stop") end; EZ.scr = EZ.bk end },
    { D and "ROLL ON" or (ezArmed("drv") and "TAP AGAIN" or "ROLL"), ezArmed("drv") and colors.orange or colors.green, nil, function()
        if not D and not ezArm("drv") then return "ROLLS AHEAD BY ITSELF. IS THE WAY FREE? TAP AGAIN" end
        F.cmd("drive go") end },
    { "STOP", colors.red, nil, function() F.cmd("drive stop"); return "ROLLING TO A STOP" end },
    not D and EZ.mnBtn() or nil })
end

-- live numbers under the map
local DIRS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
local function ezStats(t)
  -- flight time / distance flown bookkeeping
  if M.phase == "TAKEOFF" and EZ.lastPh ~= "TAKEOFF" then EZ.flown = 0; EZ.tStart = ezNow(); EZ.aStart = A.FR.pc and A.FR.pc.A; EZ.maxH = 0; EZ.round = nil end
  EZ.lastPh = M.phase
  if not S.onGround and EZ.px then EZ.flown = (EZ.flown or 0) + min(sqrt((S.x - EZ.px) ^ 2 + (S.z - EZ.pz) ^ 2), 200) end
  EZ.px, EZ.pz = S.x, S.z; EZ.track()
  if not S.onGround then EZ.maxH = max(EZ.maxH or 0, S.ra or 0) end
  fill(t, 27, 10, 51, 15, colors.black)
  tx(t, 27, 10, "LIVE", colors.lightGray, colors.black); tx(t, 32, 10, string.rep("\140", 19), colors.gray)
  local function cell(col, row, lbl, val, vc)
    local x = (col == 1) and 27 or 39
    tx(t, x, 10 + row, lbl, colors.lightGray, colors.black)
    val = tostring(val):sub(1, (col == 1) and 5 or 6)
    tx(t, x + 12 - #val - ((col == 1) and 1 or 0), 10 + row, val, vc or colors.white)
  end
  local h = round(S.hdg or 0) % 360
  local thr = round(((F.thr and F.thr()) or 0) * 100)
  local fuelB = F.FUEL.total and F.FUEL.tanks and (F.FUEL.scanned or 0) >= #F.FUEL.tanks and round(F.FUEL.total / 1000) or nil
  local steam = F.FUEL.hydOk and "OK" or "OFF"
  local steamC = F.FUEL.hydOk and colors.lime or colors.red
  local ctl, FR = CFG.steam and "STEAM" or "CTRLS", A.FR or {}
  local function lava(x, y)
    local q = FR.fuelTold and FR.fuelTold(); if q and (q.cap or q.b) then cell(x, y, "FUEL", q.cap and round(100 * min(q.a / q.cap, 1)) .. "%" or min(floor(FR.rt(q.a / q.b) / 60), 999) .. "min"); return end
    if CFG.fuelBox or not CFG.profile then cell(x, y, "LAVA", fuelB and (fuelB .. "B") or "...")
    else cell(x, y, "WEIGHT", tostring(round(S.mass or 0))) end
  end
  local ft = EZ.tStart and (not A.FR.set.gt and EZ.aStart and A.FR.pc.A - EZ.aStart or ezNow() - EZ.tStart) or nil
  if S.onGround then
    cell(1, 1, "HDG", fmt("%03d%s", h, DIRS[floor((h + 22.5) / 45) % 8 + 1]))
    cell(2, 1, ctl, steam, steamC)
    cell(1, 2, "ENGINE", thr .. "%")
    lava(2, 2)
    tx(t, 27, 13, "POS", colors.lightGray, colors.black)
    local pos = fmt("%d, %d", round(S.x), round(S.z)); tx(t, 51 - #pos, 13, pos, colors.white)
    cell(1, 4, "AIR", fmt("%.2f", S.press or 0))
    if not CFG.steam then cell(2, 4, "FLIES", FR.first and "?" or (round(CFG.V2 or 0) .. "m/s"))
    else cell(2, 4, "BURNER", ((F.FUEL.burner or 0) >= 300) and "OK" or "LOW", ((F.FUEL.burner or 0) >= 300) and colors.lime or colors.orange) end
    if ft and EZ.flown and EZ.flown > 100 then
      cell(1, 5, "LAST", kmTxt(EZ.flown):gsub(" ", ""))
      cell(2, 5, "TOP", round(EZ.maxH or 0) .. "m")
    else
      if CFG.engines and CFG.engines[1] and CFG.engines[1].prop then cell(1, 5, "PROPS", #CFG.engines)      -- propellers burn nothing the computer could read
      elseif CFG.profile then
        for i = 1, min(2, #(CFG.engines or {})) do cell(i, 5, "FUEL " .. i, round((F.FUEL.e[i] or 0) / 1000) .. "B") end
      else
      cell(1, 5, "ENG L", round((F.FUEL.e[1] or 0) / 1000) .. "B")
      cell(2, 5, "ENG R", round((F.FUEL.e[2] or 0) / 1000) .. "B")
      end
    end
  else
    local vs = S.vs or 0
    cell(1, 1, "V/S", fmt("%+.1f", vs), (vs > 0.5) and colors.lime or ((vs < -0.5) and colors.orange or colors.white))
    cell(2, 1, "HDG", fmt("%03d%s", h, DIRS[floor((h + 22.5) / 45) % 8 + 1]))
    cell(1, 2, "ENGINE", thr .. "%", (thr > 95) and colors.orange or colors.white)
    cell(2, 2, "BANK", fmt("%d\176", round(S.roll or 0)))
    cell(1, 3, ctl, steam, steamC)
    lava(2, 3)
    local fl = A.FR and A.FR.trip and A.FR.trip.d or EZ.flown; cell(1, 4, "FLOWN", fl and kmTxt(fl):gsub(" ", "") or "-")
    cell(2, 4, "TIME", ft and fmt("%d:%02d", floor(ft / 60), floor(ft % 60)) or "-")
    cell(1, 5, "AIR", fmt("%.2f", S.press or 0), ((S.press or 1) < 0.8) and colors.orange or colors.white)
    cell(2, 5, "TGT", NAV.hTgt and hgt(NAV.hTgt) or "-")
  end
end

-- ===== the MAP tab: the whole screen is the map =====
-- Every character cell is 2 x 3 dots, and the dots are square: 102 x 39 of them, six times finer than the small map.
-- Shown by itself: the plane, the rest of the trip and where it lands. With - and + or a tap the player looks elsewhere; ALL goes back.
EZ.MZ = { 5, 10, 20, 40, 80, 160, 320, 640, 1280, 2560, 5120 }      -- metres per dot
function EZ.mapView(pts, W, H, sm)      -- centre x, z, metres per dot, turned by (degrees). sm = the small map: its own zoom
  local rot = EZ.mUp and (S.hdg or 0) or 0
  local r = rad(rot); local cs, sn = math.cos(r), math.sin(r)
  local x0, x1, y0, y1 = 0, 0, 0, 0      -- the box round all of it, in metres to the right and down of the plane as seen on the screen
  for _, p in ipairs(pts) do
    local dx, dz = p.x - S.x, p.z - S.z; local u, v = dx * cs + dz * sn, -dx * sn + dz * cs
    x0, x1, y0, y1 = min(x0, u), max(x1, u), min(y0, v), max(y1, v)
  end
  local mp = max((x1 - x0) / (W * 0.78), (y1 - y0) / (H * 0.7), sm and 40 or 12); local ak = sm and "sAuto" or "mAuto"
  -- (held for a moment: with every metre flown the whole map would creep)
  if EZ[ak] and mp < EZ[ak] and mp > EZ[ak] * 0.75 then mp = EZ[ak] else mp = mp * 1.1; EZ[ak] = mp end
  local u, v = (x0 + x1) / 2, (y0 + y1) / 2
  local cx, cz = S.x + u * cs - v * sn, S.z + u * sn + v * cs
  if sm then if EZ.sz then mp = RANGES[EZ.sz] * 2 / H; cx, cz = S.x, S.z end; return cx, cz, mp, cs, sn end
  if EZ.mz then mp = EZ.MZ[EZ.mz]; cx, cz = S.x, S.z end      -- zoomed by hand: the plane in the middle
  if EZ.mc then cx, cz = EZ.mc[1], EZ.mc[2]; mp = EZ.mz and mp or EZ.mc[3] end
  return cx, cz, mp, cs, sn
end
-- moving the big map: arrows at its edges (a monitor knows only taps), dragging with the mouse, arrow keys
EZ.PAN = { { 22, 3, "\30", 0, -1, "MAP UP" }, { 22, 14, "\31", 0, 1, "MAP DOWN" }, { 1, 9, "\17", -1, 0, "MAP LEFT" }, { 43, 9, "\16", 1, 0, "MAP RIGHT" } }
function EZ.mapPan(u, v, from)      -- by u, v dots of the screen, from the view it has now or the one given
  local m = from or EZ.mv; if not m then return end
  EZ.mc = { m.cx + (u * m.cs - v * m.sn) * m.mp, m.cz + (u * m.sn + v * m.cs) * m.mp, m.mp }; EZ.mTap = nil
end
function EZ.mapFollow()      -- the plane in the middle, at about the scale shown now
  if not EZ.mz then local mp = EZ.mv and EZ.mv.mp or 80; for k = 1, #EZ.MZ do if EZ.MZ[k] <= mp * 1.01 or not EZ.mz then EZ.mz = k end end end
  EZ.mc, EZ.mTap = nil, nil
end
function EZ.mapWheel(d, x, y)      -- the place under the mouse stays under it; a map that follows the plane goes on doing that
  local m, fol = EZ.mv, EZ.mz and not EZ.mc; local e = EZ.mapZoom(d); if e or fol or not (m and x and y) or x > 51 or y < 3 or y > 15 then return e end
  local u, v = x * 2 - 0.5 - 51, (y - 3) * 3 + 2 - 19.5 - 0.5; local k = m.mp - EZ.MZ[EZ.mz]
  EZ.mc = { m.cx + (u * m.cs - v * m.sn) * k, m.cz + (u * m.sn + v * m.cs) * k, EZ.MZ[EZ.mz] }
end
-- the mouse on the big map: moved while pressed = the map moves, let go where it was pressed = a tap. true: done here
function EZ.mapMouse(e, x, y)
  if e == "mouse_click" then EZ.drag = nil
    if not (EASY and EZ.tab == "map" and not EZ.scr) then return end
    for i = #EZ.hits, 1, -1 do local h = EZ.hits[i]; if x >= h[1] and x <= h[3] and y >= h[2] and y <= h[4] then if h[7] == "map" and EZ.mv then EZ.drag = { x = x, y = y, v = EZ.mv }; return true end; return end end
    return
  end
  local d = EZ.drag; if not d then return end
  if e == "mouse_up" then EZ.drag = nil; if not d.on then MC.click(d.x, d.y) end; return true end
  if x ~= d.x or y ~= d.y then d.on = true end
  if d.on then EZ.mapPan((d.x - x) * 2, (d.y - y) * 3, d.v); if ezNow() - (d.t or 0) > 0.09 then d.t = ezNow(); MC.draw() end end
  return true
end
function EZ.mapZoom(d)
  local mp = EZ.mv and EZ.mv.mp or 80; local i
  if d > 0 then for k = #EZ.MZ, 1, -1 do if EZ.MZ[k] < mp * 0.99 then i = k; break end end else for k = 1, #EZ.MZ do if EZ.MZ[k] > mp * 1.01 then i = k; break end end end
  if not i then return d > 0 and "CLOSER IS NOT POSSIBLE" or "FURTHER OUT IS NOT POSSIBLE" end
  EZ.mz = i
end
-- what the map shows of the trip: { x, z, name, id = own stop, act = flies there now, app = the way down to the runway }
function EZ.mapTrip()      -- ln = a point of the way without a mark of its own (lanes of an area, where a circle begins), off = a mark that the line does not go to
  if A.FR.em then return {} end      -- it comes down straight ahead: the old route would be a lie
  local R, li = F.ROUTE(); local o, seen = {}, {}
  if not S.onGround and (M.lat == "LNAV" or M.lat == "LOC") and R and #R >= 2 then
    for k = max(1, li), #R do local r = R[k]; local w = r.kind == "wp" and r.id and findId(PLAN, r.id); w = w and PLAN.wps[w]; local ln = r.ar or r.ent
      if r.id and not ln then seen[r.id] = true end
      o[#o + 1] = { x = r.x, z = r.z, name = r.name, act = k == li, app = r.kind ~= "wp" and r.kind ~= "ppos" and r.kind ~= "avd", cd = r.cd, cv = r.cv, ln = ln, lg = r.ar and w and w.hold and w.hold.area and w.hold.area.s, id = w and not ln and r.id or nil, hold = not ln and (r.hold or w and w.hold) or nil } end
  else
    local pl = viewPlan(); local px, pz = S.x, S.z
    for i, w in ipairs(pl.wps) do
      if w.hold and w.hold.area then for _, v in ipairs(A.FR.arRoute(w, i, px, pz)) do o[#o + 1] = { x = v.x, z = v.z, name = w.name, ln = true, lg = w.hold.area.s }; px, pz = v.x, v.z end
      else o[#o + 1] = { x = w.x, z = w.z, name = w.name, id = w.id, hold = w.hold or i == #pl.wps and not pl.dest and { orb = 1 } or nil }; seen[w.id] = true; px, pz = w.x, w.z end end
    for _, a in ipairs(approachItems(pl)) do o[#o + 1] = { x = a.x, z = a.z, name = a.name, app = true, cd = a.cd, cv = a.cv } end
  end
  for _, w in ipairs(PLAN.wps) do if w.hold and w.hold.area and not seen[w.id] then o[#o + 1] = { x = w.x, z = w.z, name = w.name, id = w.id, off = true } end end
  return o
end
-- a new stop goes where it makes the trip the least longer, never before the place the plane is flying to
function EZ.mapAdd(x, z, name)
  local nm = name or genName("MAP"); local at
  local e = easyEdit(function(P2)
    local W, aid = P2.wps, activeId(); local n = #W; local lo = S.onGround and 1 or (type(aid) == "number" and findId(P2, aid)) or n + 1
    local rw, best = P2.dest and APTS[P2.dest], nil
    local function d(a, b) return sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
    local new = newWp(P2, { name = nm, x = x, z = z })
    for i = lo, n + 1 do
      local a, b = (i > lo and W[i - 1]) or S, W[i] or rw
      local more = d(a, new) + (b and d(new, b) - d(a, b) or 0)
      if not best or more < best then best, at = more, i end
    end
    table.insert(W, at or n + 1, new)
  end)
  if type(e) == "string" then return e end
  EZ.ms = nil; return fmt("WAYPOINT %s ADDED AT %d, %d", nm, round(x), round(z))
end
-- the way flown, for the map: a place every 100 m, thinned out when it gets long
function EZ.track()
  if M.phase == "TAKEOFF" and EZ.trPh ~= "TAKEOFF" then EZ.tr = {} end; EZ.trPh = M.phase
  if S.onGround then return end
  EZ.tr = EZ.tr or {}; local T = EZ.tr; local l = T[#T]
  if l and (l[1] - S.x) ^ 2 + (l[2] - S.z) ^ 2 < (EZ.trD or 100) ^ 2 then return end
  if #T == 0 then EZ.trD = 100 end
  T[#T + 1] = { S.x, S.z }
  if #T > 400 then local n = {}; for i = 1, #T, 2 do n[#n + 1] = T[i] end; EZ.tr = n; EZ.trD = (EZ.trD or 100) * 2 end
end
function EZ.dirTo(x, z) return DIRS[floor((deg(atan2(x - S.x, S.z - z)) % 360 + 22.5) / 45) % 8 + 1] end
function EZ.mapDots(at, trip, mp, cs, sn, W, H, sm)
  local px = {}      -- the dots: colour by row * 128 + column
  local function dot(x, y, c) x, y = floor(x + 0.5), floor(y + 0.5); if x >= 1 and x <= W and y >= 1 and y <= H then px[y * 128 + x] = c end end
  local function line(x1, y1, x2, y2, c, gap)
    -- cut to the screen first: a leg of 100 km is thousands of dots long when zoomed in
    local dx, dy = x2 - x1, y2 - y1; local a, b = 0, 1
    for _, q in ipairs({ { -dx, x1 }, { dx, W + 1 - x1 }, { -dy, y1 }, { dy, H + 1 - y1 } }) do
      if q[1] == 0 then if q[2] < 0 then return end
      elseif q[1] < 0 then a = max(a, q[2] / q[1]) else b = min(b, q[2] / q[1]) end
    end
    if a > b then return end
    local n = max(1, math.ceil(max(abs(dx), abs(dy)) * (b - a)))
    for i = 0, n do if not gap or i % gap < gap / 2 then local f = a + (b - a) * i / n; dot(x1 + dx * f, y1 + dy * f, c) end end
  end
  -- the no-fly zones: red, grey when switched off, the one being drawn yellow with its corners
  for _, q in ipairs(EZ.znAll()) do
    local c = q == EZ.zn and colors.yellow or q.off and colors.gray or colors.red
    if q.p then local k = #q.p; for i = 1, k do local w, v = q.p[i], q.p[i % k + 1]; local a, b = at(w[1], w[2]); local e, f = at(v[1], v[2]); if i < k or k > 2 then line(a, b, e, f, c, q == EZ.zn and i == k and 4 or nil) end
        if q == EZ.zn then dot(a - 1, b, c); dot(a + 1, b, c); dot(a, b - 1, c); dot(a, b + 1, c) end end
    else local x0, y0 = at(q.x, q.z - q.r); local n = clamp(floor(q.r / mp), 10, 48); for i = 1, n do local w = i / n * 2 * math.pi; local x1, y1 = at(q.x + q.r * math.sin(w), q.z - q.r * math.cos(w)); line(x0, y0, x1, y1, c); x0, y0 = x1, y1 end end end
  -- the way flown
  local T = EZ.tr or {}; for i = 2, #T do local a, b = at(T[i - 1][1], T[i - 1][2]); local c, d = at(T[i][1], T[i][2]); line(a, b, c, d, colors.lightGray) end
  if #T > 0 and not S.onGround then local a, b = at(T[#T][1], T[#T][2]); local c, d = at(S.x, S.z); line(a, b, c, d, colors.lightGray) end
  -- runways, as long as they are (at least 3 dots, or nobody sees them)
  for id, r in pairs(APTS) do
    local dx, dz = A.rwyDir(r); local a, b = at(r.x, r.z); local L = max((r.len or 0) / mp, 3)
    if not sm or id == PLAN.dest or (r.len or 0) / mp >= 3 then line(a, b, a + (dx * cs + dz * sn) * L, b + (-dx * sn + dz * cs) * L, id == PLAN.dest and colors.lime or colors.white) end
  end
  -- the trip: green where it flies now, then light blue, the way down to the runway with gaps
  local x, y = at(S.x, S.z); local first, cd = true, nil
  for _, w in ipairs(viewPlan().wps) do local h = w.hold; if h and h.area then      -- an area: its edge
    local u, v, c = h.area.l / 2, h.area.w / 2, rad(h.crs or 0); local function P(i, j) return at(w.x + sin(c) * u * i + cos(c) * v * j, w.z - cos(c) * u * i + sin(c) * v * j) end
    local x0, y0 = P(1, 1); for _, q in ipairs({ { 1, -1 }, { -1, -1 }, { -1, 1 }, { 1, 1 } }) do local x1, y1 = P(q[1], q[2]); line(x0, y0, x1, y1, colors.purple); x0, y0 = x1, y1 end end end
  local lnN = 0
  for _, p in ipairs(trip) do if p.lg then lnN = lnN + 1 end; if not p.off and p.lg and p.lg < 4 * mp and lnN > 2 then x, y = at(p.x, p.z); first = false      -- (lanes too close for the map: only the next one is drawn)
  elseif not p.off then
    local a, b = at(p.x, p.z); if p.hold and p.hold.orb then local r, d = A.FR.orbR(p) / mp, sqrt((a - x) ^ 2 + (b - y) ^ 2); if d > r then a, b = a + (x - a) * r / d, b + (y - b) * r / d else a, b = x, y end end      -- (to the circle, not to its middle)
    local q0 = p.cv and PLAN.dest and APTS[PLAN.dest]
    if q0 then      -- a curved final: along its bend
      local d0 = cd or min((A.FR.cvAt(q0, p.cv, S.x, S.z)), p.cv.ifDist)
      for i = 1, 11 do local u, v = at(A.FR.cvP(q0, p.cv, d0 + (p.cd - d0) * i / 12)); line(x, y, u, v, first and p.act and colors.lime or colors.cyan); x, y = u, v end
    end
    cd = p.cd
    line(x, y, a, b, first and (p.act or S.onGround) and colors.lime or p.app and colors.cyan or colors.lightBlue, not first and p.app and 4 or nil); x, y, first = a, b, false
  end end
  for _, p in ipairs(trip) do if p.hold then      -- it circles there
    local a, b = at(p.x, p.z); local r = max((p.hold.orb and A.FR.orbR(p) or 1900) / mp, 2); local n = clamp(floor(r * 6), 8, 160)
    for i = 1, n do local w = 2 * math.pi * i / n; dot(a + r * math.sin(w), b - r * math.cos(w), colors.purple) end end end
  local a, b = at(S.x, S.z); EZ.iconDots(floor(a + 0.5), floor(b + 0.5), rad((S.hdg or 0) - (EZ.mUp and (S.hdg or 0) or 0)), sm, dot, line)
  return px
end
-- the plane on the map, turned the way it flies: a small arrow, or what the player chose (EZ.icon, kept in /mcdu_cfg.txt)
EZ.ICONS = { "ARROW", "BIG ARROW", "PLANE", "DOT" }
EZ.AR = { [0] = { "..#..", "..#..", ".###.", ".###.", "##.##" }, { "....#", "..##.", "####.", "..##.", "..#.." } }      -- north and north-east, the other six are these two turned
function EZ.iconDots(a, b, h, sm, dot, line)
  local c, k = colors.yellow, sm and 0.7 or 1; local fx, fy = math.sin(h), -math.cos(h); local n = EZ.icon or "ARROW"
  if n == "PLANE" then fx, fy = fx * k, fy * k
    line(a - fx * 3, b - fy * 3, a + fx * 3, b + fy * 3, c)
    line(a - fy * 3.4, b + fx * 3.4, a + fy * 3.4, b - fx * 3.4, c)
    line(a - fx * 3 - fy * 1.4, b - fy * 3 + fx * 1.4, a - fx * 3 + fy * 1.4, b - fy * 3 - fx * 1.4, c)
  elseif n == "DOT" then for y = -1, 1 do for x = -1, 1 do if x * y == 0 then dot(a + x, b + y, c) end end end; line(a, b, a + fx * 4 * k, b + fy * 4 * k, c)
  elseif n == "ARROW" then local q = floor(deg(h) / 45 + 0.5) % 8; local G = EZ.AR[q % 2]
    for y = -2, 2 do for x = -2, 2 do if G[y + 3]:sub(x + 3, x + 3) == "#" then local u, v = x, y; for _ = 1, floor(q / 2) do u, v = -v, u end; dot(a + u, b + v, c) end end end
  else local L = sm and 3.2 or 4.6      -- (a wedge with a notch behind: half as wide as long)
    local m = math.ceil(L) + 1; for y = -m, m do for x = -m, m do local u, v = x * fx + y * fy, abs(x * -fy + y * fx)
      if u <= L and v <= (L - u) * 0.46 + 0.25 and u >= -L * 0.75 - 0.2 + max(0, L * 0.45 - v) * 0.9 then dot(a + x, b + y, c) end end end end
end
function EZ.iconNext() local k = 1; for i, n in ipairs(EZ.ICONS) do if n == (EZ.icon or "ARROW") then k = i % #EZ.ICONS + 1 end end; EZ.icon = EZ.ICONS[k]; EZ.sm = nil; MC.keepCfg(); return "PLANE ON THE MAP: " .. EZ.icon end
-- the finished rows of a map: two colours at most in one cell, a letter before a dot
function EZ.mapCells(px, tx2, ground, X0, X1, Y0, Y1)
  local D = {}; for k, p in pairs(px) do local y, x = floor(k / 128) - 1, k % 128 - 1; local c = (floor(y / 3) + Y0) * 64 + floor(x / 2) + X0; local d = D[c]; if not d then d = {}; D[c] = d end; d[y % 3 * 2 + x % 2] = p end      -- the dots of each cell
  local black = colors.toBlit(colors.black); local white = colors.toBlit(colors.white); local out = {}
  for r = Y0, Y1 do
    local a, b, c = {}, {}, {}
    for x = X0, X1 do
      local q = x - X0 + 1; local g, d = tx2[r * 64 + x], D[r * 64 + x]; local bg = ground and colors.toBlit(ground(x, r)) or black
      if g then a[q], b[q], c[q] = g[1], colors.toBlit(g[2]), bg
      elseif not d then a[q], b[q], c[q] = "\128", white, bg
      else
        local v, col, best = 0, nil, 0; local n = {}
        for i = 0, 5 do local p = d[i]; if p then n[p] = (n[p] or 0) + (p == colors.yellow and 9 or p == colors.lightGray and 0.1 or 1); if n[p] > best then best, col = n[p], p end end end
        -- (two colours at most in one cell: the strongest one and the ground)
        for i = 0, 5 do if d[i] == col then v = v + 2 ^ i end end
        if v >= 32 then a[q], b[q], c[q] = string.char(128 + 63 - v), bg, colors.toBlit(col)
        else a[q], b[q], c[q] = string.char(128 + v), colors.toBlit(col), bg end
      end
    end
    out[r] = { table.concat(a), table.concat(b), table.concat(c) }
  end
  return out
end
function EZ.mapDraw(t, trip, apts, here, X0, X1, Y1, sm)      -- columns X0 to X1, rows 3 to Y1
  local Y0 = 3; local W, H = (X1 - X0 + 1) * 2, (Y1 - Y0 + 1) * 3; local rwD = PLAN.dest and APTS[PLAN.dest]
  local fit = {}; for _, p in ipairs(trip) do fit[#fit + 1] = p; if p.hold and p.hold.orb then local r = A.FR.orbR(p); for _, d in ipairs({ { r, 0 }, { -r, 0 }, { 0, r }, { 0, -r } }) do fit[#fit + 1] = { x = p.x + d[1], z = p.z + d[2] } end end end; if rwD then fit[#fit + 1] = rwD end
  if #fit == 0 then for i = 1, min(sm and 3 or 5, #apts) do fit[#fit + 1] = apts[i] end end
  local cx, cz, mp, cs, sn = EZ.mapView(fit, W, H, sm); if not sm then EZ.mv = { cx = cx, cz = cz, mp = mp, cs = cs, sn = sn } end
  local function at(x, z) local dx, dz = x - cx, z - cz; return (dx * cs + dz * sn) / mp + W / 2 + 0.5, (-dx * sn + dz * cs) / mp + H / 2 + 0.5 end
  local px = EZ.mapDots(at, trip, mp, cs, sn, W, H, sm)
  -- all marks first, then the names, each where there is room: a name never covers a mark, another name or the plane
  local tx2, own, L = {}, {}, {}
  local function put(c, r, s, col, o) for i = 1, #s do local k = r * 64 + c + i - 1; tx2[k] = { s:sub(i, i), col }; own[k] = o end end
  local function cell(x, z) local a, b = at(x, z); local c, r = floor((a - 0.5) / 2) + X0, floor((b - 0.5) / 3) + Y0; if c >= X0 and c <= X1 and r >= Y0 and r <= Y1 then return c, r end end
  local function free(c, r, n) if r < Y0 or r > Y1 or c < X0 or c + n - 1 > X1 then return false end; for i = max(c - 1, X0), min(c + n, X1) do if tx2[r * 64 + i] then return false end end return true end
  local pc, pr = cell(S.x, S.z); local ps = {}
  local function mark(o, m, col) local c, r = cell(o.x, o.z); if c then if not (pc and abs(c - pc) < 2 and abs(r - pr) < 2) then put(c, r, m, col) end; L[#L + 1] = { c, r, tostring(o.name or "?"):sub(1, 8), col, o } end end
  if sm then for i = 27, 51 do tx2[Y0 * 64 + i] = false end else for y = 3, 13, 2 do put(46, y, "      ", colors.black) end; for _, a in ipairs(EZ.PAN) do put(a[1], a[2], "   ", colors.black) end end      -- (the buttons stand there)
  for _, a in ipairs(apts) do if a.apt == here then mark({ kind = "apt", name = a.apt, x = a.x, z = a.z }, "\4", colors.lime) end end
  for _, p in ipairs(trip) do if not p.app and not p.ln then mark({ kind = p.id and "stop", id = p.id, name = p.name, x = p.x, z = p.z }, "\7", p.act and colors.lime or colors.lightBlue) end end
  for _, a in ipairs(apts) do if a.apt ~= here then mark({ kind = "apt", name = a.apt, x = a.x, z = a.z }, "\4", colors.purple) end end
  if not sm then for _, q in ipairs(EZ.znAll()) do if q ~= EZ.zn then local x, z = EZ.znMid(q); mark({ kind = "zone", id = q.n, name = q.n, x = x, z = z }, "x", q.off and colors.lightGray or colors.red) end end end
  if pc then for y = pr - 1, pr + 1 do for x = pc - 1, pc + 1 do local k = y * 64 + x; if not tx2[k] then ps[#ps + 1] = k; tx2[k] = { "" } end end end end
  for _, q in ipairs(L) do local c, r, s, n = q[1], q[2], q[3], #q[3]
    for _, w in ipairs({ { c + 2, r }, { c - n - 1, r }, { c - floor(n / 2), r - 1 }, { c - floor(n / 2), r + 1 }, { c + 3, r }, { c - n - 2, r }, { c - floor(n / 2), r - 2 }, { c - floor(n / 2), r + 2 } }) do if free(w[1], w[2], n) then put(w[1], w[2], s, q[4], q[5].kind and q[5]); break end end end
  for _, k in ipairs(ps) do tx2[k] = nil end
  if EZ.ms and EZ.ms.kind ~= "me" and not sm then local c, r = cell(EZ.ms.x, EZ.ms.z); if c then put(c, r, "X", colors.orange) end end
  -- ground known to be high (where this computer has flown before, or a radar looked): brown, and red when the plane is not above it
  local function ground(c, r)
    local u, v = ((c - X0 + 1) * 2 - 0.5 - W / 2) * mp, ((r - Y0) * 3 + 2 - H / 2 - 0.5) * mp
    local h = A.FR.mapAt and A.FR.mapAt(cx + u * cs - v * sn, cz + u * sn + v * cs, true)
    if h and h > (CFG.groundY or 63) + 40 then return (not S.onGround and h > S.y - 40) and colors.red or h > (CFG.groundY or 63) + 130 and colors.gray or colors.brown end
    return h and A.FR.hmT and h > (CFG.groundY or 63) + 14 and colors.green or colors.black
  end
  local out = EZ.mapCells(px, tx2, ((A.FR.mapN or 0) > 0 or A.FR.hmT) and ground, X0, X1, Y0, Y1)
  if sm then return out, own end
  for r, l in pairs(out) do t.setCursorPos(X0, r); t.blit(l[1], l[2], l[3]) end
  -- how long is that? a bar of a round number of metres, and where north is
  local L = 100; for _, v in ipairs({ 200, 500, 1000, 2000, 5000, 10000, 20000, 50000 }) do if v / mp <= 24 then L = v end end
  local n = max(2, floor(L / mp / 2 + 0.5)); if not EZ.ms then tx(t, 2, Y1, "\149" .. string.rep("\140", n - 1) .. "\149", colors.lightGray, colors.black); tx(t, 4 + n, Y1, L >= 1000 and fmt("%d km", L / 1000) or L .. " m", colors.lightGray) end
  EZ.hits[#EZ.hits + 1] = { 1, Y0, X1, Y1, function(mx, my)
    if not mx or not my then return end
    local u, v = (mx * 2 - 0.5 - W / 2) * mp, ((my - Y0) * 3 + 2 - H / 2 - 0.5) * mp
    local wx, wz = round(cx + u * cs - v * sn), round(cz + u * sn + v * cs)
    if EZ.zn then return EZ.znTap(wx, wz) end
    local tp = EZ.mTap; EZ.mTap = { mx, my }
    if EZ.ms and tp and tp[1] == mx and tp[2] == my then EZ.mc = { EZ.ms.x, EZ.ms.z, mp }; EZ.mTap = nil; return "THE MAP IS CENTRED THERE" end      -- the same place tapped twice
    local best, bd = nil, (4 * mp) ^ 2      -- a finger is not that exact: what stands within two cells is meant
    for _, p in ipairs(trip) do if p.id then local d = (p.x - wx) ^ 2 + (p.z - wz) ^ 2; if d < bd then bd, best = d, { kind = "stop", id = p.id, name = p.name, x = p.x, z = p.z } end end end
    for _, a in ipairs(apts) do local d = (a.x - wx) ^ 2 + (a.z - wz) ^ 2; if d < bd then bd, best = d, { kind = "apt", name = a.apt, x = a.x, z = a.z } end end
    if not best and not own[my * 64 + mx] and pc and abs(mx - pc) <= 1 and my == pr then EZ.ms = { kind = "me", name = "YOUR PLANE", x = S.x, z = S.z }; return end
    local zn = not best and not own[my * 64 + mx] and EZ.znAt(wx, wz)
    EZ.ms = best or own[my * 64 + mx] or zn and { kind = "zone", id = zn.n, name = zn.n, x = wx, z = wz } or { kind = "spot", name = "THIS POINT", x = wx, z = wz }
  end, nil, "map" }
  return mp
end
function EZ.mapPut(t, out, x)
  for r, l in pairs(out) do t.setCursorPos(x, r)
    if t.blit then t.blit(l[1], l[2], l[3])
    else for i = 1, #l[1] do t.setTextColor(2 ^ tonumber(l[2]:sub(i, i), 16)); t.setBackgroundColor(2 ^ tonumber(l[3]:sub(i, i), 16)); t.write(l[1]:sub(i, i)) end end end
end
-- the small map beside every page: the same picture as the big one. Worked out anew once a second, or when something was tapped
function EZ.mapSmall(t)
  local c, k = EZ.sm, table.concat({ tostring(EZ.sz), tostring(EZ.mUp), tostring(PLAN.dest), #PLAN.wps, tostring(S.onGround), M.lat }, " ")
  if not c or c.k ~= k or abs(ezNow() - c.t) > 1 then
    c = { k = k, t = ezNow() }; c.l, c.own = EZ.mapDraw(t, EZ.mapTrip(), aptList(), aptOf(PLAN.dest), 27, 51, 9, true); c.l[3] = nil; EZ.sm = c end
  EZ.mapPut(t, c.l, 27)
end
-- no-fly zones: drawn on the map with taps (EZ.zn = the one being drawn), or typed on the page ZONES (EZ.zf)
function EZ.znAll() local L = {}; local z = EZ.zn; for _, q in ipairs(A.FR.nfL or {}) do if not (z and z.old == q.n) then L[#L + 1] = q end end; if z then L[#L + 1] = z end; return L end
function EZ.znMid(q) if not q.p then return q.x, q.z end; local x, z = 0, 0; for _, w in ipairs(q.p) do x, z = x + w[1], z + w[2] end; return x / max(#q.p, 1), z / max(#q.p, 1) end
function EZ.znTxt(q) return (q.p and #q.p .. " corners" or "circle, radius " .. kmTxt(q.r)) .. (q.top and ", up to Y " .. q.top or ", any height") .. (q.off and " (OFF)" or "") end
function EZ.znAt(x, z)      -- the zone over a place on the map, also one that is switched off
  for i = #(A.FR.nfL or {}), 1, -1 do local q = A.FR.nfL[i]; local a = q.p and { p = q.p, x0 = -1e9, x1 = 1e9, z0 = -1e9, z1 = 1e9 } or { x = q.x, z = q.z, r2 = q.r * q.r, x0 = -1e9, x1 = 1e9, z0 = -1e9, z1 = 1e9 }; if A.FR.nfIn(a, x, z) then return q end end end
function EZ.znOpen(q, new) local z = { n = q.n, x = q.x, z = q.z, r = q.r, top = q.top, off = q.off, old = not new and q.n or nil }; if q.p then z.p = {}; for i, w in ipairs(q.p) do z.p[i] = { w[1], w[2] } end end
  EZ.zn = z; EZ.tab = "map"; EZ.scr = nil; EZ.ms = nil; local v = EZ.mv; if v and not EZ.mc then EZ.mc = { v.cx, v.cz, v.mp } end      -- (the map must not move under the finger)
  if not new then local x, y = EZ.znMid(q); EZ.mc = { x, y, max(v and v.mp or 40, (q.r or 1500) / 14) }; EZ.mz = nil end end
function EZ.znTap(x, z)
  local q = EZ.zn; if q.p then if #q.p >= 40 then return "NOT MORE THAN 40 CORNERS" end; q.p[#q.p + 1] = { x, z }; return #q.p < 3 and "CORNER " .. #q.p .. ". TAP THE NEXT ONE" or #q.p .. " CORNERS. MORE, OR SAVE" end
  q.x, q.z = x, z; return "ITS CENTRE IS HERE NOW" end
function EZ.znSave(q, old)
  local e, ok = A.FR.nfPut(q, old); if ok then EZ.zn = nil; EZ.mc, EZ.mz, EZ.mAuto = nil, nil, nil end; return e end
function EZ.znBar(t, y)
  local q = EZ.zn; fill(t, 1, y, 51, y, colors.black); tx(t, 2, y, ((q.n or "NEW ZONE") .. ": " .. EZ.znTxt(q)):sub(1, 49), colors.yellow, colors.black)
  local b = {}
  if q.p then b[1] = { "UNDO", colors.gray, nil, function() if #q.p == 0 then return "NO CORNER YET: TAP THE MAP" end; table.remove(q.p); return #q.p .. " CORNERS" end }
    b[2] = { "CIRCLE", colors.blue, nil, function() if #q.p > 0 then local x, z = EZ.znMid(q); q.x, q.z = round(x), round(z) end; q.r = q.r or 1000; if not q.x then q.x, q.z = round(S.x), round(S.z) end; q.p = nil; return "A CIRCLE: TAP THE MAP TO MOVE IT" end }
  else local st = q.r < 1000 and 100 or q.r < 3000 and 250 or q.r < 10000 and 1000 or 2500
    b[1] = { "SMALLER", colors.gray, nil, function() q.r = max(100, q.r - st); return "RADIUS " .. kmTxt(q.r) end }; b[2] = { "BIGGER", colors.gray, nil, function() q.r = min(30000, q.r + st); return "RADIUS " .. kmTxt(q.r) end }
    b[3] = { "CORNERS", colors.blue, nil, function() q.p = {}; return "TAP THE CORNERS ON THE MAP, ONE AFTER ANOTHER" end } end
  b[#b + 1] = { "HEIGHT", colors.blue, nil, function() local g = CFG.groundY or 63; local L = { g + 50, g + 100, g + 150, g + 200, g + 300 }; local n; for _, v in ipairs(L) do if v > (q.top or -1e9) and v < (CFG.ceiling or 300) + 50 then n = v; break end end; if q.top == nil then n = L[1] end
    q.top = n and round(n) or nil; return q.top and "IT ENDS AT Y " .. q.top .. ": FLYING HIGHER IS ALLOWED" or "NO FLYING THERE AT ANY HEIGHT" end }
  b[#b + 1] = { "SAVE", colors.green, nil, function() return EZ.znSave(q, q.old) end }
  b[#b + 1] = { "CANCEL", colors.gray, nil, function() EZ.zn = nil; EZ.mc, EZ.mz, EZ.mAuto = nil, nil, nil; return "NOT CHANGED" end }
  bottom(t, b)
end
function EZ.scrZones(t)
  tx(t, 2, 3, "NO-FLY ZONES", colors.cyan, colors.black)
  local f = EZ.zf
  if f then      -- a circle by numbers
    local function lab(x, y, s) tx(t, x, y, s, colors.lightGray, colors.black) end
    lab(2, 5, "Name"); EZ.fld(t, f, "name", 10, 5, 9); lab(2, 7, "Centre X"); EZ.fld(t, f, "x", 12, 7, 8); lab(2, 8, "Centre Z"); EZ.fld(t, f, "z", 12, 8, 8)
    lab(2, 10, "Radius m"); EZ.fld(t, f, "r", 12, 10, 8); lab(2, 11, "Up to Y"); EZ.fld(t, f, "y", 12, 11, 8); lab(2, 12, "empty: any height"); lab(2, 14, "Other shapes: tap them"); lab(2, 15, "on the MAP.")
    btn(t, 20, 5, 25, 5, "HERE", colors.gray, colors.white, function() f.x, f.z = tostring(round(S.x)), tostring(round(S.z)) end)
    bottom(t, { { "BACK", colors.gray, nil, function() EZ.zf = nil end }, { "SAVE", colors.green, nil, function()
      if not (tonumber(f.x) and tonumber(f.z) and tonumber(f.r)) then f.focus = not tonumber(f.x) and "x" or not tonumber(f.z) and "z" or "r"; EZ.padOff = nil; return "TYPE X, Z AND THE RADIUS" end
      local e, ok = A.FR.nfPut({ n = f.name, x = tonumber(f.x), z = tonumber(f.z), r = tonumber(f.r), top = tonumber(f.y) }); if ok then EZ.zf = nil end; return e end } }); return
  end
  local L, per = A.FR.nfL or {}, 4; local all = #L; L = EZ.find(t, "zones", L, function(q) return q.n end); pager(t, #L, per)
  for k = 1, per do local q = L[EZ.pg * per + k]; local y = 2 + k * 3
    if q then btn(t, 2, y, 19, y + 1, "", colors.gray, colors.white, function() EZ.ms = nil; EZ.znOpen(q) end); EZ.hits[#EZ.hits][6] = "CHANGE " .. q.n
      tx(t, 3, y, q.n .. (q.p and " " .. #q.p .. " corn." or " r " .. kmTxt(q.r)), q.off and colors.lightGray or colors.white, colors.gray); tx(t, 3, y + 1, q.top and "up to Y " .. q.top or "any height", colors.lightGray, colors.gray)
      btn(t, 21, y, 25, y + 1, q.off and "OFF" or "ON", q.off and colors.gray or colors.red, q.off and colors.lightGray or colors.white, function() F.cmd("zone " .. q.n .. (q.off and " on" or " off")); return tostring(M.msg) end); EZ.hits[#EZ.hits][6] = "SWITCH " .. q.n end end
  if all == 0 then for i, l in ipairs({ "Places it must not fly", "over, for example guns.", "It flies round them.", "", "Tap the map where one", "is, then NO-FLY ZONE." }) do tx(t, 2, 4 + i, l, colors.white, colors.black) end end
  bottom(t, { { "BACK", colors.gray, nil, function() EZ.scr = nil; EZ.tab = "map" end }, { "DRAW ON MAP", colors.blue, nil, function() EZ.scr = nil; EZ.tab = "map"; EZ.znOpen({ x = round(EZ.mv and EZ.mv.cx or S.x), z = round(EZ.mv and EZ.mv.cz or S.z), r = 500 }, true); return "TAP THE MAP WHERE IT IS" end },
    { "TYPE NUMBERS", colors.blue, nil, function() EZ.zf = { name = "", x = "", z = "", r = "", y = "", focus = "x", zone = true }; EZ.padOff = nil end } })
end
function EZ.scrMap(t)
  local trip = EZ.mapTrip(); local apts = aptList(); local rwD, here = PLAN.dest and APTS[PLAN.dest], PLAN.dest and aptOf(PLAN.dest); local Y1 = 15
  local mp = EZ.mapDraw(t, trip, apts, here, 1, 51, Y1)
  local fol = EZ.mz and not EZ.mc
  btn(t, 47, 3, 51, 3, "+", colors.blue, colors.white, function() return EZ.mapZoom(1) end); EZ.hits[#EZ.hits][6] = "ZOOM IN"
  btn(t, 47, 5, 51, 5, "-", colors.blue, colors.white, function() return EZ.mapZoom(-1) end); EZ.hits[#EZ.hits][6] = "ZOOM OUT"
  btn(t, 46, 7, 51, 7, "FOLLOW", fol and colors.gray or colors.blue, colors.white, function() if fol then return "THE MAP FOLLOWS THE PLANE ALREADY" end; EZ.mapFollow(); return "THE MAP FOLLOWS THE PLANE" end)
  btn(t, 47, 9, 51, 9, "ALL", (EZ.mz or EZ.mc) and colors.blue or colors.gray, colors.white, function() local on = EZ.mz or EZ.mc; EZ.mz, EZ.mc, EZ.mAuto = nil, nil, nil; return not on and "THE WHOLE TRIP IS ON THE MAP ALREADY" or nil end)
  for _, a in ipairs(EZ.PAN) do btn(t, a[1], a[2], a[1] + 2, a[2], a[3], colors.gray, colors.white, function() EZ.mapPan(a[4] * 30, a[5] * 15) end); EZ.hits[#EZ.hits][6] = a[6] end
  btn(t, 47, 11, 51, 11, EZ.mUp and "NOSE" or "N \24", colors.gray, colors.white, function() EZ.mUp = not EZ.mUp; EZ.mAuto = nil; return EZ.mUp and "THE NOSE POINTS UP ON THE MAP" or "NORTH IS UP ON THE MAP" end); EZ.hits[#EZ.hits][6] = "TURN MAP"
  btn(t, 47, 13, 51, 13, "ZONES", colors.blue, colors.white, function() if EZ.zn then return "FIRST SAVE OR CANCEL THIS ZONE" end; EZ.scr = "zones"; EZ.pg = 0; EZ.zf = nil end); EZ.hits[#EZ.hits][6] = "NO-FLY ZONES"
  if EZ.zn then return EZ.znBar(t, Y1) end
  -- below: what was tapped and what can be done with it, or where the trip goes
  local s = EZ.ms
  if s and s.kind == "stop" then local ok; for _, w in ipairs(PLAN.wps) do ok = ok or w.id == s.id end; if not ok then EZ.ms = nil; s = nil end end
  local zq = s and s.kind == "zone" and A.FR.nfFind(s.id); if s and s.kind == "zone" and not zq then EZ.ms = nil; s = nil end
  if zq then
    fill(t, 1, Y1, 51, Y1, colors.black); tx(t, 2, Y1, (zq.n .. "  no-fly " .. EZ.znTxt(zq)):sub(1, 49), zq.off and colors.lightGray or colors.red, colors.black)
    bottom(t, { { "CHANGE IT", colors.blue, nil, function() EZ.ms = nil; EZ.znOpen(zq) end },
      { zq.off and "SWITCH ON" or "SWITCH OFF", colors.gray, nil, function() F.cmd("zone " .. zq.n .. (zq.off and " on" or " off")); return tostring(M.msg) end },
      { ezArmed("zdel") and "TAP AGAIN" or "DELETE", ezArmed("zdel") and colors.orange or colors.red, nil, function() if not ezArm("zdel") then return "DELETES ZONE " .. zq.n .. ". TAP AGAIN" end; F.cmd("zone " .. zq.n .. " del"); EZ.ms = nil; return tostring(M.msg) end },
      { "CLOSE", colors.gray, nil, function() EZ.ms = nil end } }); return
  end
  if s and s.kind == "me" then
    fill(t, 1, Y1, 51, Y1, colors.black); tx(t, 2, Y1, fmt("YOUR PLANE  X %d Z %d  Y %d", round(S.x), round(S.z), round(S.y)), colors.yellow, colors.black)
    bottom(t, { { "ICON: " .. (EZ.icon or "ARROW"), colors.blue, nil, EZ.iconNext }, { "CLOSE", colors.gray, nil, function() EZ.ms = nil end } }); EZ.hits[#EZ.hits - 1][6] = "MAP ICON"; return
  end
  if s then
    local bad = s.kind == "apt" and aptBad(s.name)
    local d = dist(s.x, s.z)
    fill(t, 1, Y1, 51, Y1, colors.black); tx(t, 2, Y1, (("%s  %s %s  %s"):format(s.name, kmTxt(d), EZ.dirTo(s.x, s.z), bad and ("cannot land: " .. bad) or s.kind == "apt" and EZ.way(s.name, d) or fmt("X %d Z %d", s.x, s.z) .. (A.FR.hGr and A.FR.hGr(s.x, s.z) and "  GND " .. A.FR.hGr(s.x, s.z) or ""))):sub(1, 49), bad and colors.red or colors.orange, colors.black)
    local b = {}
    if s.kind == "apt" then
      local at = s.name == hereApt(); if s.name == here and not (at and EZ.round ~= PLAN.dest) then b[1] = { "LANDING", colors.blue, nil, function() EZ.ms = nil; EZ.tab = "route"; EZ.scr = "land"; EZ.pg = 0 end }
      else b[1] = { ezArmed("mgo") and "TAP AGAIN" or at and "ROUND TRIP" or "FLY HERE", ezArmed("mgo") and colors.orange or colors.green, nil, function()
        if not S.onGround and not ezArm("mgo") then return "CHANGES THE F-PLN. TAP AGAIN TO FLY TO " .. s.name end
        ezGo(s.name); if PLAN.dest and aptOf(PLAN.dest) == s.name then EZ.ms = nil; if S.onGround then return "F-PLN TO " .. s.name .. ": TAKE OFF IS ON FLY" end end end } end
      b[#b + 1] = { "OVERFLY IT", colors.blue, nil, function() return EZ.mapAdd(s.x, s.z, genName(s.name:sub(1, 5))) end }
    elseif s.kind == "stop" then
      b[1] = { "REMOVE WPT", colors.red, nil, function() local e = easyEdit(function(P2) for i, w in ipairs(P2.wps) do if w.id == s.id then table.remove(P2.wps, i); break end end end); EZ.ms = nil; return type(e) == "string" and e or "REMOVED " .. tostring(s.name) end }
      b[2] = { "EDIT WPT", colors.blue, nil, function() EZ.ms = nil; EZ.tab = "route"; EZ.scr = "stop"; EZ.stop = s.id end }
    else b[1] = { "ADD WPT HERE", colors.green, nil, function() return EZ.mapAdd(s.x, s.z) end }
      b[2] = { "NO-FLY ZONE", colors.red, nil, function() EZ.ms = nil; EZ.znOpen({ x = s.x, z = s.z, r = clamp(round(mp * 6 / 100) * 100, 200, 2000) }, true); return "SET ITS SIZE, OR TAP CORNERS FOR ANY SHAPE" end } end
    b[#b + 1] = { "CENTER", colors.gray, nil, function() EZ.mc = { s.x, s.z, mp }; EZ.ms = nil end }
    b[#b + 1] = { "CLOSE", colors.gray, nil, function() EZ.ms = nil end }
    bottom(t, b); return
  end
  local act = trip[1]
  local function row(yy, l, v, col) tx(t, 2, yy, l, colors.lightGray, colors.black); tx(t, 9, yy, v:sub(1, 42), col or colors.white, colors.black) end
  if A.FR.em then row(17, "NEXT", "forced landing straight ahead", colors.red)
  elseif not S.onGround and act and (M.lat == "LNAV" or M.lat == "LOC") then
    local d = NAV.wpDist or dist(act.x, act.z); local s2 = A.FR.rt(d / max(S.gs or S.V, 5))
    if M.hold and act.hold and act.hold.orb then row(17, "NEXT", "round " .. (M.hold.lap or 0) + 1 .. (act.hold.laps and " of " .. act.hold.laps or "") .. " about " .. tostring(act.name), colors.purple) else
    row(17, "NEXT", fmt("%s  %s  in %d:%02d", act.app and (act.name == PLAN.dest and "runway" or "final approach") or tostring(act.name):sub(1, 9), kmTxt(d), floor(s2 / 60), floor(s2 % 60)), colors.lime) end
  elseif S.onGround then row(17, "NEXT", trip[1] and "tap TAKE OFF on FLY" or #apts == 0 and "AIRPORTS: save your runway" or "tap an airport to fly there", colors.lightGray)
  else row(17, "NEXT", M.ap and "flies the selected HDG" or "manual flight", colors.orange) end
  local rem = not A.FR.em and routeRemaining() or nil
  row(18, "TO", A.FR.em and "the open ground ahead" or rwD and (here .. " runway " .. rwyNm(PLAN.dest) .. (rem and "  " .. kmTxt(rem) .. (M.hold and "" or "  " .. mins(rem, F.ROUTE())) or "")) or EZ.lst() and (tostring(EZ.lst().name) .. "  " .. EZ.patTx(EZ.lst()) .. ", runway later"):sub(1, 42) or "no destination yet", (rwD or EZ.lst()) and not A.FR.em and colors.lime or colors.orange)
  local h = round(S.hdg or 0) % 360
  row(19, "YOU", fmt("X %d Z %d  %03d %s", round(S.x), round(S.z), h, DIRS[floor((h + 22.5) / 45) % 8 + 1]) .. (S.onGround and "" or fmt("  %d m up", round(S.ra or 0))))
end

-- the modes that are active now, as on an airliner's display: AP, thrust, sideways, up and down
function EZ.fma()
  if S.onGround and M.phase ~= "TAKEOFF" then return M.auto and "AP" or "" end
  if not M.ap then return "MANUAL" .. (M.athr == "SPD" and " SPD" or "") end
  local a = (M.athr == "TOGA") and "TOGA" or (M.athr == "SPD") and "SPD" or (M.athr == "IDLE") and "IDLE" or "THR"
  local l = M.hold and "HOLD" or M.lat
  local v = (M.vert == "VNAV") and (M.vph or "VNAV") or (M.vert == "GS") and "G/S" or (M.vert == "FPA" or M.vert == "TO") and "CLB" or M.vert
  return ("AP " .. a .. " " .. l .. " " .. v):sub(1, 19)
end
local function renderEasy(t)
  if t.setPaletteColor and not EZ.pal then for c, v in pairs(EZPAL) do t.setPaletteColor(c, v) end; EZ.pal = true end
  EZ.hits = {}
  t.setBackgroundColor(colors.black); t.clear()
  -- top bar
  fill(t, 1, 1, 51, 1, colors.gray)
  btn(t, 1, 1, 3, 1, "?", colors.blue, colors.white, EZ.help); EZ.hits[#EZ.hits] = { 1, 1, 13, 1, EZ.help, "HELP" }; tx(t, 4, 1, "PROTOPILOT", colors.cyan, colors.gray)
  local right = S.onGround and (hereApt() and ("AT " .. hereApt()) or "ON GROUND") or fmt("%dm RA %dm/s", round(S.ra or 0), round(S.V))
  local lg = A.FR.lg; local run = lg and lg.left
  if run then      -- shown on every page: it only counts while this is on the screen, and nobody is typing
    right = "TAKES OFF IN " .. math.ceil(lg.left) .. " s"
    if EZ.lgS ~= lg then EZ.lgS = lg; if not EZ.typing() then EZ.tab = "fly"; EZ.scr = nil end end
    if not EZ.typing() then A.FR.lgSeen = S.clk end
  end
  local al = not run and A.FR.ao and A.FR.ao.mods.airline; al = al and al.left and al.left()      -- the airline add-on counts down to its next takeoff
  if al and al > 0 then right = "TAKES OFF IN " .. math.ceil(al) .. " s" end
  tx(t, 51 - #right, 1, right, (run or al and al > 0) and colors.orange or colors.lightGray, colors.gray)
  local fma = EZ.fma(); if #fma > 0 then tx(t, 15, 1, fma, (M.auto or M.ap) and colors.lime or colors.orange, colors.gray) end
  -- the small map on the right; a tap opens the big one (the top row changes the zoom)
  local big = EZ.tab == "map" and not EZ.scr
  if not big then
    EZ.mapSmall(t)
    EZ.hits[#EZ.hits + 1] = { 27, 3, 51, 9, function(mx, my) EZ.tab = "map"; EZ.scr = nil; EZ.ms = mx and my and my > 3 and EZ.sm and EZ.sm.own[my * 64 + mx] or nil end, "BIG MAP" }      -- (a name was tapped: chosen there at once)
    fill(t, 27, 3, 51, 3, colors.black); tx(t, 27, 3, "BIG MAP \26", colors.cyan, colors.black); tx(t, 38, 3, EZ.mUp and "NOSE" or "N \24", colors.lightGray)
    local z = EZ.sz and round(RANGES[EZ.sz] / 1000) .. "k\18" or "ALL\18"; tx(t, 51 - #z, 3, z, colors.lightGray)      -- ALL = the whole trip; each tap the next distance
    EZ.hits[#EZ.hits + 1] = { 44, 3, 51, 3, function() EZ.sz = (EZ.sz or 0) + 1; if EZ.sz > #RANGES then EZ.sz = nil end; return EZ.sz and "SMALL MAP: " .. round(RANGES[EZ.sz] / 1000) .. " km ROUND THE PLANE" or "SMALL MAP: THE WHOLE TRIP" end, "SMALL MAP ZOOM" }
  end
  pcall(ezStats, t); if big then fill(t, 1, 3, 51, 19, colors.black) end
  -- left: the screen for the moment
  EZ.fndS = nil; local scr = EZ.scr; EZ.scr0 = scr; if scr == "help" and not EZ.hb then EZ.scr = nil; scr = nil end
  local tab = EZ.tab or "fly"
  do
    local cur = (scr == "more" or scr == "log" or scr == "msgs" or scr == "extra" or scr == "drive") and "more" or tab
    if scr == "help" then local q = EZ.hb.scr; if q == "more" or q == "log" or q == "msgs" or q == "extra" or q == "drive" then cur = "more" end end
    if scr == "app" or scr == "auto" or scr == "app2" or scr == "drill" or scr == "flaps" or scr == "ctl" or scr == "ctnum" then cur = "perf" elseif scr == "trips" or scr == "saveas" then cur = "more" end
    local x = 1
    for _, tb in ipairs({ { "fly", "FLY" }, { "map", "MAP" }, { "route", "FPLN" }, { "places", "AIRPORTS" }, { "perf", "PERF" }, { "plane", "PLANE" }, { "more", "MORE" } }) do
      local w = #tb[2] + 2
      btn(t, x, 2, x + w - 1, 2, tb[2], (cur == tb[1]) and colors.cyan or colors.gray, (cur == tb[1]) and colors.black or colors.white, function()
        EZ.pg = 0
        if tb[1] == "more" then EZ.scr = "more" else EZ.tab = tb[1]; EZ.scr = nil end; EZ.apId, EZ.apB, EZ.abB, EZ.bk = nil, nil, nil, nil
      end)
      x = x + w + 1
    end
  end
  if A.FR.vt and A.FR.vt.page(t, EZ.kit, scr, tab) then      -- (straight up and down: pp_vert.lua)
  elseif scr == "rwy" and EZ.form then scrRwy(t)
  elseif scr == "apt" then EZ.scrApt(t)
  elseif scr == "auto" then scrAuto(t)
  elseif scr == "rules" then scrRules(t)
  elseif scr == "air" then scrAir(t)
  elseif scr == "stops" then scrStops(t)
  elseif scr == "trips" then scrTrips(t)
  elseif scr == "stop" then scrStop(t)
  elseif scr == "dial" and tab == "fly" then EZ.scrDial(t)
  elseif scr == "abort" then EZ.scrAbort(t)
  elseif scr == "circ" then EZ.scrCirc(t)
  elseif scr == "legs" then EZ.scrLegs(t)
  elseif scr == "legadd" then EZ.scrLegAdd(t)
  elseif scr == "land" then EZ.scrLand(t)
  elseif scr == "app" then EZ.scrApp(t)
  elseif scr == "app2" then EZ.scrApp2(t)
  elseif scr == "drill" then EZ.scrDrill(t)
  elseif scr == "flaps" then EZ.scrFlaps(t)
  elseif scr == "ctl" then EZ.scrCtl(t)
  elseif scr == "ctnum" then EZ.scrCtNum(t)
  elseif scr == "hill" then EZ.scrHill(t)
  elseif scr == "tline" then EZ.scrLine(t)
  elseif scr == "zones" then EZ.scrZones(t)
  elseif scr == "data" then EZ.scrData(t)
  elseif scr == "saveas" and EZ.sv then EZ.scrSaveAs(t)
  elseif scr == "spot" and EZ.spot then EZ.scrSpot(t)
  elseif scr == "log" then EZ.scrLog(t)
  elseif scr == "ext" or tostring(scr):sub(1, 4) == "ext:" then EZ.scrExt(t, tostring(scr):match("^ext:(%w+)"))
  elseif scr == "msgs" then EZ.scrMsgs(t)
  elseif scr == "extra" then EZ.scrExtra(t)
  elseif scr == "fuel" then EZ.scrFuel(t)
  elseif scr == "screens" then EZ.scrMons(t)
  elseif scr == "over" then EZ.scrOver(t)
  elseif scr == "ml" then EZ.scrMl(t)
  elseif scr == "jy" then EZ.scrJoy(t)
  elseif A.FR.mn and S.onGround and (M.phase == "MANUAL" or M.phase == "PARKED" and not A.FR.last) and not scr and tab == "fly" then EZ.scrGnd(t)
  elseif scr == "drive" or ((A.FR.drv or S.onGround and M.phase == "MANUAL") and not scr and tab == "fly") then EZ.scrDrive(t)
  elseif scr == "check" then scrCheck(t)
  elseif scr == "help" then EZ.scrHelp(t)
  elseif scr == "more" then scrMore(t)
  elseif tab == "map" then EZ.scrMap(t)
  elseif tab == "route" then scrRoute(t)
  elseif tab == "places" then scrPlaces(t)
  elseif tab == "plane" then scrPlane(t)
  elseif tab == "perf" then ((EZ.pf == "vert") and EZ.scrVert or (EZ.pf == "to") and EZ.scrTo or (EZ.pf == "app") and EZ.scrApp or EZ.scrSpeeds)(t)
  elseif scr == "pickrw" then EZ.scrPickRw(t)
  elseif scr == "pick" then scrPick(t, S.onGround and "DESTINATION?" or "DIVERT TO?", true)
  elseif S.onGround and M.phase == "PARKED" and A.FR and A.FR.last and not A.FR.lg and (EZ.round ~= PLAN.dest or not PLAN.dest) then scrCard(t)
  elseif S.onGround then
    local arrived = PLAN.dest and APTS[PLAN.dest] and hereApt() == aptOf(PLAN.dest)
    if M.phase ~= "PARKED" and M.phase ~= "MANUAL" and M.phase ~= "TAXI" then
      tx(t, 2, 3, (M.phase == "TAKEOFF") and "TAKEOFF ROLL" or (M.phase == "ROLLOUT" and (M.td and "LANDED - ROLLOUT" or "ROLLOUT")) or (M.phase == "CHECK" and "FLIGHT CONTROL CHECK") or M.phase, colors.cyan, colors.black)
      tx(t, 2, 5, "SPEED", colors.lightGray); tx(t, 9, 5, round(S.V) .. " m/s", colors.white)
      local _, _, left = A.rwyUnder(40, 40); local to = M.phase == "TAKEOFF"
      if M.phase ~= "CHECK" then
        local vr = to and (A.FR.first and CFG.Vmo or CFG.Vr) or CFG.Vapp or 88; bar(t, 2, 10, 24, S.V / max(vr, 1), colors.lime, colors.gray)
        tx(t, 2, 11, to and (A.FR.first and "lifts off when it can" or fmt("lifts off at %d m/s", round(vr))) or "brakes by itself", colors.lightGray, colors.black)
        if left then tx(t, 2, 13, fmt("%d m of runway left", max(0, round(left))), colors.white, colors.black) end
      else tx(t, 2, 7, "It moves every control", colors.lightGray, colors.black); tx(t, 2, 8, "and stops by itself.", colors.lightGray) end
      t.setBackgroundColor(colors.black)
      if M.phase == "TAKEOFF" and (M.flex or M.toMix) then tx(t, 2, 6, "THRUST", colors.lightGray); tx(t, 9, 6, M.flex and "FLEX " .. A.FR.toPct(M.toX) .. " %" or "FULL (TOGA)", M.flex and colors.lime or colors.yellow) end
      if M.phase == "TAKEOFF" and (not M.rotate or A.FR.first) and A.FR.canStop() then      -- one tap: there are only seconds for it
        if A.LV and A.LV.ok and not A.LV.ro then tx(t, 2, 7, "To stop: the red button,", colors.lightGray); tx(t, 2, 8, "or pull the thrust lever.", colors.lightGray) end
        bottom(t, { { "REJECT TAKEOFF", colors.red, nil, function() F.cmd("rto"); return (M.phase == "ROLLOUT") and "TAKEOFF REJECTED" or "TOO LATE TO STOP: IT TAKES OFF" end },
          M.flex and { "TOGA", colors.blue, nil, function() F.cmd("toga"); return "FULL THRUST" end } or nil })
      elseif M.phase == "TAKEOFF" then tx(t, 2, 7, "Rotate: lifting off.", colors.lightGray)
      elseif A.FR.roTaxi() then      -- off the runway without stopping first: by hand, or by taps without a typewriter
        bottom(t, { { "TAXI", colors.green, nil, function() if not A.FR.roTaxi() then return end; F.cmd("taxi"); if M.phase ~= "MANUAL" and M.phase ~= "TAXI" then return tostring(M.msg) end; EZ.go("drive")
          if A.FR.mn then EZ.scr = nil end; return M.phase == "MANUAL" and "A AND D STEER. THRUST + KEEPS IT ROLLING" or "ROLLS SLOWLY: STEER WITH LEFT AND RIGHT" end } })
      elseif M.phase == "ROLLOUT" and not M.roNeutral then tx(t, 2, 14, fmt("TAXI: below %d m/s", round(CFG.taxiVmax)), colors.lightGray, colors.black) end
    elseif PLAN.dest and (not arrived or EZ.round == PLAN.dest) or EZ.lst() then scrReady(t)
    else
      scrPick(t, "DESTINATION?", false, arrived and "Welcome to " .. aptOf(PLAN.dest) .. "!" or nil)
    end
  else scrFly(t) end
  if not EZ.fndS then EZ.fnd = nil end      -- another page: the search is over
  EZ.pad(t)
  -- message row: a danger first, then the answer to the last tap, then what else the computer has to say
  local m, bg, fg = (EZ.toast and ezNow() - EZ.toastT < (EZ.arm and EZ.toastT - EZ.armT < 1 and EZ.toastT >= EZ.armT and 10 or 6)) and EZ.toast or nil, colors.black, colors.orange
  local w, lv; if A.FR and A.FR.say then w, lv = A.FR.say() end
  if w and (lv == 3 or not m) then m = w; if lv == 3 then bg, fg = colors.red, colors.white elseif lv == 1 then fg = colors.lightBlue end end
  if not m and EZ.grey() then
    local mon; for _, r in ipairs(A.FR.mons or {}) do mon = mon or r.touch end
    m = floor(ezNow() / 5) % 2 == 0 and "THIS COMPUTER TAKES NO CLICKS: ARROW KEYS + ENTER" or mon and "OR TOUCH THE BIG MONITOR" or "BETTER: ADVANCED COMPUTER OR 3x2 ADVANCED MONITOR"
  end
  if m and #m > 49 then local L = EZ.wrap(m, 46); m = L[floor((ezNow() - (m == EZ.toast and EZ.toastT or 0)) / 3) % #L + 1] .. ((#L > 1) and " .." or "") end      -- too long for the line: one part after the other
  if m then fill(t, 1, 16, 51, 16, bg); tx(t, 2, 16, m:sub(1, 49), fg, bg) end
  if EZ.grey() then local _, h = EZ.selNow(); if h then local y = floor((h[2] + h[4]) / 2)
    tx(t, max(h[1] - 1, 1), y, "\16", colors.black, colors.white); tx(t, min(h[3] + 1, 51), y, "\17", colors.black, colors.white) end end
end
-- what the second tap does, for the buttons that say nothing themselves
EZ.ASK = { to = "SURE? IT TAKES OFF, FLIES AND LANDS BY ITSELF", man = "SURE? AUTOPILOT OFF: YOU FLY WITH W A S D", ga = "SURE? IT BREAKS OFF THE LANDING AND CLIMBS",
  del = "SURE? THIS AIRPORT AND ITS RUNWAY ARE DELETED", gon = "SURE? IT TAKES OFF AT ONCE", clr = "SURE? ALL WAYPOINTS ARE REMOVED", lp = "SURE? THE LEARNED RUNWAY LENGTHS ARE FORGOTTEN" }      -- (the button itself says TAP AGAIN)
local function ezClick(x, y)
  local lg = A.FR.lg; if lg and lg.left then lg.left = max(lg.left, 10) end      -- somebody is using the screen
  for i = #EZ.hits, 1, -1 do
    local h = EZ.hits[i]
    if x >= h[1] and x <= h[3] and y >= h[2] and y <= h[4] then EZ.toast = nil; local n0 = EZ.armN; local e = h[5](x, y); if e == "TOO LATE: ON FINAL APPROACH" then e = M.phase == "AIR" and "TOO LATE: ON FINAL. FIRST TAP HOLD HERE (FLY)" or "TOO LATE: ON FINAL. GO AROUND FIRST (FLY)" end; if type(e) == "string" then ezToast(e)
      elseif EZ.armN ~= n0 and not EZ.toast then ezToast(EZ.ASK[EZ.arm] or tostring(EZ.arm):find("^ad") and "SURE? THIS AIR CURVE IS DELETED" or "SURE?") end; return end
  end
end
function MC.easyButtons() local l = {} for _, h in ipairs(EZ.hits) do if h[6] then l[#l + 1] = h[6] end end return l end
function MC.easyTap(label)
  for _, h in ipairs(EZ.hits) do if h[6] == label then ezClick(h[1], h[2]); return true end end
  return false
end
function MC.easyClick(x, y) ezClick(x, y) end
function MC.easyForm() return EZ.typing() or EZ.form end
function MC.ezReset() EZ.scr = nil; EZ.tab = "fly"; EZ.name = ""; EZ.arm = nil end
function MC.mapView() return EZ.mv end      -- (for tests)
function MC.easyState() return { scr = EZ.scr, toast = EZ.toast, rid = EZ.rid } end
local function ezRestorePalette(t)
  if EZ.pal and t.setPaletteColor and term.nativePaletteColor then
    for c in pairs(EZPAL) do t.setPaletteColor(c, term.nativePaletteColor(c)) end
  end
  EZ.pal = false
end

function MC.render(t)
  if EASY then renderEasy(t); return end
  ezRestorePalette(t)
  t.setBackgroundColor(colors.black); t.clear()
  renderMcdu(t)
  pcall(renderPanel, t)
end

function MC.draw()
  if not win then return end
  win.setVisible(false)
  local ok, e = pcall(MC.render, win)
  win.setVisible(true)
  if not ok then error(e, 0) end
end

-- headless: render into a text buffer and return the 19 screen lines
function MC.dump(full)
  local buf, cx, cy = {}, 1, 1
  for y = 1, 19 do buf[y] = {} for x = 1, 51 do buf[y][x] = " " end end
  local ft = {
    setCursorPos = function(x, y) cx, cy = x, y end,
    write = function(s) s = tostring(s); for i = 1, #s do if buf[cy] and cx >= 1 and cx <= 51 then buf[cy][cx] = s:sub(i, i) end; cx = cx + 1 end end,
    blit = function(s) for i = 1, #s do if buf[cy] and cx >= 1 and cx <= 51 then buf[cy][cx] = s:sub(i, i) end; cx = cx + 1 end end,
    setTextColor = function() end, setBackgroundColor = function() end, clear = function() end, setPaletteColor = function() end,
  }
  MC.render(ft)
  local out = {}
  for y = 1, 19 do out[y] = table.concat(buf[y]):sub(1, (full or EASY) and 51 or 26) end
  return out
end

-- ------------------------------------------------------------- input ---
-- a runway got another name (one was built beside it): everything here that means it goes along
function MC.renHook() A.FR.rwyRen = function(map)
  for _, q in ipairs({ { TMPY or {}, "dest" }, { EZ, "round" }, { EZ, "rid" }, { ctx or {}, "rwy" }, { EZ.hq or {}, "id" }, { EZ.form or {}, "id" } }) do local v = map[q[1][q[2]] or ""]; if v then q[1][q[2]] = v end end
end end
function EZ.typing() return (EZ.scr == "rwy" and EZ.form) or (EZ.scr == "hill" and EZ.hq) or (EZ.scr == "spot" and EZ.spot) or (EZ.scr == "zones" and EZ.zf) or (EZ.scr == "saveas" and EZ.sv) or ((EZ.scr == "dial" or EZ.scr == "tline") and EZ.dl and EZ.dl.focus and EZ.dl) or (EZ.extF and EZ.extF.scr == EZ.scr and EZ.extF) or (EZ.fndS and EZ.fnd and EZ.fnd.on and EZ.fnd) or nil end      -- the form that takes the keys
local PAGEKEY = { DIR = "DIR", PROG = "PROG", PERF = "PERF", INIT = "INIT", DATA = "DATA", FPLN = "FPLN", FCU = "FCU" }
function MC.key(k)
  if EASY then
    if EZ.grey() and (k == "NEXT" or k == "PREV" or k == "ENTER" and not EZ.touch) then EZ.selKey(k); return end
    local f = EZ.typing()
    if f and f.find then      -- the search: the arrows still turn the pages
      f.t = ezNow(); if k == "CLR" then f.name = f.name:sub(1, -2); EZ.pg = 0 elseif k == "DEL" then f.name = ""; EZ.pg = 0 elseif k == "ENTER" then f.on = nil
      elseif k == "UP" or k == "PREV" then EZ.pg = EZ.pg - 1 elseif k == "DN" or k == "NEXT" then EZ.pg = EZ.pg + 1 end
      return
    end
    if f then
      f.fresh = nil
      if k == "CLR" then f[f.focus] = f[f.focus]:sub(1, -2)
      elseif k == "ENTER" or k == "NEXT" then f.focus = (f.zone and { name = "x", x = "z", z = "r", r = "y", y = "name" } or f.v and { v = "v" } or f.max and { name = "name" } or f.hill and { x = "y", y = "z", z = "x" } or f.spot and { name = "x", x = "z", z = "name" } or { name = "x1", x1 = "z1", z1 = "x2", x2 = "z2", z2 = "y", y = "name", len = "name" })[f.focus] end
      return
    end
    if k == "CLR" then EZ.name = EZ.name:sub(1, -2) elseif k == "UP" then EZ.pg = EZ.pg - 1 elseif k == "DN" then EZ.pg = EZ.pg + 1 end
    return
  end
  if PAGEKEY[k] then go(PAGEKEY[k]); return end

  if k == "ARPT" then go("FPLN"); scroll = 999; return end
  if k == "UP" then scroll = max(0, scroll - 1); return end
  if k == "DN" then scroll = scroll + 1; return end
  if k == "PREV" or k == "NEXT" then
    if page == "PERF" or page == "FCU" then sub = (sub == 1) and 2 or 1 end
    return
  end
  if k == "CLR" then
    if spMsg then spMsg = nil elseif sp == "" then sp = "CLR" elseif sp == "CLR" then sp = "" else sp = sp:sub(1, -2) end
    return
  end
  if k == "DEL" then spMsg = nil; sp = "CLR"; return end
  if k == "SLASH" then MC.char("/"); return end
  if k == "ENTER" then
    if sp:sub(1, 1) == "/" and #sp > 1 then
      -- verb (and sub-verb) lower case, names/values as typed
      local w = {}
      for x in sp:sub(2):gmatch("%S+") do w[#w + 1] = x end
      if w[1] then w[1] = w[1]:lower() end
      if w[2] and not w[2]:find("/") and not tonumber(w[2]) and (({ ap = 1, athr = 1, spd = 1, rwy = 1, wp = 1, air = 1, land = 1, ground = 1, drill = 1, engcheck = 1, override = 1, flightlog = 1, learning = 1, sound = 1, fastcrz = 1, terrain = 1, flap = 1, fuel = 1, screen = 1 })[w[1]]
        or (w[1] == "hold" and not WPDB[w[2]] and ({ EXIT = 1, HERE = 1, CANCEL = 1, RESUME = 1, OFF = 1 })[w[2]:upper()])) then w[2] = w[2]:lower() end
      local c = table.concat(w, " "); sp = ""
      local ok, e = pcall(F.cmd, c); if not ok then flash(tostring(e):sub(1, 24)) end
    end
    return
  end
  local side, n = k:match("^([LR])(%d)$")
  if side then
    buildModel()   -- always act on the page as it is now (not as last drawn)
    local r = model and model.rows and model.rows[tonumber(n)]
    local fn = r and r["on" .. side]
    if not fn then flash("NOT ALLOWED"); return end
    local s = spMsg and "" or sp
    spMsg = nil
    local ok, res = pcall(fn, s)
    if not ok then flash(tostring(res):gsub("^.-:%d+: ", ""):sub(1, 24))
    elseif res == true then sp = ""
    elseif type(res) == "string" then flash(res) end
  end
end
function MC.char(c)
  if EASY then
    c = c:upper()
    local f = EZ.typing()
    if not f and EZ.fndS and EZ.fnd and c:match("^%w$") then f = EZ.fnd; f.on = true end      -- a list with a search bar: typing is searching
    if f and f.find then f.t = ezNow(); EZ.pg = 0 end
    if f then
      local k = f.focus
      if f.fresh == k and c:match("^[%w-]$") then f[k] = "" end      -- the first key after tapping a field replaces what is in it
      f.fresh = nil
      if k == "name" then if c:match("^%w$") and #f.name < (f.max or 6) then f.name = f.name .. c end
      elseif (c:match("^%d$") or (c == "-" and f[k] == "")) and #f[k] < 7 then f[k] = f[k] .. c end
      return
    end
    if c:match("^[%w]$") and #EZ.name < 7 and EZ.scr == "more" then EZ.name = EZ.name .. c end
    return
  end
  spMsg = nil
  c = c:upper()
  if not c:match("^[%w/%.%+%- ]$") then return end
  if sp == "CLR" then sp = "" end
  if #sp < 60 then sp = sp .. c end
end
function MC.type(s) for i = 1, #s do MC.char(s:sub(i, i)) end end
function MC.lsk(side, n) MC.key(side .. n) end
function MC.state() return { page = page, sub = sub, sp = sp, msg = spMsg and spMsg[1], tmpy = TMPY ~= nil, scroll = scroll } end

function MC.click(x, y)
  if EASY then ezClick(x, y); return end
  if x <= 26 and y >= 2 and y <= 13 then
    MC.key(((x <= 13) and "L" or "R") .. tostring(floor((y - 2) / 2) + 1))
  elseif x <= 26 and y >= 15 and y <= 18 then
    for _, row in ipairs(btns()) do
      if row.y == y then for j = 1, 4 do if x >= BTNX[j] and x < BTNX[j] + 5 then MC.key(row[j][2]) end end end
    end
  elseif x >= 28 and y >= 8 and y <= 17 then
    for i, r in ipairs(RANGES) do if r == mapRange then mapRange = RANGES[i % #RANGES + 1]; return end end
    mapRange = 10000
  end
end

function MC.touch(x, y) EZ.touch = true; MC.click(x, y) end      -- a tap on a monitor (fms.lua, FR.monTouch)
function MC.screen() return win, EZ.pal end      -- the finished page for the monitors, and whether it has its own colours
function MC.event(ev)
  local e = ev[1]
  if e == "mouse_click" or e == "char" or e == "key" then EZ.touch = nil end
  if e == "key" and ev[3] and ev[2] ~= keys.backspace and EASY and EZ.grey() then return end      -- (Enter held down is no TAP AGAIN)
  local big = EASY and EZ.tab == "map" and not EZ.scr
  if (e == "mouse_click" or e == "mouse_drag" or e == "mouse_up") and EZ.mapMouse(e, ev[3], ev[4]) then return end
  if e == "mouse_click" then MC.click(ev[3], ev[4])
  elseif e == "mouse_scroll" and big then EZ.mapWheel(ev[2] > 0 and -1 or 1, ev[3], ev[4])
  elseif big and not EZ.grey() and e == "key" and (ev[2] == keys.up or ev[2] == keys.down or ev[2] == keys.left or ev[2] == keys.right) then local k = ev[2]; EZ.mapPan(k == keys.left and -20 or k == keys.right and 20 or 0, k == keys.up and -10 or k == keys.down and 10 or 0)
  elseif big and e == "char" and (ev[2] == "+" or ev[2] == "-") then EZ.mapZoom(ev[2] == "+" and 1 or -1)
  elseif e == "mouse_scroll" then MC.key(ev[2] > 0 and "DN" or "UP")
  elseif e == "char" then MC.char(ev[2])
  elseif e == "paste" then MC.type(ev[2])
  elseif e == "key" then
    local k = ev[2]
    if k == keys.backspace then MC.key("CLR")
    elseif k == keys.delete then MC.key("DEL")
    elseif k == keys.enter or k == keys.numPadEnter then MC.key("ENTER")
    elseif k == keys.up then MC.key("UP")
    elseif k == keys.down then MC.key("DN")
    elseif k == keys.pageUp or k == keys.left then MC.key("PREV")
    elseif k == keys.pageDown or k == keys.right then MC.key("NEXT")
    end
  end
end

function MC.init(fms, parent)
  F = fms; S, M, NAV, CFG, PLAN, APTS, WPDB, ROUTES, A = F.S, F.M, F.NAV, F.CFG, F.PLAN, F.AIRPORTS, F.WPDB, F.ROUTES, F.api
  MC.renHook()
  if parent then win = window.create(parent, 1, 1, 51, 19, true) end
  local ok, cfg = pcall(function() local f = fs.open("/mcdu_cfg.txt", "r"); local t = textutils.unserialize(f.readAll()); f.close(); return t end)
  if ok and type(cfg) == "table" then EASY = cfg.easy or false; for _, n in ipairs(EZ.ICONS) do if cfg.icon == n then EZ.icon = n end end
  else EASY = CFG.profile ~= nil end          -- a newly set up aircraft starts with the simple screen
  if EZ.grey() then EASY = true end
  go(PLAN.dest and "FPLN" or "INIT")
  return MC
end

return MC
