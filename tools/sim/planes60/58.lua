-- sz=0.91 mass=2099 wl=1.13 engines=3 thrust=2.5 span=34 tail=24 elevons=0 taildragger=0 fwd=1
return { P = { mass = 2099, N = 489, K0 = 489, thrustMax = 107301, dragK = 336, elEff = 0.0419, qDamp = 0.53, Ma = 0.00301, alpha0 = 4.8,
 ailEff = 0.0326, pDamp = 0.46, gearY = 69.2, tailStrike = 6.5, gndDrag = 0.09 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 24143, reach = { 48 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { -8, -5, 0 }, { 22, -5, -2 }, { 22, -5, 2 } },
 surf = { { 21, 1, -25, face = "west", roll = 1 }, { 21, 1, 25, face = "up", roll = -1 }, { 43, 1, -2, face = "south", pitch = 1 }, { 43, 1, 2, face = "south", pitch = 1 }, { 43, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 34, tipH = 4.5, tail = 24, tailH = 3.0, nose = 30, noseH = 3.0 }, inertia = { 604512, 604512, 80881 } }
