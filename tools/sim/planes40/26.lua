-- sz=1.33 mass=3514 wl=0.62 engines=4 thrust=2.1 span=41 tail=51 elevons=0 taildragger=0 fwd=3
return { P = { mass = 3514, N = 1477, K0 = 1477, thrustMax = 150509, dragK = 562, elEff = 0.0490, qDamp = 0.42, Ma = 0.00508, alpha0 = 4.2,
 ailEff = 0.0329, pDamp = 0.37, gearY = 71.2, tailStrike = 4.5, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 25398, reach = { 75 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { -18, -7, 0 }, { 22, -7, -3 }, { 22, -7, 3 } },
 surf = { { 21, 1, -30, face = "west", roll = 1 }, { 21, 1, 30, face = "up", roll = -1 }, { 70, 1, -2, face = "west", pitch = 1 }, { 70, 1, 2, face = "down", pitch = 1 }, { 70, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 41, tipH = 6.3, tail = 51, tailH = 4.2, nose = 40, noseH = 4.2 }, inertia = { 4569957, 4569957, 196901 } }
