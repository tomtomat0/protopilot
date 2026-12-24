-- sz=1.46 mass=6633 wl=0.86 engines=2 thrust=1.1 span=45 tail=48 elevons=0 taildragger=0 fwd=2
return { P = { mass = 6633, N = 2019, K0 = 2019, thrustMax = 146082, dragK = 1061, elEff = 0.0542, qDamp = 0.40, Ma = 0.00500, alpha0 = 5.2,
 ailEff = 0.0160, pDamp = 0.33, gearY = 71.2, tailStrike = 4.6, gndDrag = 0.11 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 49303, reach = { 72 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -35, -7, 0 }, { 22, -7, -4 }, { 22, -7, 4 } },
 surf = { { 21, 1, -33, face = "east", roll = 1 }, { 21, 1, 33, face = "east", roll = -1 }, { 67, 1, -2, face = "west", pitch = 1 }, { 67, 1, 2, face = "up", pitch = 1 }, { 67, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 45, tipH = 6.3, tail = 48, tailH = 4.2, nose = 57, noseH = 4.2 }, inertia = { 7641216, 7641216, 447728 } }
