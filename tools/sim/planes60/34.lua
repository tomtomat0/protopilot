-- sz=0.40 mass=251 wl=1.10 engines=1 thrust=2.8 span=13 tail=15 elevons=1 taildragger=1 fwd=3
return { P = { mass = 251, N = 60, K0 = 60, thrustMax = 14233, dragK = 40, elEff = 0.4159, qDamp = 0.87, Ma = 0.02013, alpha0 = 4.4,
 ailEff = 0.0605, pDamp = 1.45, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.14 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 9607, reach = { 40 },
 engines = { { 22, 0, 0 } }, wheels = { { 18, -2, -3 }, { 18, -2, 3 }, { 33, -1, 0 } },
 surf = { { 33, 0, -9, face = "up", pitch = 0.5, roll = 0.5 }, { 33, 0, 9, face = "up", pitch = 0.5, roll = -0.5 }, { 34, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 13, tipH = 1.8, tail = 15, tailH = 1.2, nose = 14, noseH = 1.2 }, inertia = { 28238, 28238, 1414 } }
