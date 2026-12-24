-- sz=0.50 mass=477 wl=1.03 engines=2 thrust=2.3 span=22 tail=19 elevons=0 taildragger=0 fwd=2
return { P = { mass = 477, N = 121, K0 = 121, thrustMax = 22544, dragK = 76, elEff = 0.0769, qDamp = 0.76, Ma = 0.00537, alpha0 = 5.5,
 ailEff = 0.0293, pDamp = 0.77, gearY = 67.2, tailStrike = 5.0, gndDrag = 0.14 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 7609, reach = { 43 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 5, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 21, 1, -16, face = "up", roll = 1 }, { 21, 1, 16, face = "north", roll = -1 }, { 38, 1, -2, face = "down", pitch = 1 }, { 38, 1, 2, face = "up", pitch = 1 }, { 38, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 22, tipH = 2.7, tail = 19, tailH = 1.8, nose = 17, noseH = 1.8 }, inertia = { 86098, 86098, 7696 } }
