-- sz=1.09 mass=3246 wl=1.19 engines=4 thrust=1.4 span=32 tail=32 elevons=0 taildragger=1 fwd=1
return { P = { mass = 3246, N = 718, K0 = 718, thrustMax = 93603, dragK = 519, elEff = 0.1599, qDamp = 0.47, Ma = 0.00901, alpha0 = 3.2,
 ailEff = 0.0651, pDamp = 0.49, gearY = 69.2, tailStrike = 4.9, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 15795, reach = { 56 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 18, -5, -3 }, { 18, -5, 3 }, { 50, -4, 0 } },
 surf = { { 21, 1, -24, face = "east", roll = 1 }, { 21, 1, 24, face = "up", roll = -1 }, { 51, 1, -2, face = "west", pitch = 1 }, { 51, 1, 2, face = "down", pitch = 1 }, { 51, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 32, tipH = 4.5, tail = 32, tailH = 3.0, nose = 34, noseH = 3.0 }, inertia = { 1661952, 1661952, 110797 } }
