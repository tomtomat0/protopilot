-- a fast tailless delta: two elevons do pitch and roll together, two engines, tail wheel
return { P = { mass = 900, N = 230, K0 = 230, thrustMax = 900 / 2106 * 43200 * 2, dragK = 130, elEff = 0.16, qDamp = 1.0, Ma = 0.010, alpha0 = 4,
    ailEff = 0.12, pDamp = 1.2, gearY = 66, tailStrike = 12 },
  com = { 200, 90, 900 }, fwd = 2, engines = { { 14, 0, -2 }, { 14, 0, 2 } }, rr = { 1, 0, 1 }, engKN = 900 / 2106 * 43200 * 2 / 2 / 43200 * 29160,
  wheels = { { 7, -3, -4 }, { 7, -3, 4 }, { 18, -2, 0 } },
  surf = { { 18, 0, -8, face = "south", pitch = 0.5, roll = 0.5 }, { 18, 0, 8, face = "up", pitch = 0.5, roll = -0.5 }, { 19, 3, 0, face = "west", yaw = 1 } },
  router = { -9, 0.5, 0 }, size = { span = 13, tipH = 3, tail = 11, tailH = 2.5, nose = 13, noseH = 3 }, inertia = { 40000, 60000, 18000 } }
