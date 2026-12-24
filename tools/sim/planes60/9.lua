-- sz=0.53 mass=410 wl=0.86 engines=2 thrust=2.6 span=25 tail=18 elevons=1 taildragger=0 fwd=3
return { P = { mass = 410, N = 125, K0 = 125, thrustMax = 22241, dragK = 66, elEff = 0.1916, qDamp = 0.73, Ma = 0.00877, alpha0 = 5.3,
 ailEff = 0.0669, pDamp = 0.66, gearY = 67.2, tailStrike = 5.2, gndDrag = 0.09 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 7506, reach = { 42 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 3, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 36, 0, -18, face = "west", pitch = 0.5, roll = 0.5 }, { 36, 0, 18, face = "north", pitch = 0.5, roll = -0.5 }, { 37, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 25, tipH = 2.7, tail = 18, tailH = 1.8, nose = 19, noseH = 1.8 }, inertia = { 66420, 66420, 8542 } }
