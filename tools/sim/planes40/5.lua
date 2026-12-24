-- sz=1.04 mass=2807 wl=1.13 engines=4 thrust=1.1 span=40 tail=40 elevons=0 taildragger=0 fwd=1
return { P = { mass = 2807, N = 654, K0 = 654, thrustMax = 60920, dragK = 449, elEff = 0.0977, qDamp = 0.49, Ma = 0.00748, alpha0 = 4.7,
 ailEff = 0.0129, pDamp = 0.38, gearY = 69.2, tailStrike = 4.5, gndDrag = 0.05 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 10280, reach = { 64 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { -13, -5, 0 }, { 22, -5, -3 }, { 22, -5, 3 } },
 surf = { { 21, 1, -30, face = "down", roll = 1 }, { 21, 1, 30, face = "south", roll = -1 }, { 59, 1, -2, face = "north", pitch = 1 }, { 59, 1, 2, face = "down", pitch = 1 }, { 59, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 40, tipH = 4.5, tail = 40, tailH = 3.0, nose = 35, noseH = 3.0 }, inertia = { 2245600, 2245600, 149707 } }
