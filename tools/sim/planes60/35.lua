-- sz=0.50 mass=414 wl=0.80 engines=1 thrust=2.6 span=17 tail=18 elevons=0 taildragger=0 fwd=1
return { P = { mass = 414, N = 136, K0 = 136, thrustMax = 21950, dragK = 66, elEff = 0.1756, qDamp = 0.76, Ma = 0.01270, alpha0 = 4.4,
 ailEff = 0.2221, pDamp = 1.05, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 14816, reach = { 42 },
 engines = { { 22, 0, 0 } }, wheels = { { 8, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -12, face = "north", roll = 1 }, { 21, 1, 12, face = "east", roll = -1 }, { 37, 1, -2, face = "north", pitch = 1 }, { 37, 1, 2, face = "down", pitch = 1 }, { 37, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 17, tipH = 1.8, tail = 18, tailH = 1.2, nose = 14, noseH = 1.2 }, inertia = { 67068, 67068, 3988 } }
