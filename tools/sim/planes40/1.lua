-- sz=0.39 mass=288 wl=1.10 engines=2 thrust=1.2 span=18 tail=12 elevons=0 taildragger=1 fwd=3
return { P = { mass = 288, N = 69, K0 = 69, thrustMax = 7301, dragK = 46, elEff = 0.1599, qDamp = 0.88, Ma = 0.01438, alpha0 = 3.0,
 ailEff = 0.0873, pDamp = 0.98, gearY = 66.2, tailStrike = 5.2, gndDrag = 0.12 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 2464, reach = { 40 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -2, -3 }, { 18, -2, 3 }, { 30, -1, 0 } },
 surf = { { 21, 1, -13, face = "west", roll = 1 }, { 21, 1, 13, face = "down", roll = -1 }, { 31, 1, -2, face = "east", pitch = 1 }, { 31, 1, 2, face = "up", pitch = 1 }, { 31, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 18, tipH = 1.8, tail = 12, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 20736, 20736, 3110 } }
