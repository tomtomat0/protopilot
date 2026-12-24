-- sz=2.05 mass=8380 wl=1.08 engines=2 thrust=2.8 span=68 tail=51 elevons=0 taildragger=0 fwd=1
return { P = { mass = 8380, N = 2044, K0 = 2044, thrustMax = 485787, dragK = 1341, elEff = 0.0162, qDamp = 0.32, Ma = 0.00104, alpha0 = 5.1,
 ailEff = 0.0176, pDamp = 0.20, gearY = 74.2, tailStrike = 6.2, gndDrag = 0.09 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 163953, reach = { 75 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -52, -10, 0 }, { 22, -10, -6 }, { 22, -10, 6 } },
 surf = { { 21, 1, -51, face = "north", roll = 1 }, { 21, 1, 51, face = "north", roll = -1 }, { 70, 1, -2, face = "down", pitch = 1 }, { 70, 1, 2, face = "down", pitch = 1 }, { 70, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 68, tipH = 9.0, tail = 51, tailH = 6.0, nose = 74, noseH = 6.0 }, inertia = { 10898190, 10898190, 1291637 } }
