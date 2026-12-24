-- planes60/4 with landing flaps
-- sz=2.16 mass=13729 wl=1.17 engines=2 thrust=2.0 span=64 tail=84 elevons=0 taildragger=0 fwd=1
return { P = { flapS = 0.20, flapDeg = 25, flapX = 4.0, mass = 13729, N = 3092, K0 = 3092, thrustMax = 557853, dragK = 2197, elEff = 0.0061, qDamp = 0.32, Ma = 0.00030, alpha0 = 3.0,
 ailEff = 0.0089, pDamp = 0.21, gearY = 75.2, tailStrike = 4.5, gndDrag = 0.07 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 188275, reach = { 108 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -56, -11, 0 }, { 22, -11, -6 }, { 22, -11, 6 } },
 surf = { { 24, 0, -13, face = "east", flap = 1 }, { 24, 0, 13, face = "south", flap = 1 }, { 21, 1, -48, face = "north", roll = 1 }, { 21, 1, 48, face = "up", roll = -1 }, { 103, 1, -2, face = "east", pitch = 1 }, { 103, 1, 2, face = "east", pitch = 1 }, { 103, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 64, tipH = 9.9, tail = 84, tailH = 6.6, nose = 78, noseH = 6.6 }, inertia = { 48435912, 48435912, 1874466 } }
