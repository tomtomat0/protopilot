-- sz=0.47 mass=264 wl=0.59 engines=3 thrust=1.9 span=22 tail=15 elevons=0 taildragger=0 fwd=0
return { P = { mass = 264, N = 117, K0 = 117, thrustMax = 10228, dragK = 42, elEff = 0.1112, qDamp = 0.79, Ma = 0.00808, alpha0 = 5.8,
 ailEff = 0.1410, pDamp = 0.77, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.14 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 2301, reach = { 40 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 4, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -16, face = "south", roll = 1 }, { 21, 1, 16, face = "north", roll = -1 }, { 34, 1, -2, face = "west", pitch = 1 }, { 34, 1, 2, face = "west", pitch = 1 }, { 34, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 22, tipH = 1.8, tail = 15, tailH = 1.2, nose = 18, noseH = 1.2 }, inertia = { 29700, 29700, 4259 } }
