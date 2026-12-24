-- sz=1.06 mass=2083 wl=0.68 engines=2 thrust=2.8 span=44 tail=31 elevons=0 taildragger=0 fwd=3
return { P = { mass = 2083, N = 805, K0 = 805, thrustMax = 120700, dragK = 333, elEff = 0.0539, qDamp = 0.48, Ma = 0.00247, alpha0 = 3.7,
 ailEff = 0.0244, pDamp = 0.34, gearY = 69.2, tailStrike = 5.1, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 40736, reach = { 55 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -5, -5, 0 }, { 22, -5, -3 }, { 22, -5, 3 } },
 surf = { { 21, 1, -33, face = "east", roll = 1 }, { 21, 1, 33, face = "down", roll = -1 }, { 50, 1, -2, face = "down", pitch = 1 }, { 50, 1, 2, face = "north", pitch = 1 }, { 50, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 44, tipH = 4.5, tail = 31, tailH = 3.0, nose = 27, noseH = 3.0 }, inertia = { 1000882, 1000882, 134423 } }
