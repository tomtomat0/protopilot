-- sz=0.94 mass=1800 wl=0.94 engines=2 thrust=1.9 span=37 tail=26 elevons=0 taildragger=1 fwd=1
return { P = { mass = 1800, N = 502, K0 = 502, thrustMax = 71083, dragK = 288, elEff = 0.0359, qDamp = 0.52, Ma = 0.00374, alpha0 = 3.1,
 ailEff = 0.0298, pDamp = 0.41, gearY = 69.2, tailStrike = 6.0, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 23990, reach = { 50 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -5, -3 }, { 18, -5, 3 }, { 44, -4, 0 } },
 surf = { { 21, 1, -27, face = "east", roll = 1 }, { 21, 1, 27, face = "north", roll = -1 }, { 45, 1, -2, face = "south", pitch = 1 }, { 45, 1, 2, face = "south", pitch = 1 }, { 45, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 37, tipH = 4.5, tail = 26, tailH = 3.0, nose = 34, noseH = 3.0 }, inertia = { 608400, 608400, 82140 } }
