-- sz=0.86 mass=1631 wl=1.17 engines=1 thrust=2.8 span=31 tail=33 elevons=1 taildragger=0 fwd=1
return { P = { mass = 1631, N = 367, K0 = 367, thrustMax = 92486, dragK = 261, elEff = 0.0421, qDamp = 0.55, Ma = 0.00253, alpha0 = 4.8,
 ailEff = 0.0183, pDamp = 0.51, gearY = 68.2, tailStrike = 4.5, gndDrag = 0.17 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 62428, reach = { 57 },
 engines = { { 22, 0, 0 } }, wheels = { { -3, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 51, 0, -23, face = "east", pitch = 0.5, roll = 0.5 }, { 51, 0, 23, face = "up", pitch = 0.5, roll = -0.5 }, { 52, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 31, tipH = 3.6, tail = 33, tailH = 2.4, nose = 25, noseH = 2.4 }, inertia = { 888080, 888080, 52246 } }
