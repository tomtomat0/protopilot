-- sz=0.54 mass=474 wl=0.75 engines=3 thrust=2.5 span=28 tail=15 elevons=1 taildragger=1 fwd=3
return { P = { mass = 474, N = 165, K0 = 165, thrustMax = 24431, dragK = 76, elEff = 0.0872, qDamp = 0.72, Ma = 0.00497, alpha0 = 4.5,
 ailEff = 0.1028, pDamp = 0.58, gearY = 67.2, tailStrike = 6.3, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 5497, reach = { 40 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 18, -3, -3 }, { 18, -3, 3 }, { 33, -2, 0 } },
 surf = { { 33, 0, -21, face = "east", pitch = 0.5, roll = 0.5 }, { 33, 0, 21, face = "north", pitch = 0.5, roll = -0.5 }, { 34, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 28, tipH = 2.7, tail = 15, tailH = 1.8, nose = 12, noseH = 1.8 }, inertia = { 53325, 53325, 12387 } }
