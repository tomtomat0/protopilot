-- Which way does each surface go when the autopilot asks for nose up, roll right, nose right? Straight after setup, parked. CTLSET PASS = all as they should.
local S = { t0 = 1000, duration = 6, events = {} }
function S.init(SIM) SIM.psi = 180; SIM.x, SIM.z = 0, 40; SIM.onGround = true end
function S.report(F, SIM)
  local out, ok, RR = {}, true, peripheral.find("redstone_router")
  for _, ax in ipairs({ "pitch", "roll", "yaw" }) do RR.clearAll()
    for _, m in ipairs(F.CFG.mixer) do local d = (m[ax] or 0) * (F.CFG.sign[ax] or 1); if d ~= 0 then RR.setRedstone(m[1], m[2], m[3], d > 0 and m.pos or m.neg, 15) end end
    local d = SPEC.deflect()[ax] or 0; out[#out + 1] = ("%s %+.2f"):format(ax, d); if d < 0 then ok = false end
  end
  return (ok and "CTLSET PASS " or "CTLSET FAIL ") .. table.concat(out, "  ") .. " | sign " .. tostring(F.CFG.sign.pitch) .. "," .. tostring(F.CFG.sign.roll) .. " wiring " .. tostring(F.api.FR.surfKey)
end
return S
