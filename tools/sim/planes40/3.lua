-- sz=0.48 mass=395 wl=0.76 engines=4 thrust=1.9 span=20 tail=16 elevons=0 taildragger=1 fwd=3
return { P = { mass = 395, N = 136, K0 = 136, thrustMax = 15785, dragK = 63, elEff = 0.1700, qDamp = 0.77, Ma = 0.01606, alpha0 = 4.4,
 ailEff = 0.0840, pDamp = 0.87, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 2664, reach = { 40 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 18, -2, -3 }, { 18, -2, 3 }, { 34, -1, 0 } },
 surf = { { 21, 1, -15, face = "down", roll = 1 }, { 21, 1, 15, face = "down", roll = -1 }, { 35, 1, -2, face = "west", pitch = 1 }, { 35, 1, 2, face = "down", pitch = 1 }, { 35, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 20, tipH = 1.8, tail = 16, tailH = 1.2, nose = 18, noseH = 1.2 }, inertia = { 50560, 50560, 5267 } }
