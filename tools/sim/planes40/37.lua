-- sz=1.17 mass=2334 wl=0.98 engines=4 thrust=1.1 span=60 tail=36 elevons=0 taildragger=1 fwd=3
return { P = { mass = 2334, N = 628, K0 = 628, thrustMax = 51271, dragK = 373, elEff = 0.1336, qDamp = 0.46, Ma = 0.00925, alpha0 = 3.4,
 ailEff = 0.0135, pDamp = 0.23, gearY = 70.2, tailStrike = 5.2, gndDrag = 0.17 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 8652, reach = { 60 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 18, -6, -3 }, { 18, -6, 3 }, { 54, -5, 0 } },
 surf = { { 21, 1, -45, face = "up", roll = 1 }, { 21, 1, 45, face = "up", roll = -1 }, { 55, 1, -2, face = "south", pitch = 1 }, { 55, 1, 2, face = "up", pitch = 1 }, { 55, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 60, tipH = 5.4, tail = 36, tailH = 3.6, nose = 42, noseH = 3.6 }, inertia = { 1512432, 1512432, 280080 } }
