-- sz=0.75 mass=1379 wl=0.48 engines=2 thrust=2.3 span=32 tail=20 elevons=0 taildragger=0 fwd=1
return { P = { mass = 1379, N = 759, K0 = 759, thrustMax = 65884, dragK = 221, elEff = 0.0844, qDamp = 0.60, Ma = 0.00697, alpha0 = 4.9,
 ailEff = 0.0598, pDamp = 0.49, gearY = 68.2, tailStrike = 6.3, gndDrag = 0.12 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 22236, reach = { 44 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -4, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 21, 1, -24, face = "up", roll = 1 }, { 21, 1, 24, face = "down", roll = -1 }, { 39, 1, -2, face = "east", pitch = 1 }, { 39, 1, 2, face = "north", pitch = 1 }, { 39, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 32, tipH = 3.6, tail = 20, tailH = 2.4, nose = 26, noseH = 2.4 }, inertia = { 275800, 275800, 47070 } }
