-- sz=0.52 mass=573 wl=0.92 engines=2 thrust=1.3 span=23 tail=20 elevons=0 taildragger=1 fwd=2
return { P = { mass = 573, N = 163, K0 = 163, thrustMax = 15733, dragK = 92, elEff = 0.0968, qDamp = 0.74, Ma = 0.00945, alpha0 = 3.4,
 ailEff = 0.0326, pDamp = 0.73, gearY = 67.2, tailStrike = 4.7, gndDrag = 0.07 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 5310, reach = { 44 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -3, -3 }, { 18, -3, 3 }, { 38, -2, 0 } },
 surf = { { 21, 1, -17, face = "down", roll = 1 }, { 21, 1, 17, face = "east", roll = -1 }, { 39, 1, -2, face = "south", pitch = 1 }, { 39, 1, 2, face = "down", pitch = 1 }, { 39, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 23, tipH = 2.7, tail = 20, tailH = 1.8, nose = 20, noseH = 1.8 }, inertia = { 114600, 114600, 10104 } }
