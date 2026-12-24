-- random craft of the kinds that P.random (mkcraft.lua) does not have: cyclic helicopters, vector multicopters, winged VTOLs, tiltrotors, very small and very large ones
local floor, max, min, sqrt, abs, pi, cos, sin = math.floor, math.max, math.min, math.sqrt, math.abs, math.pi, math.cos, math.sin
return function(P)
  local v, n = P.v, 0
  local function id(k) n = n + 1; return k .. "_x" .. n end
  local AX = function() return { v(0, 1, 0), v(1, 0, 0) } end
  local function side(i, pos, dir, a, both) local t = P.prop(i, pos, dir, 256, both); t.max = a; if both then t.min = -a end; t.vdep = a / 25.6; return t end
  local function rotor(i, pos, F, o) local sails = floor(max(4, (F / 40) ^ (2 / 3))); local t = P.bearing(i, pos, sails, 256, o); local q = F / t.max; t.max = F; t.vdep = t.vdep * q; return t end
  local function swivel(axis, lim, rate, tau, steps) return { axis = axis, from = -lim, to = lim, rate = rate, tau = tau, steps = steps, ctl = { per = id("tilt_adapter"), call = "setTargetAngle", lo = -lim, hi = lim, unit = "deg" } } end
  P.KINDS = { "cyclic", "cyclic2", "vector", "wing", "tiltrotor", "tiny", "huge", "copter", "levelheli" }
  function P.wild(R, kind)
    n = 0; local c
    if kind == "cyclic" or kind == "cyclic2" then      -- one or two rotors on swivel bearings
      local s = R(6, 26); local m = R(0.9, 1.9) * s ^ 1.9 * 1.0; local tw = R(1.35, 2.3); local F = m * 11 * tw; local h = R(0.16, 0.32) * s
      local lim, rate, tau, st = R(8, 20), R(40, 120), R(0.08, 0.2), R() < 0.5 and 15 or 0
      local function rt(i, f, u, F) local a = rotor(i, v(f, 0, u), F); a.tilt = swivel(v(0, 1, 0), lim, rate, tau, st); a.tilt2 = swivel(v(1, 0, 0), lim, rate, tau, st); return a end
      c = { kind = "heli", mass = m, size = { span = max(3, s * R(0.25, 0.5)), length = s, height = max(3, s * R(0.25, 0.4)) }, act = {} }
      if kind == "cyclic" then c.act[1] = rt("main", R(-0.01, 0.01) * s, h, F) else local d = R() < 0.4 and 0 or 0.32 * s; c.act[1] = rt("front", d, h, F / 2); c.act[2] = rt("rear", -d, h * 1.15, F / 2) end
      c.act[#c.act + 1] = side("tail", v(-0.5 * s, 0, 0), v(0, 1, 0), R(0.02, 0.08) * m * 11, true)
    elseif kind == "vector" then      -- 4, 6 or 8 vector nozzles
      local s = R(6, 30); local m = R(0.9, 1.9) * s ^ 1.9 * 1.2; local k = ({ 4, 4, 6, 8 })[floor(R(1, 4.99))]; local tw = R(1.5, 2.6); c = { kind = "multi", mass = m, size = { span = s * R(0.7, 1), length = s, height = max(3, s * R(0.25, 0.5)) }, act = {} }
      local low, a0 = R(0.05, 0.4) * s, R(0, 6.28); for i = 1, k do local w = a0 + 2 * pi * i / k; c.act[i] = P.thruster("n" .. i, v(0.4 * s * cos(w), 0.4 * s * sin(w), -low), v(0, 0, 1), m * 11 * tw / k, AX()) end; c.gear = max(low + R(7, 12), c.size.height / 2)
    elseif kind == "wing" then      -- lift engines, pusher and a wing
      local s = R(10, 40); local m = R(0.8, 1.5) * s ^ 1.9 * 1.4; local tw = R(1.5, 2.4); local vs = R(11, 30); local alM = 0.139; local S = m * 11 / (vs * (0.475 + 0.75 * alM)); local low = R(0.05, 0.25) * s
      c = { kind = "vtol", mass = m, size = { span = s * R(0.8, 1.3), length = s, height = max(4, s * 0.35) }, act = {}, wings = { A = 0.475 * S, B = 0.75 * S, area = S, pos = v(R(-0.04, 0) * s, 0, 0.5) } }
      local vec = R() < 0.6; for i, p in ipairs({ { 1, -1 }, { 1, 1 }, { -1, -1 }, { -1, 1 } }) do c.act[i] = vec and P.thruster("l" .. i, v(p[1] * 0.3 * s, p[2] * 0.25 * s, -low), v(0, 0, 1), m * 11 * tw / 4, AX()) or rotor("l" .. i, v(p[1] * 0.3 * s, p[2] * 0.25 * s, 0.03 * s), m * 11 * tw / 4) end
      c.act[5] = P.thruster("push", v(-0.45 * s, 0, 0), v(1, 0, 0), m * 11 * R(0.25, 0.7)); if not vec then c.act[6] = side("nose", v(0.45 * s, 0, 0), v(0, 1, 0), 0.03 * m * 11, true); c.act[7] = side("tail", v(-0.45 * s, 0, 0), v(0, 1, 0), 0.03 * m * 11, true) end
      if R() < 0.7 then local q = S * 0.05; c.act[#c.act + 1] = P.surf("ailL", v(-0.05 * s, -0.4 * s, 0.5), v(0, 0, 1), q); c.act[#c.act + 1] = P.surf("ailR", v(-0.05 * s, 0.4 * s, 0.5), v(0, 0, 1), q); c.act[#c.act + 1] = P.surf("elev", v(-0.48 * s, 0, 1), v(0, 0, 1), 2 * q); c.act[#c.act + 1] = P.surf("rud", v(-0.48 * s, 0, 2), v(0, 1, 0), 1.3 * q) end
      c.gear = max(low + (vec and R(7, 12) or 1), c.size.height / 2); c.drag = { f = 0.09 * m * R(0.6, 1.2), r = 0.2 * m, u = 0.1 * m }
    elseif kind == "tiltrotor" then
      local s = R(12, 32); local m = R(0.8, 1.4) * s ^ 1.9 * 1.4; local tw = R(1.6, 2.3); local vs = R(15, 32); local S = m * 11 / (vs * (0.475 + 0.75 * 0.139))
      c = { kind = "vtol", mass = m, size = { span = s * R(1, 1.4), length = s, height = max(4, s * 0.35) }, act = {}, wings = { A = 0.475 * S, B = 0.75 * S, area = S, pos = v(-0.03 * s, 0, 0.5) } }
      local f = 0.08 * s; local share = 0.45 * s / (f + 0.45 * s); for i, q in ipairs({ -1, 1 }) do local a = rotor(i == 1 and "left" or "right", v(f, q * 0.4 * s, 0.05 * s), m * 11 * tw * share / 2); a.tilt = { axis = v(0, -1, 0), from = -5, to = 90, rate = R(18, 45), tau = 0.2, steps = 0, ctl = { per = id("tilt_adapter"), call = "setTargetAngle", lo = -5, hi = 90, unit = "deg" } }; c.act[i] = a end
      c.act[3] = P.thruster("tail", v(-0.45 * s, 0, 0), v(0, 0, 1), m * 11 * tw * (1 - share), AX()); local q = S * 0.05
      c.act[4] = P.surf("ailL", v(-0.05 * s, -0.4 * s, 0.5), v(0, 0, 1), q); c.act[5] = P.surf("ailR", v(-0.05 * s, 0.4 * s, 0.5), v(0, 0, 1), q); c.act[6] = P.surf("elev", v(-0.48 * s, 0, 1), v(0, 0, 1), 2 * q); c.act[7] = P.surf("rud", v(-0.48 * s, 0, 2), v(0, 1, 0), 1.3 * q)
      c.gear = max(R(5, 8), c.size.height / 2); c.drag = { f = 0.09 * m, r = 0.2 * m, u = 0.1 * m }
    elseif kind == "tiny" or kind == "huge" or kind == "copter" then
      local s = kind == "tiny" and R(3, 6) or kind == "huge" and R(60, 130) or R(7, 40); local m = R(0.8, 1.8) * (kind == "tiny" and 1.6 * s ^ 1.7 or 1.2 * s ^ 1.9); local k = ({ 4, 4, 6, 8 })[floor(R(1, 4.99))]; local tw = R(1.5, 2.6)
      c = { kind = "multi", mass = m, size = { span = s * R(0.8, 1), length = s, height = max(2, s * R(0.15, 0.35)) }, act = {} }; local a0 = R() < 0.6 and pi / k or 0; local ec, el = R(-0.03, 0.03) * s, R(-0.03, 0.03) * s
      for i = 1, k do local w = a0 + 2 * pi * i / k; c.act[i] = rotor("r" .. i, v(0.42 * s * cos(w) + ec, 0.42 * s * sin(w) + el, R(0, 0.1) * s), m * 11 * tw / k) end
      if R() < 0.85 then local y = R(0.01, 0.06) * m * 11; c.act[k + 1] = side("nose", v(0.42 * s, 0, 0), v(0, 1, 0), y, true); c.act[k + 2] = side("tail", v(-0.42 * s, 0, 0), v(0, 1, 0), y, true) end
    else      -- self-levelling rotors: one or two, pushers, side propellers
      local s = R(6, 34); local m = R(0.9, 1.9) * s ^ 1.9 * 1.1; local tw = R(1.35, 2.3); local two = R() < 0.6; c = { kind = "heli", mass = m, size = { span = s * R(0.3, 0.5), length = s, height = s * 0.35 }, act = {} }; local d = R() < 0.5 and 0 or 0.33 * s
      if two then c.act[1] = rotor("a", v(d, 0, 0.22 * s), m * 11 * tw / 2, { level = true }); c.act[2] = rotor("b", v(-d, 0, 0.28 * s), m * 11 * tw / 2, { level = true }) else c.act[1] = rotor("main", v(0.01 * s, 0, 0.25 * s), m * 11 * tw, { level = true }) end
      local pf = R(0.06, 0.25) * m * 11; if R() < 0.5 then c.act[#c.act + 1] = side("pushL", v(-0.1 * s, -0.2 * s, 0), v(1, 0, 0), pf / 2, true); c.act[#c.act + 1] = side("pushR", v(-0.1 * s, 0.2 * s, 0), v(1, 0, 0), pf / 2, true) else c.act[#c.act + 1] = side("push", v(-0.2 * s, 0, 0), v(1, 0, 0), pf, true) end
      c.act[#c.act + 1] = side("tail", v(-0.5 * s, 0, 0), v(0, 1, 0), R(0.02, 0.08) * m * 11, true); if R() < 0.6 then c.act[#c.act + 1] = side("nose", v(0.4 * s, 0, 0), v(0, 1, 0), R(0.02, 0.08) * m * 11, true) end
    end
    c.name = "WILD " .. kind; P.body(c); if R() < 0.5 then c.forward = ({ "north", "south", "east", "west" })[floor(R(1, 4.99))] end
    return c
  end
end
