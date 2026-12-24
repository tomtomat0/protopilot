-- sz=0.32 mass=123 wl=0.93 engines=4 thrust=2.6 span=16 tail=8 elevons=1 taildragger=0 fwd=2
return { P = { mass = 123, N = 35, K0 = 35, thrustMax = 6659, dragK = 20, elEff = 0.3290, qDamp = 0.99, Ma = 0.03098, alpha0 = 4.5,
 ailEff = 0.1370, pDamp = 1.13, gearY = 66.2, tailStrike = 7.8, gndDrag = 0.13 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 1124, reach = { 40 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 11, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 26, 0, -12, face = "west", pitch = 0.5, roll = 0.5 }, { 26, 0, 12, face = "down", pitch = 0.5, roll = -0.5 }, { 27, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 16, tipH = 1.8, tail = 8, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 3936, 3936, 1050 } }
