-- light, five small propellers without sails would never do: 24 of them on one control, slow wings
return { P = { mass = 120, N = 164, K0 = 164, thrustMax = 1, dragK = 19, elEff = 0.4491, qDamp = 1.02, Ma = 0.03126, alpha0 = 4.5,
 ailEff = 0.1726, pDamp = 1.60, gearY = 66.2, tailStrike = 7.0, gndDrag = 0.1 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1, reach = { 40 },
 engines = { { 22, 0, 0, prop = { F = 6144, a = 25.6, tau = 0.31, rpm = 256, sign = 1, n = 24, sails = 1, ctl = { 17, 1, 0 }, small = true, at = { { 23, 2, -5 }, { 23, 2, -3 }, { 23, 2, -1 }, { 23, 2, 1 }, { 23, 2, 3 }, { 23, 2, 5 }, { 23, 3, -5 }, { 23, 3, -3 }, { 23, 3, -1 }, { 23, 3, 1 }, { 23, 3, 3 }, { 23, 3, 5 }, { 23, 4, -5 }, { 23, 4, -3 }, { 23, 4, -1 }, { 23, 4, 1 }, { 23, 4, 3 }, { 23, 4, 5 }, { 23, 5, -5 }, { 23, 5, -3 }, { 23, 5, -1 }, { 23, 5, 1 }, { 23, 5, 3 }, { 23, 5, 5 } } } } },
 wheels = { { 13, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -9, face = "up", roll = 1 }, { 21, 1, 9, face = "up", roll = -1 }, { 28, 1, -2, face = "up", pitch = 1 }, { 28, 1, 2, face = "up", pitch = 1 }, { 28, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 12, tipH = 1.8, tail = 9, tailH = 1.2, nose = 9, noseH = 1.2 }, inertia = { 4860, 4860, 576 } }
