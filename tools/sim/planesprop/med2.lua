-- medium, two engines with 49 sails
return { P = { mass = 900, N = 539, K0 = 539, thrustMax = 1, dragK = 144, elEff = 0.1260, qDamp = 0.62, Ma = 0.00877, alpha0 = 4.5,
 ailEff = 0.0484, pDamp = 0.58, gearY = 68.2, tailStrike = 6.0, gndDrag = 0.1 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1, reach = { 45 },
 engines = { { 22, 0, -6, prop = { F = 17562, a = 89.6, tau = 0.88, rpm = 256, sign = 1, n = 1, sails = 49, ctl = { 17, 1, 0 }, at = { { 22, 0, -6 } } } }, { 22, 0, 6, prop = { F = 17562, a = 89.6, tau = 0.88, rpm = 256, sign = 1, n = 1, sails = 49, ctl = { 17, 1, 1 }, at = { { 22, 0, 6 } } } } },
 wheels = { { 1, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 21, 1, -21, face = "up", roll = 1 }, { 21, 1, 21, face = "up", roll = -1 }, { 40, 1, -2, face = "up", pitch = 1 }, { 40, 1, 2, face = "up", pitch = 1 }, { 40, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 28, tipH = 3.6, tail = 21, tailH = 2.4, nose = 21, noseH = 2.4 }, inertia = { 198450, 198450, 23520 } }
