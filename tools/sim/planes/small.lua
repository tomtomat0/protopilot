-- a light single-engine aircraft: flies at about a third of the big one's speed, answers its controls much faster
return { P = { mass = 320, N = 260, K0 = 260, thrustMax = 9600, dragK = 55, elEff = 0.55, qDamp = 2.0, Ma = 0.045, alpha0 = 4,
    ailEff = 0.60, pDamp = 2.5, gearY = 65.1, tailStrike = 14 },
  com = { 1000, 100, 1000 }, fwd = 1, engines = { { 3, 0, 0 } }, rr = { 0, 0, -1 }, engKN = 9600 / 43200 * 29160 / 3,
  wheels = { { 2, -2, 0 }, { 8, -2, -3 }, { 8, -2, 3 } },           -- offsets from the router; the nose points to -x
  surf = { { 9, 0, -7, face = "up", roll = 1 }, { 9, 0, 7, face = "north", roll = -1 }, { 17, 1, 0, face = "west", pitch = 1 }, { 17, 3, 0, face = "east", yaw = 1 } },
  router = { -7, 0.5, 0 }, size = { span = 11, tipH = 3, tail = 11, tailH = 2.6, nose = 9, noseH = 1.6 }, inertia = { 9000, 14000, 7000 } }
