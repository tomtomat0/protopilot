-- one propeller with 16 sails, just enough: it cannot fly higher than about 50 m
return { P = { mass = 200, N = 170, K0 = 170, thrustMax = 1, dragK = 32, elEff = 0.3324, qDamp = 0.90, Ma = 0.02313, alpha0 = 4.5,
 ailEff = 0.1235, pDamp = 1.22, gearY = 66.2, tailStrike = 5.7, gndDrag = 0.1 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1, reach = { 40 },
 engines = { { 22, 0, 0, prop = { F = 3277, a = 51.2, tau = 0.50, rpm = 256, sign = 1, n = 1, sails = 16, ctl = { 17, 1, 0 }, at = { { 22, 0, 0 } } } } },
 wheels = { { 11, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -11, face = "up", roll = 1 }, { 21, 1, 11, face = "up", roll = -1 }, { 30, 1, -2, face = "up", pitch = 1 }, { 30, 1, 2, face = "up", pitch = 1 }, { 30, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 15, tipH = 1.8, tail = 11, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 12100, 12100, 1500 } }
