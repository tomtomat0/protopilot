-- planes60/15 with landing flaps
-- sz=1.08 mass=1881 wl=1.21 engines=2 thrust=2.8 span=44 tail=40 elevons=0 taildragger=0 fwd=2
return { P = { flapS = 0.25, flapDeg = 90, flapX = 3.0, mass = 1881, N = 408, K0 = 408, thrustMax = 108173, dragK = 301, elEff = 0.0892, qDamp = 0.48, Ma = 0.00725, alpha0 = 5.9,
 ailEff = 0.0102, pDamp = 0.34, gearY = 69.2, tailStrike = 4.5, gndDrag = 0.16 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 36508, reach = { 64 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -15, -5, 0 }, { 22, -5, -3 }, { 22, -5, 3 } },
 surf = { { 23, 0, -9, face = "east", flap = 1 }, { 23, 0, 9, face = "south", flap = 1 }, { 21, 1, -33, face = "west", roll = 1 }, { 21, 1, 33, face = "down", roll = -1 }, { 59, 1, -2, face = "west", pitch = 1 }, { 59, 1, 2, face = "west", pitch = 1 }, { 59, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 44, tipH = 4.5, tail = 40, tailH = 3.0, nose = 37, noseH = 3.0 }, inertia = { 1504800, 1504800, 121387 } }
