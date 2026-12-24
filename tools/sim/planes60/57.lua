-- sz=1.97 mass=13045 wl=0.79 engines=4 thrust=2.2 span=91 tail=69 elevons=0 taildragger=0 fwd=3
return { P = { mass = 13045, N = 4328, K0 = 4328, thrustMax = 598049, dragK = 2087, elEff = 0.0212, qDamp = 0.33, Ma = 0.00142, alpha0 = 5.1,
 ailEff = 0.0060, pDamp = 0.14, gearY = 74.2, tailStrike = 4.6, gndDrag = 0.11 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 100921, reach = { 93 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { -41, -10, 0 }, { 22, -10, -5 }, { 22, -10, 5 } },
 surf = { { 21, 1, -68, face = "south", roll = 1 }, { 21, 1, 68, face = "west", roll = -1 }, { 88, 1, -2, face = "east", pitch = 1 }, { 88, 1, 2, face = "east", pitch = 1 }, { 88, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 91, tipH = 9.0, tail = 69, tailH = 6.0, nose = 63, noseH = 6.0 }, inertia = { 31053622, 31053622, 3600855 } }
