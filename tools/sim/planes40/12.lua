-- sz=0.77 mass=1314 wl=1.02 engines=2 thrust=1.8 span=40 tail=24 elevons=0 taildragger=1 fwd=0
return { P = { mass = 1314, N = 339, K0 = 339, thrustMax = 47527, dragK = 210, elEff = 0.0910, qDamp = 0.58, Ma = 0.00742, alpha0 = 5.9,
 ailEff = 0.0539, pDamp = 0.38, gearY = 68.2, tailStrike = 5.2, gndDrag = 0.11 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 16040, reach = { 48 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -4, -3 }, { 18, -4, 3 }, { 42, -3, 0 } },
 surf = { { 21, 1, -30, face = "north", roll = 1 }, { 21, 1, 30, face = "down", roll = -1 }, { 43, 1, -2, face = "up", pitch = 1 }, { 43, 1, 2, face = "east", pitch = 1 }, { 43, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 40, tipH = 3.6, tail = 24, tailH = 2.4, nose = 26, noseH = 2.4 }, inertia = { 378432, 378432, 70080 } }
