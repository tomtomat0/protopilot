-- planes60/50 with landing flaps
-- sz=0.80 mass=1628 wl=0.99 engines=3 thrust=1.8 span=22 tail=22 elevons=0 taildragger=0 fwd=1
return { P = { flapS = 0.25, flapDeg = 25, flapX = 2.0, mass = 1628, N = 430, K0 = 430, thrustMax = 60657, dragK = 260, elEff = 0.0747, qDamp = 0.57, Ma = 0.00594, alpha0 = 3.3,
 ailEff = 0.0352, pDamp = 0.77, gearY = 68.2, tailStrike = 5.7, gndDrag = 0.14 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 13648, reach = { 46 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 0, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 22, 0, -6, face = "east", flap = 1 }, { 22, 0, 6, face = "south", flap = 1 }, { 21, 1, -16, face = "down", roll = 1 }, { 21, 1, 16, face = "down", roll = -1 }, { 41, 1, -2, face = "east", pitch = 1 }, { 41, 1, 2, face = "north", pitch = 1 }, { 41, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 22, tipH = 3.6, tail = 22, tailH = 2.4, nose = 22, noseH = 2.4 }, inertia = { 393976, 393976, 26265 } }
