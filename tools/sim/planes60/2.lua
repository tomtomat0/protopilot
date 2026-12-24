-- sz=0.52 mass=412 wl=0.57 engines=2 thrust=2.5 span=21 tail=20 elevons=0 taildragger=1 fwd=3
return { P = { mass = 412, N = 189, K0 = 189, thrustMax = 20857, dragK = 66, elEff = 0.1235, qDamp = 0.74, Ma = 0.00681, alpha0 = 4.6,
 ailEff = 0.1069, pDamp = 0.82, gearY = 67.2, tailStrike = 4.7, gndDrag = 0.13 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 7039, reach = { 44 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -3, -3 }, { 18, -3, 3 }, { 38, -2, 0 } },
 surf = { { 21, 1, -15, face = "east", roll = 1 }, { 21, 1, 15, face = "north", roll = -1 }, { 39, 1, -2, face = "west", pitch = 1 }, { 39, 1, 2, face = "west", pitch = 1 }, { 39, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 21, tipH = 2.7, tail = 20, tailH = 1.8, nose = 12, noseH = 1.8 }, inertia = { 82400, 82400, 6056 } }
