-- sz=0.64 mass=958 wl=1.17 engines=2 thrust=2.9 span=22 tail=20 elevons=1 taildragger=0 fwd=3
return { P = { mass = 958, N = 215, K0 = 215, thrustMax = 56241, dragK = 153, elEff = 0.2103, qDamp = 0.66, Ma = 0.01669, alpha0 = 3.4,
 ailEff = 0.0273, pDamp = 0.77, gearY = 67.2, tailStrike = 4.7, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 18981, reach = { 44 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -2, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 38, 0, -16, face = "down", pitch = 0.5, roll = 0.5 }, { 38, 0, 16, face = "east", pitch = 0.5, roll = -0.5 }, { 39, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 22, tipH = 2.7, tail = 20, tailH = 1.8, nose = 24, noseH = 1.8 }, inertia = { 191600, 191600, 15456 } }
