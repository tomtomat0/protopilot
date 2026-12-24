-- sz=1.16 mass=3728 wl=0.89 engines=4 thrust=1.4 span=41 tail=37 elevons=0 taildragger=0 fwd=2
return { P = { mass = 3728, N = 1096, K0 = 1096, thrustMax = 106984, dragK = 596, elEff = 0.0614, qDamp = 0.46, Ma = 0.00579, alpha0 = 5.3,
 ailEff = 0.0123, pDamp = 0.37, gearY = 70.2, tailStrike = 5.1, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 18053, reach = { 61 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { -15, -6, 0 }, { 22, -6, -3 }, { 22, -6, 3 } },
 surf = { { 21, 1, -30, face = "up", roll = 1 }, { 21, 1, 30, face = "east", roll = -1 }, { 56, 1, -2, face = "east", pitch = 1 }, { 56, 1, 2, face = "down", pitch = 1 }, { 56, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 41, tipH = 5.4, tail = 37, tailH = 3.6, nose = 37, noseH = 3.6 }, inertia = { 2551816, 2551816, 208892 } }
