-- planes60/19 with landing flaps
-- sz=1.81 mass=11681 wl=0.57 engines=4 thrust=1.4 span=68 tail=45 elevons=0 taildragger=0 fwd=0
return { P = { flapS = 0.20, flapDeg = 30, flapX = 5.0, mass = 11681, N = 5378, K0 = 5378, thrustMax = 342220, dragK = 1869, elEff = 0.0257, qDamp = 0.35, Ma = 0.00140, alpha0 = 5.9,
 ailEff = 0.0089, pDamp = 0.20, gearY = 73.2, tailStrike = 6.3, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 57750, reach = { 69 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { -28, -9, 0 }, { 22, -9, -5 }, { 22, -9, 5 } },
 surf = { { 25, 0, -14, face = "east", flap = 1 }, { 25, 0, 14, face = "south", flap = 1 }, { 21, 1, -51, face = "north", roll = 1 }, { 21, 1, 51, face = "east", roll = -1 }, { 64, 1, -2, face = "south", pitch = 1 }, { 64, 1, 2, face = "east", pitch = 1 }, { 64, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 68, tipH = 8.1, tail = 45, tailH = 5.4, nose = 50, noseH = 5.4 }, inertia = { 11827012, 11827012, 1800431 } }
