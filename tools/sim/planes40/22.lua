-- sz=2.02 mass=9133 wl=0.47 engines=3 thrust=1.4 span=62 tail=68 elevons=0 taildragger=1 fwd=2
return { P = { mass = 9133, N = 5098, K0 = 5098, thrustMax = 256381, dragK = 1461, elEff = 0.0431, qDamp = 0.33, Ma = 0.00235, alpha0 = 4.7,
 ailEff = 0.0084, pDamp = 0.22, gearY = 74.2, tailStrike = 4.6, gndDrag = 0.16 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 57686, reach = { 92 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 18, -10, -3 }, { 18, -10, 3 }, { 86, -9, 0 } },
 surf = { { 21, 1, -46, face = "south", roll = 1 }, { 21, 1, 46, face = "west", roll = -1 }, { 87, 1, -2, face = "up", pitch = 1 }, { 87, 1, 2, face = "east", pitch = 1 }, { 87, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 62, tipH = 9.0, tail = 68, tailH = 6.0, nose = 56, noseH = 6.0 }, inertia = { 21115496, 21115496, 1170242 } }
