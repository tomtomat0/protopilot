-- sz=0.38 mass=159 wl=0.96 engines=2 thrust=1.5 span=16 tail=13 elevons=0 taildragger=0 fwd=1
return { P = { mass = 159, N = 44, K0 = 44, thrustMax = 4738, dragK = 25, elEff = 0.1252, qDamp = 0.90, Ma = 0.00566, alpha0 = 3.7,
 ailEff = 0.0562, pDamp = 1.13, gearY = 66.2, tailStrike = 4.8, gndDrag = 0.06 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 1599, reach = { 40 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 12, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -12, face = "north", roll = 1 }, { 21, 1, 12, face = "west", roll = -1 }, { 32, 1, -2, face = "down", pitch = 1 }, { 32, 1, 2, face = "down", pitch = 1 }, { 32, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 16, tipH = 1.8, tail = 13, tailH = 1.2, nose = 10, noseH = 1.2 }, inertia = { 13436, 13436, 1357 } }
