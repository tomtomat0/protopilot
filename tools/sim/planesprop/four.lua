-- big, four propellers with 121 sails, each with its own control
return { P = { mass = 4200, N = 1676, K0 = 1676, thrustMax = 1, dragK = 672, elEff = 0.0479, qDamp = 0.42, Ma = 0.00334, alpha0 = 4.5,
 ailEff = 0.0186, pDamp = 0.27, gearY = 71.2, tailStrike = 5.5, gndDrag = 0.1 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 1, reach = { 64 },
 engines = { { 22, 0, -14, prop = { F = 68147, a = 140.8, tau = 1.38, rpm = 256, sign = 1, n = 1, sails = 121, ctl = { 17, 1, -1 }, at = { { 22, 0, -14 } } } }, { 22, 0, -6, prop = { F = 68147, a = 140.8, tau = 1.38, rpm = 256, sign = 1, n = 1, sails = 121, ctl = { 17, 1, 0 }, at = { { 22, 0, -6 } } } }, { 22, 0, 6, prop = { F = 68147, a = 140.8, tau = 1.38, rpm = 256, sign = -1, n = 1, sails = 121, ctl = { 17, 1, 1 }, at = { { 22, 0, 6 } } } }, { 22, 0, 14, prop = { F = 68147, a = 140.8, tau = 1.38, rpm = 256, sign = -1, n = 1, sails = 121, ctl = { 17, 1, 2 }, at = { { 22, 0, 14 } } } } },
 wheels = { { -18, -7, 0 }, { 22, -7, -3 }, { 22, -7, 3 } },
 surf = { { 21, 1, -39, face = "up", roll = 1 }, { 21, 1, 39, face = "up", roll = -1 }, { 59, 1, -2, face = "up", pitch = 1 }, { 59, 1, 2, face = "up", pitch = 1 }, { 59, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 53, tipH = 6.3, tail = 40, tailH = 4.2, nose = 40, noseH = 4.2 }, inertia = { 3360000, 3360000, 393260 } }
