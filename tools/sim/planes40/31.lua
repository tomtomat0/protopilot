-- sz=0.31 mass=97 wl=0.78 engines=1 thrust=1.3 span=9 tail=8 elevons=1 taildragger=0 fwd=0
return { P = { mass = 97, N = 32, K0 = 32, thrustMax = 2542, dragK = 16, elEff = 0.2609, qDamp = 1.01, Ma = 0.01502, alpha0 = 5.2,
 ailEff = 0.3993, pDamp = 2.26, gearY = 66.2, tailStrike = 7.8, gndDrag = 0.13 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1716, reach = { 40 },
 engines = { { 22, 0, 0 } }, wheels = { { 11, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 26, 0, -6, face = "down", pitch = 0.5, roll = 0.5 }, { 26, 0, 6, face = "east", pitch = 0.5, roll = -0.5 }, { 27, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 9, tipH = 1.8, tail = 8, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 3104, 3104, 262 } }
