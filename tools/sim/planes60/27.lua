-- sz=0.56 mass=574 wl=0.85 engines=1 thrust=1.5 span=16 tail=14 elevons=1 taildragger=0 fwd=1
return { P = { mass = 574, N = 178, K0 = 178, thrustMax = 18063, dragK = 92, elEff = 0.1606, qDamp = 0.71, Ma = 0.00768, alpha0 = 4.9,
 ailEff = 0.1403, pDamp = 1.13, gearY = 67.2, tailStrike = 6.7, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 12193, reach = { 40 },
 engines = { { 22, 0, 0 } }, wheels = { { 9, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 32, 0, -12, face = "down", pitch = 0.5, roll = 0.5 }, { 32, 0, 12, face = "west", pitch = 0.5, roll = -0.5 }, { 33, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 16, tipH = 2.7, tail = 14, tailH = 1.8, nose = 13, noseH = 1.8 }, inertia = { 56252, 56252, 4898 } }
