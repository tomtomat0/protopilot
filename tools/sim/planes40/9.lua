-- sz=0.75 mass=1030 wl=0.57 engines=1 thrust=1.7 span=29 tail=25 elevons=1 taildragger=0 fwd=3
return { P = { mass = 1030, N = 476, K0 = 476, thrustMax = 35425, dragK = 165, elEff = 0.2114, qDamp = 0.59, Ma = 0.01826, alpha0 = 4.4,
 ailEff = 0.0639, pDamp = 0.55, gearY = 68.2, tailStrike = 5.0, gndDrag = 0.16 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 23912, reach = { 49 },
 engines = { { 22, 0, 0 } }, wheels = { { 1, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 43, 0, -21, face = "down", pitch = 0.5, roll = 0.5 }, { 43, 0, 21, face = "down", pitch = 0.5, roll = -0.5 }, { 44, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 29, tipH = 3.6, tail = 25, tailH = 2.4, nose = 21, noseH = 2.4 }, inertia = { 321875, 321875, 28874 } }
