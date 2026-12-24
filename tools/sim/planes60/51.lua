-- sz=0.43 mass=339 wl=0.84 engines=1 thrust=3.0 span=18 tail=11 elevons=1 taildragger=0 fwd=2
return { P = { mass = 339, N = 106, K0 = 106, thrustMax = 20712, dragK = 54, elEff = 0.1441, qDamp = 0.83, Ma = 0.00645, alpha0 = 5.8,
 ailEff = 0.2266, pDamp = 0.98, gearY = 66.2, tailStrike = 5.7, gndDrag = 0.09 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 13980, reach = { 40 },
 engines = { { 22, 0, 0 } }, wheels = { { 11, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 29, 0, -13, face = "west", pitch = 0.5, roll = 0.5 }, { 29, 0, 13, face = "down", pitch = 0.5, roll = -0.5 }, { 30, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 18, tipH = 1.8, tail = 11, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 20510, 20510, 3661 } }
