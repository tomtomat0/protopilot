-- sz=1.79 mass=9512 wl=1.17 engines=3 thrust=1.2 span=67 tail=67 elevons=0 taildragger=0 fwd=2
return { P = { mass = 9512, N = 2140, K0 = 2140, thrustMax = 227595, dragK = 1522, elEff = 0.0189, qDamp = 0.35, Ma = 0.00189, alpha0 = 4.2,
 ailEff = 0.0182, pDamp = 0.20, gearY = 73.2, tailStrike = 4.5, gndDrag = 0.20 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 51209, reach = { 91 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { -19, -9, 0 }, { 22, -9, -5 }, { 22, -9, 5 } },
 surf = { { 21, 1, -50, face = "south", roll = 1 }, { 21, 1, 50, face = "down", roll = -1 }, { 86, 1, -2, face = "west", pitch = 1 }, { 86, 1, 2, face = "south", pitch = 1 }, { 86, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 67, tipH = 8.1, tail = 67, tailH = 5.4, nose = 41, noseH = 5.4 }, inertia = { 21349684, 21349684, 1423312 } }
