-- sz=1.82 mass=10503 wl=1.10 engines=2 thrust=1.5 span=78 tail=68 elevons=0 taildragger=0 fwd=3
return { P = { mass = 10503, N = 2502, K0 = 2502, thrustMax = 327404, dragK = 1680, elEff = 0.0236, qDamp = 0.35, Ma = 0.00118, alpha0 = 4.0,
 ailEff = 0.0053, pDamp = 0.17, gearY = 73.2, tailStrike = 4.5, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 110499, reach = { 92 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -46, -9, 0 }, { 22, -9, -5 }, { 22, -9, 5 } },
 surf = { { 21, 1, -58, face = "south", roll = 1 }, { 21, 1, 58, face = "south", roll = -1 }, { 87, 1, -2, face = "down", pitch = 1 }, { 87, 1, 2, face = "down", pitch = 1 }, { 87, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 78, tipH = 8.1, tail = 68, tailH = 5.4, nose = 68, noseH = 5.4 }, inertia = { 24282936, 24282936, 2130008 } }
