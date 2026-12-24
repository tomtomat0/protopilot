-- planes60/46 with landing flaps
-- sz=0.88 mass=1253 wl=0.81 engines=3 thrust=2.0 span=31 tail=21 elevons=0 taildragger=1 fwd=2
return { P = { flapS = 0.20, flapDeg = 30, flapX = 1.5, mass = 1253, N = 407, K0 = 407, thrustMax = 51108, dragK = 200, elEff = 0.1389, qDamp = 0.54, Ma = 0.00614, alpha0 = 4.7,
 ailEff = 0.0156, pDamp = 0.51, gearY = 68.2, tailStrike = 6.0, gndDrag = 0.10 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 11499, reach = { 45 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 18, -4, -3 }, { 18, -4, 3 }, { 39, -3, 0 } },
 surf = { { 22, 0, -6, face = "east", flap = 1 }, { 22, 0, 6, face = "south", flap = 1 }, { 21, 1, -23, face = "down", roll = 1 }, { 21, 1, 23, face = "south", roll = -1 }, { 40, 1, -2, face = "north", pitch = 1 }, { 40, 1, 2, face = "south", pitch = 1 }, { 40, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 31, tipH = 3.6, tail = 21, tailH = 2.4, nose = 32, noseH = 2.4 }, inertia = { 276286, 276286, 40138 } }
