-- sz=0.31 mass=101 wl=0.90 engines=3 thrust=2.5 span=13 tail=11 elevons=1 taildragger=1 fwd=2
return { P = { mass = 101, N = 30, K0 = 30, thrustMax = 5183, dragK = 16, elEff = 0.6039, qDamp = 1.01, Ma = 0.04520, alpha0 = 3.2,
 ailEff = 0.2806, pDamp = 1.45, gearY = 66.2, tailStrike = 5.7, gndDrag = 0.13 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 1166, reach = { 40 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 18, -2, -3 }, { 18, -2, 3 }, { 29, -1, 0 } },
 surf = { { 29, 0, -9, face = "east", pitch = 0.5, roll = 0.5 }, { 29, 0, 9, face = "down", pitch = 0.5, roll = -0.5 }, { 30, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 13, tipH = 1.8, tail = 11, tailH = 1.2, nose = 7, noseH = 1.2 }, inertia = { 6110, 6110, 569 } }
