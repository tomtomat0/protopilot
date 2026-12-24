-- never flies: the propeller is far too small for the weight
return { P = { mass = 700, N = 447, K0 = 447, thrustMax = 1, dragK = 112, elEff = 0.1464, qDamp = 0.66, Ma = 0.01019, alpha0 = 4.5,
 ailEff = 0.0574, pDamp = 0.66, gearY = 67.2, tailStrike = 5.0, gndDrag = 0.1 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1, reach = { 43 },
 engines = { { 22, 0, 0, prop = { F = 3277, a = 51.2, tau = 0.50, rpm = 256, sign = 1, n = 1, sails = 16, ctl = { 17, 1, 0 }, at = { { 22, 0, 0 } } } } },
 wheels = { { 3, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 21, 1, -18, face = "up", roll = 1 }, { 21, 1, 18, face = "up", roll = -1 }, { 38, 1, -2, face = "up", pitch = 1 }, { 38, 1, 2, face = "up", pitch = 1 }, { 38, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 25, tipH = 2.7, tail = 19, tailH = 1.8, nose = 19, noseH = 1.8 }, inertia = { 126350, 126350, 14583 } }
