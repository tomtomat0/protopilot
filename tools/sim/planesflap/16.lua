-- planes60/16 with landing flaps
-- sz=0.72 mass=1289 wl=0.89 engines=4 thrust=1.3 span=32 tail=27 elevons=0 taildragger=0 fwd=2
return { P = { flapS = 0.20, flapDeg = 60, flapX = 2.0, mass = 1289, N = 381, K0 = 381, thrustMax = 34391, dragK = 206, elEff = 0.1844, qDamp = 0.61, Ma = 0.01075, alpha0 = 4.9,
 ailEff = 0.0193, pDamp = 0.49, gearY = 68.2, tailStrike = 4.7, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 5804, reach = { 51 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 6, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 22, 0, -8, face = "east", flap = 1 }, { 22, 0, 8, face = "south", flap = 1 }, { 21, 1, -24, face = "north", roll = 1 }, { 21, 1, 24, face = "west", roll = -1 }, { 46, 1, -2, face = "down", pitch = 1 }, { 46, 1, 2, face = "west", pitch = 1 }, { 46, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 32, tipH = 3.6, tail = 27, tailH = 2.4, nose = 16, noseH = 2.4 }, inertia = { 469840, 469840, 43998 } }
