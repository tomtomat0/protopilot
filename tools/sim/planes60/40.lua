-- sz=0.63 mass=813 wl=0.64 engines=2 thrust=1.0 span=24 tail=19 elevons=0 taildragger=0 fwd=0
return { P = { mass = 813, N = 333, K0 = 333, thrustMax = 17384, dragK = 130, elEff = 0.1220, qDamp = 0.66, Ma = 0.01147, alpha0 = 5.7,
 ailEff = 0.0477, pDamp = 0.70, gearY = 67.2, tailStrike = 5.0, gndDrag = 0.20 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 5867, reach = { 43 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 1, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 21, 1, -18, face = "down", roll = 1 }, { 21, 1, 18, face = "west", roll = -1 }, { 38, 1, -2, face = "east", pitch = 1 }, { 38, 1, 2, face = "east", pitch = 1 }, { 38, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 24, tipH = 2.7, tail = 19, tailH = 1.8, nose = 21, noseH = 1.8 }, inertia = { 146746, 146746, 15610 } }
