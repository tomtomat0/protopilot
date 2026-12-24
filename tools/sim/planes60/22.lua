-- sz=0.39 mass=201 wl=0.73 engines=2 thrust=1.0 span=15 tail=10 elevons=0 taildragger=0 fwd=3
return { P = { mass = 201, N = 72, K0 = 72, thrustMax = 4215, dragK = 32, elEff = 0.5360, qDamp = 0.88, Ma = 0.02581, alpha0 = 5.9,
 ailEff = 0.2273, pDamp = 1.22, gearY = 66.2, tailStrike = 6.3, gndDrag = 0.16 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 1422, reach = { 40 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 9, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -11, face = "west", roll = 1 }, { 21, 1, 11, face = "down", roll = -1 }, { 29, 1, -2, face = "south", pitch = 1 }, { 29, 1, 2, face = "up", pitch = 1 }, { 29, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 15, tipH = 1.8, tail = 10, tailH = 1.2, nose = 13, noseH = 1.2 }, inertia = { 10050, 10050, 1508 } }
