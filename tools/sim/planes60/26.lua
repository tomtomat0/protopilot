-- sz=1.72 mass=9921 wl=1.29 engines=2 thrust=1.9 span=79 tail=53 elevons=0 taildragger=1 fwd=3
return { P = { mass = 9921, N = 2011, K0 = 2011, thrustMax = 392245, dragK = 1587, elEff = 0.0210, qDamp = 0.36, Ma = 0.00096, alpha0 = 4.4,
 ailEff = 0.0110, pDamp = 0.17, gearY = 73.2, tailStrike = 5.3, gndDrag = 0.13 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 132383, reach = { 77 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -9, -3 }, { 18, -9, 3 }, { 71, -8, 0 } },
 surf = { { 21, 1, -59, face = "down", roll = 1 }, { 21, 1, 59, face = "east", roll = -1 }, { 72, 1, -2, face = "up", pitch = 1 }, { 72, 1, 2, face = "west", pitch = 1 }, { 72, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 79, tipH = 8.1, tail = 53, tailH = 5.4, nose = 40, noseH = 5.4 }, inertia = { 13934044, 13934044, 2063899 } }
