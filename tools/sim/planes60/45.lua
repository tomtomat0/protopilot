-- sz=1.33 mass=3765 wl=0.81 engines=4 thrust=2.9 span=67 tail=43 elevons=0 taildragger=1 fwd=2
return { P = { mass = 3765, N = 1216, K0 = 1216, thrustMax = 225374, dragK = 602, elEff = 0.0341, qDamp = 0.42, Ma = 0.00196, alpha0 = 3.4,
 ailEff = 0.0092, pDamp = 0.20, gearY = 71.2, tailStrike = 5.1, gndDrag = 0.14 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 38032, reach = { 67 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 18, -7, -3 }, { 18, -7, 3 }, { 61, -6, 0 } },
 surf = { { 21, 1, -50, face = "west", roll = 1 }, { 21, 1, 50, face = "north", roll = -1 }, { 62, 1, -2, face = "north", pitch = 1 }, { 62, 1, 2, face = "west", pitch = 1 }, { 62, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 67, tipH = 6.3, tail = 43, tailH = 4.2, nose = 44, noseH = 4.2 }, inertia = { 3480742, 3480742, 563370 } }
