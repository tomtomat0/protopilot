-- sz=1.25 mass=3518 wl=1.13 engines=2 thrust=1.6 span=61 tail=44 elevons=0 taildragger=1 fwd=3
return { P = { mass = 3518, N = 819, K0 = 819, thrustMax = 114560, dragK = 563, elEff = 0.0801, qDamp = 0.44, Ma = 0.00835, alpha0 = 3.8,
 ailEff = 0.0090, pDamp = 0.23, gearY = 70.2, tailStrike = 4.5, gndDrag = 0.16 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 38664, reach = { 68 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -6, -3 }, { 18, -6, 3 }, { 62, -5, 0 } },
 surf = { { 21, 1, -45, face = "north", roll = 1 }, { 21, 1, 45, face = "south", roll = -1 }, { 63, 1, -2, face = "north", pitch = 1 }, { 63, 1, 2, face = "south", pitch = 1 }, { 63, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 61, tipH = 5.4, tail = 44, tailH = 3.6, nose = 28, noseH = 3.6 }, inertia = { 3405424, 3405424, 436349 } }
