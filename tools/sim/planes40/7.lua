-- sz=0.57 mass=444 wl=1.00 engines=1 thrust=2.6 span=17 tail=19 elevons=0 taildragger=0 fwd=0
return { P = { mass = 444, N = 116, K0 = 116, thrustMax = 24068, dragK = 71, elEff = 0.0810, qDamp = 0.70, Ma = 0.00397, alpha0 = 4.3,
 ailEff = 0.0443, pDamp = 1.05, gearY = 67.2, tailStrike = 5.0, gndDrag = 0.17 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 16246, reach = { 43 },
 engines = { { 22, 0, 0 } }, wheels = { { 0, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 21, 1, -12, face = "up", roll = 1 }, { 21, 1, 12, face = "down", roll = -1 }, { 38, 1, -2, face = "west", pitch = 1 }, { 38, 1, 2, face = "west", pitch = 1 }, { 38, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 17, tipH = 2.7, tail = 19, tailH = 1.8, nose = 22, noseH = 1.8 }, inertia = { 80142, 80142, 4277 } }
