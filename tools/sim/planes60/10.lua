-- sz=0.38 mass=175 wl=1.09 engines=3 thrust=2.3 span=11 tail=13 elevons=1 taildragger=0 fwd=0
return { P = { mass = 175, N = 42, K0 = 42, thrustMax = 8294, dragK = 28, elEff = 0.1696, qDamp = 0.90, Ma = 0.01389, alpha0 = 5.5,
 ailEff = 0.2991, pDamp = 1.78, gearY = 66.2, tailStrike = 4.8, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1866, reach = { 40 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 11, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 31, 0, -8, face = "north", pitch = 0.5, roll = 0.5 }, { 31, 0, 8, face = "east", pitch = 0.5, roll = -0.5 }, { 32, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 11, tipH = 1.8, tail = 13, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 14788, 14788, 706 } }
