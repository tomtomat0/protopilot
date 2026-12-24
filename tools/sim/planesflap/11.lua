-- planes60/11 with landing flaps
-- sz=0.87 mass=1810 wl=1.23 engines=2 thrust=2.5 span=39 tail=22 elevons=0 taildragger=0 fwd=2
return { P = { flapS = 0.20, flapDeg = 20, flapX = 2.0, mass = 1810, N = 385, K0 = 385, thrustMax = 92398, dragK = 290, elEff = 0.0887, qDamp = 0.54, Ma = 0.00513, alpha0 = 3.0,
 ailEff = 0.0136, pDamp = 0.39, gearY = 68.2, tailStrike = 5.7, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 31184, reach = { 46 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -5, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 22, 0, -8, face = "east", flap = 1 }, { 22, 0, 8, face = "south", flap = 1 }, { 21, 1, -29, face = "north", roll = 1 }, { 21, 1, 29, face = "north", roll = -1 }, { 41, 1, -2, face = "up", pitch = 1 }, { 41, 1, 2, face = "north", pitch = 1 }, { 41, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 39, tipH = 3.6, tail = 22, tailH = 2.4, nose = 27, noseH = 2.4 }, inertia = { 438020, 438020, 91767 } }
