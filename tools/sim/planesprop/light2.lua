-- light, two propellers with 16 sails, each with its own control, one the other way round
return { P = { mass = 260, N = 217, K0 = 217, thrustMax = 1, dragK = 42, elEff = 0.2587, qDamp = 0.84, Ma = 0.01801, alpha0 = 4.5,
 ailEff = 0.1024, pDamp = 1.05, gearY = 66.2, tailStrike = 4.8, gndDrag = 0.1 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 1, reach = { 40 },
 engines = { { 22, 0, -3, prop = { F = 3277, a = 51.2, tau = 0.50, rpm = 256, sign = 1, n = 1, sails = 16, ctl = { 17, 1, 0 }, at = { { 22, 0, -3 } } } }, { 22, 0, 3, prop = { F = 3277, a = 51.2, tau = 0.50, rpm = 256, sign = -1, n = 1, sails = 16, ctl = { 17, 1, 1 }, at = { { 22, 0, 3 } } } } },
 wheels = { { 9, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -12, face = "up", roll = 1 }, { 21, 1, 12, face = "up", roll = -1 }, { 32, 1, -2, face = "up", pitch = 1 }, { 32, 1, 2, face = "up", pitch = 1 }, { 32, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 17, tipH = 1.8, tail = 13, tailH = 1.2, nose = 13, noseH = 1.2 }, inertia = { 21970, 21970, 2505 } }
