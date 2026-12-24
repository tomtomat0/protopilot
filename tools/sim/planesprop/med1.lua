-- medium, one propeller with 81 sails
return { P = { mass = 1000, N = 599, K0 = 599, thrustMax = 1, dragK = 160, elEff = 0.1175, qDamp = 0.60, Ma = 0.00818, alpha0 = 4.5,
 ailEff = 0.0459, pDamp = 0.55, gearY = 68.2, tailStrike = 5.7, gndDrag = 0.1 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 1, reach = { 46 },
 engines = { { 22, 0, 0, prop = { F = 37325, a = 115.2, tau = 1.12, rpm = 256, sign = 1, n = 1, sails = 81, ctl = { 17, 1, 0 }, at = { { 22, 0, 0 } } } } },
 wheels = { { 0, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 21, 1, -21, face = "up", roll = 1 }, { 21, 1, 21, face = "up", roll = -1 }, { 41, 1, -2, face = "up", pitch = 1 }, { 41, 1, 2, face = "up", pitch = 1 }, { 41, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 29, tipH = 3.6, tail = 22, tailH = 2.4, nose = 22, noseH = 2.4 }, inertia = { 242000, 242000, 28033 } }
