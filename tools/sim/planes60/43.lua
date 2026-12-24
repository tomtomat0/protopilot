-- sz=0.50 mass=347 wl=1.24 engines=4 thrust=1.6 span=16 tail=14 elevons=1 taildragger=0 fwd=0
return { P = { mass = 347, N = 73, K0 = 73, thrustMax = 11465, dragK = 56, elEff = 0.1470, qDamp = 0.76, Ma = 0.00813, alpha0 = 4.5,
 ailEff = 0.0563, pDamp = 1.13, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.12 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1935, reach = { 40 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 11, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 32, 0, -12, face = "east", pitch = 0.5, roll = 0.5 }, { 32, 0, 12, face = "down", pitch = 0.5, roll = -0.5 }, { 33, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 16, tipH = 1.8, tail = 14, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 34006, 34006, 2961 } }
