-- planes60/5 with landing flaps
-- sz=0.60 mass=853 wl=0.68 engines=4 thrust=1.0 span=21 tail=15 elevons=0 taildragger=1 fwd=0
return { P = { flapS = 0.20, flapDeg = 25, flapX = 1.5, mass = 853, N = 328, K0 = 328, thrustMax = 18088, dragK = 136, elEff = 0.3862, qDamp = 0.68, Ma = 0.02715, alpha0 = 5.7,
 ailEff = 0.1386, pDamp = 0.82, gearY = 67.2, tailStrike = 6.3, gndDrag = 0.14 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 3052, reach = { 40 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 18, -3, -3 }, { 18, -3, 3 }, { 33, -2, 0 } },
 surf = { { 22, 0, -4, face = "east", flap = 1 }, { 22, 0, 4, face = "south", flap = 1 }, { 21, 1, -15, face = "south", roll = 1 }, { 21, 1, 15, face = "down", roll = -1 }, { 34, 1, -2, face = "east", pitch = 1 }, { 34, 1, 2, face = "south", pitch = 1 }, { 34, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 21, tipH = 2.7, tail = 15, tailH = 1.8, nose = 23, noseH = 1.8 }, inertia = { 95962, 95962, 12539 } }
