-- sz=0.62 mass=684 wl=0.80 engines=3 thrust=1.0 span=30 tail=21 elevons=0 taildragger=1 fwd=1
return { P = { mass = 684, N = 223, K0 = 223, thrustMax = 14195, dragK = 109, elEff = 0.0707, qDamp = 0.67, Ma = 0.00567, alpha0 = 3.1,
 ailEff = 0.0282, pDamp = 0.53, gearY = 67.2, tailStrike = 4.5, gndDrag = 0.08 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 3194, reach = { 45 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 18, -3, -3 }, { 18, -3, 3 }, { 39, -2, 0 } },
 surf = { { 21, 1, -22, face = "east", roll = 1 }, { 21, 1, 22, face = "north", roll = -1 }, { 40, 1, -2, face = "up", pitch = 1 }, { 40, 1, 2, face = "down", pitch = 1 }, { 40, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 30, tipH = 2.7, tail = 21, tailH = 1.8, nose = 16, noseH = 1.8 }, inertia = { 150822, 150822, 20520 } }
