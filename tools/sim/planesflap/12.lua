-- planes60/12 with landing flaps
-- sz=0.63 mass=828 wl=0.94 engines=4 thrust=2.4 span=23 tail=18 elevons=0 taildragger=0 fwd=2
return { P = { flapS = 0.30, flapDeg = 25, flapX = 2.0, mass = 828, N = 231, K0 = 231, thrustMax = 41480, dragK = 132, elEff = 0.2812, qDamp = 0.66, Ma = 0.02814, alpha0 = 3.3,
 ailEff = 0.0969, pDamp = 0.73, gearY = 67.2, tailStrike = 5.2, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 7000, reach = { 42 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 3, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 22, 0, -8, face = "east", flap = 1 }, { 22, 0, 8, face = "south", flap = 1 }, { 21, 1, -17, face = "north", roll = 1 }, { 21, 1, 17, face = "down", roll = -1 }, { 37, 1, -2, face = "east", pitch = 1 }, { 37, 1, 2, face = "up", pitch = 1 }, { 37, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 23, tipH = 2.7, tail = 18, tailH = 1.8, nose = 19, noseH = 1.8 }, inertia = { 134136, 134136, 14600 } }
