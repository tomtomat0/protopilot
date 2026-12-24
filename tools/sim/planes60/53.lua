-- sz=0.62 mass=845 wl=1.19 engines=3 thrust=2.8 span=21 tail=20 elevons=0 taildragger=1 fwd=3
return { P = { mass = 845, N = 186, K0 = 186, thrustMax = 48713, dragK = 135, elEff = 0.2343, qDamp = 0.67, Ma = 0.01557, alpha0 = 4.5,
 ailEff = 0.0339, pDamp = 0.82, gearY = 67.2, tailStrike = 4.7, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 10960, reach = { 44 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 18, -3, -3 }, { 18, -3, 3 }, { 38, -2, 0 } },
 surf = { { 21, 1, -15, face = "east", roll = 1 }, { 21, 1, 15, face = "down", roll = -1 }, { 39, 1, -2, face = "west", pitch = 1 }, { 39, 1, 2, face = "east", pitch = 1 }, { 39, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 21, tipH = 2.7, tail = 20, tailH = 1.8, nose = 21, noseH = 1.8 }, inertia = { 169000, 169000, 12422 } }
