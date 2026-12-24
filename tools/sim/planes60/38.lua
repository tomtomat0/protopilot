-- sz=0.31 mass=107 wl=0.93 engines=1 thrust=1.3 span=12 tail=11 elevons=1 taildragger=0 fwd=0
return { P = { mass = 107, N = 30, K0 = 30, thrustMax = 2870, dragK = 17, elEff = 0.6574, qDamp = 1.00, Ma = 0.03393, alpha0 = 4.9,
 ailEff = 0.1347, pDamp = 1.60, gearY = 66.2, tailStrike = 5.7, gndDrag = 0.08 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1937, reach = { 40 },
 engines = { { 22, 0, 0 } }, wheels = { { 11, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 29, 0, -9, face = "east", pitch = 0.5, roll = 0.5 }, { 29, 0, 9, face = "up", pitch = 0.5, roll = -0.5 }, { 30, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 12, tipH = 1.8, tail = 11, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 6474, 6474, 514 } }
