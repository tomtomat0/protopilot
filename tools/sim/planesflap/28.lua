-- planes60/28 with landing flaps
-- sz=0.66 mass=736 wl=0.89 engines=4 thrust=2.0 span=29 tail=19 elevons=0 taildragger=0 fwd=0
return { P = { flapS = 0.25, flapDeg = 45, flapX = 2.0, mass = 736, N = 218, K0 = 218, thrustMax = 30431, dragK = 118, elEff = 0.1795, qDamp = 0.64, Ma = 0.01692, alpha0 = 5.6,
 ailEff = 0.0445, pDamp = 0.55, gearY = 67.2, tailStrike = 5.0, gndDrag = 0.17 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 5135, reach = { 43 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { -4, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 22, 0, -8, face = "east", flap = 1 }, { 22, 0, 8, face = "south", flap = 1 }, { 21, 1, -21, face = "east", roll = 1 }, { 21, 1, 21, face = "north", roll = -1 }, { 38, 1, -2, face = "south", pitch = 1 }, { 38, 1, 2, face = "west", pitch = 1 }, { 38, 4, 0, face = "east", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 29, tipH = 2.7, tail = 19, tailH = 1.8, nose = 26, noseH = 1.8 }, inertia = { 132848, 132848, 20633 } }
