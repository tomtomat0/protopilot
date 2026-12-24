-- sz=0.37 mass=233 wl=1.00 engines=2 thrust=1.5 span=13 tail=13 elevons=0 taildragger=0 fwd=3
return { P = { mass = 233, N = 61, K0 = 61, thrustMax = 7371, dragK = 37, elEff = 0.1693, qDamp = 0.91, Ma = 0.01008, alpha0 = 5.6,
 ailEff = 0.2066, pDamp = 1.45, gearY = 66.2, tailStrike = 4.8, gndDrag = 0.10 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 2488, reach = { 40 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 10, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -9, face = "north", roll = 1 }, { 21, 1, 9, face = "north", roll = -1 }, { 32, 1, -2, face = "west", pitch = 1 }, { 32, 1, 2, face = "west", pitch = 1 }, { 32, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 13, tipH = 1.8, tail = 13, tailH = 1.2, nose = 12, noseH = 1.2 }, inertia = { 19688, 19688, 1313 } }
