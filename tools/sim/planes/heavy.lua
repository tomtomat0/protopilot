-- a heavy four-engine aircraft: sluggish, big
return { P = { mass = 9500, N = 2500, K0 = 2500, thrustMax = 9500 / 2106 * 43200 * 1.2, dragK = 1500, elEff = 0.030, qDamp = 0.35, Ma = 0.0028, alpha0 = 5,
    ailEff = 0.013, pDamp = 0.30, gearY = 72, tailStrike = 6, gndDrag = 0.10 },
  com = { 5000, 120, 5000 }, fwd = 3, engines = { { 38, 0, -28 }, { 40, 0, -16 }, { 40, 0, 16 }, { 38, 0, 28 } }, rr = { 0, 1, 0 },
  engKN = 9500 / 2106 * 43200 * 1.2 / 4 / 43200 * 29160,
  wheels = { { 6, -8, 0 }, { 48, -8, -7 }, { 48, -8, 7 }, { 52, -8, -7 }, { 52, -8, 7 } },
  surf = { { 50, 0, -46, face = "down", roll = 1 }, { 50, 0, 46, face = "south", roll = -1 }, { 95, 3, -8, face = "up", pitch = 1 }, { 95, 3, 8, face = "up", pitch = 1 }, { 96, 8, 0, face = "north", yaw = 1 } },
  router = { -46, 2, 0 }, size = { span = 60, tipH = 9, tail = 52, tailH = 6, nose = 48, noseH = 5 }, inertia = { 9.0e6, 1.2e7, 3.5e6 } }
