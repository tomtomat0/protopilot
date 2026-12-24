-- planes60/18 with landing flaps
-- sz=0.51 mass=439 wl=1.24 engines=1 thrust=2.7 span=24 tail=14 elevons=0 taildragger=0 fwd=2
return { P = { flapS = 0.12, flapDeg = 25, flapX = 1.0, mass = 439, N = 93, K0 = 93, thrustMax = 24238, dragK = 70, elEff = 0.0998, qDamp = 0.75, Ma = 0.00834, alpha0 = 4.4,
 ailEff = 0.1311, pDamp = 0.70, gearY = 67.2, tailStrike = 6.7, gndDrag = 0.16 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 16360, reach = { 40 },
 engines = { { 22, 0, 0 } }, wheels = { { 3, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 21, 0, -5, face = "east", flap = 1 }, { 21, 0, 5, face = "south", flap = 1 }, { 21, 1, -18, face = "down", roll = 1 }, { 21, 1, 18, face = "north", roll = -1 }, { 33, 1, -2, face = "east", pitch = 1 }, { 33, 1, 2, face = "east", pitch = 1 }, { 33, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 24, tipH = 2.7, tail = 14, tailH = 1.8, nose = 19, noseH = 1.8 }, inertia = { 43022, 43022, 8429 } }
