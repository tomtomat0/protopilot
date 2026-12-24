-- planes60/31 with landing flaps
-- sz=2.14 mass=17823 wl=1.17 engines=2 thrust=2.0 span=71 tail=64 elevons=0 taildragger=0 fwd=0
return { P = { flapS = 0.25, flapDeg = 30, flapX = 6.0, mass = 17823, N = 4001, K0 = 4001, thrustMax = 739187, dragK = 2852, elEff = 0.0324, qDamp = 0.32, Ma = 0.00324, alpha0 = 4.3,
 ailEff = 0.0140, pDamp = 0.19, gearY = 75.2, tailStrike = 5.4, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 249476, reach = { 88 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -32, -11, 0 }, { 22, -11, -6 }, { 22, -11, 6 } },
 surf = { { 26, 0, -14, face = "east", flap = 1 }, { 26, 0, 14, face = "south", flap = 1 }, { 21, 1, -53, face = "west", roll = 1 }, { 21, 1, 53, face = "east", roll = -1 }, { 83, 1, -2, face = "down", pitch = 1 }, { 83, 1, 2, face = "north", pitch = 1 }, { 83, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 71, tipH = 9.9, tail = 64, tailH = 6.6, nose = 54, noseH = 6.6 }, inertia = { 36501504, 36501504, 2994858 } }
