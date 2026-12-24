-- sz=0.50 mass=363 wl=0.84 engines=4 thrust=2.1 span=14 tail=16 elevons=0 taildragger=0 fwd=0
return { P = { mass = 363, N = 113, K0 = 113, thrustMax = 15451, dragK = 58, elEff = 0.1138, qDamp = 0.76, Ma = 0.00706, alpha0 = 5.3,
 ailEff = 0.1116, pDamp = 1.33, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.10 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 2607, reach = { 40 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 3, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -10, face = "up", roll = 1 }, { 21, 1, 10, face = "west", roll = -1 }, { 35, 1, -2, face = "east", pitch = 1 }, { 35, 1, 2, face = "west", pitch = 1 }, { 35, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 14, tipH = 1.8, tail = 16, tailH = 1.2, nose = 19, noseH = 1.2 }, inertia = { 46464, 46464, 2372 } }
