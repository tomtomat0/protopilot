-- sz=0.74 mass=1112 wl=1.24 engines=3 thrust=1.9 span=35 tail=20 elevons=0 taildragger=0 fwd=0
return { P = { mass = 1112, N = 236, K0 = 236, thrustMax = 43423, dragK = 178, elEff = 0.1232, qDamp = 0.60, Ma = 0.00763, alpha0 = 3.3,
 ailEff = 0.0409, pDamp = 0.44, gearY = 68.2, tailStrike = 6.3, gndDrag = 0.17 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 9770, reach = { 44 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { -5, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 21, 1, -26, face = "west", roll = 1 }, { 21, 1, 26, face = "west", roll = -1 }, { 39, 1, -2, face = "up", pitch = 1 }, { 39, 1, 2, face = "east", pitch = 1 }, { 39, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 35, tipH = 3.6, tail = 20, tailH = 2.4, nose = 27, noseH = 2.4 }, inertia = { 222400, 222400, 45407 } }
