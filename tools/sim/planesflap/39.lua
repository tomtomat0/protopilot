-- planes60/39 with landing flaps
-- sz=1.73 mass=7553 wl=0.70 engines=4 thrust=2.0 span=86 tail=49 elevons=0 taildragger=0 fwd=1
return { P = { flapS = 0.15, flapDeg = 25, flapX = 3.0, mass = 7553, N = 2849, K0 = 2849, thrustMax = 305577, dragK = 1208, elEff = 0.0249, qDamp = 0.36, Ma = 0.00147, alpha0 = 5.0,
 ailEff = 0.0037, pDamp = 0.15, gearY = 73.2, tailStrike = 5.8, gndDrag = 0.08 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 51566, reach = { 73 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { -29, -9, 0 }, { 22, -9, -5 }, { 22, -9, 5 } },
 surf = { { 23, 0, -17, face = "east", flap = 1 }, { 23, 0, 17, face = "south", flap = 1 }, { 21, 1, -64, face = "up", roll = 1 }, { 21, 1, 64, face = "south", roll = -1 }, { 68, 1, -2, face = "west", pitch = 1 }, { 68, 1, 2, face = "up", pitch = 1 }, { 68, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 86, tipH = 8.1, tail = 49, tailH = 5.4, nose = 51, noseH = 5.4 }, inertia = { 9067376, 9067376, 1862066 } }
