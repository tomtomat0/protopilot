-- sz=0.93 mass=2390 wl=0.48 engines=4 thrust=1.6 span=31 tail=31 elevons=0 taildragger=1 fwd=3
return { P = { mass = 2390, N = 1318, K0 = 1318, thrustMax = 76596, dragK = 382, elEff = 0.0388, qDamp = 0.52, Ma = 0.00251, alpha0 = 5.2,
 ailEff = 0.0325, pDamp = 0.51, gearY = 69.2, tailStrike = 5.1, gndDrag = 0.11 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 12926, reach = { 55 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 18, -5, -3 }, { 18, -5, 3 }, { 49, -4, 0 } },
 surf = { { 21, 1, -23, face = "down", roll = 1 }, { 21, 1, 23, face = "north", roll = -1 }, { 50, 1, -2, face = "east", pitch = 1 }, { 50, 1, 2, face = "east", pitch = 1 }, { 50, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 31, tipH = 4.5, tail = 31, tailH = 3.0, nose = 30, noseH = 3.0 }, inertia = { 1148395, 1148395, 76560 } }
