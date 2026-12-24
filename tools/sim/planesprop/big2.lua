-- big, two propellers with 169 sails
return { P = { mass = 3600, N = 1379, K0 = 1379, thrustMax = 1, dragK = 576, elEff = 0.0518, qDamp = 0.44, Ma = 0.00360, alpha0 = 4.5,
 ailEff = 0.0209, pDamp = 0.30, gearY = 70.2, tailStrike = 5.0, gndDrag = 0.1 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 1, reach = { 62 },
 engines = { { 22, 0, -9, prop = { F = 112486, a = 166.4, tau = 1.62, rpm = 256, sign = 1, n = 1, sails = 169, ctl = { 17, 1, 0 }, at = { { 22, 0, -9 } } } }, { 22, 0, 9, prop = { F = 112486, a = 166.4, tau = 1.62, rpm = 256, sign = 1, n = 1, sails = 169, ctl = { 17, 1, 1 }, at = { { 22, 0, 9 } } } } },
 wheels = { { -16, -6, 0 }, { 22, -6, -3 }, { 22, -6, 3 } },
 surf = { { 21, 1, -36, face = "up", roll = 1 }, { 21, 1, 36, face = "up", roll = -1 }, { 57, 1, -2, face = "up", pitch = 1 }, { 57, 1, 2, face = "up", pitch = 1 }, { 57, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 49, tipH = 5.4, tail = 38, tailH = 3.6, nose = 38, noseH = 3.6 }, inertia = { 2599200, 2599200, 288120 } }
