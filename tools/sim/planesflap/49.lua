-- planes60/49 with landing flaps
-- sz=1.07 mass=3160 wl=1.21 engines=3 thrust=1.6 span=53 tail=41 elevons=0 taildragger=0 fwd=1
return { P = { flapS = 0.20, flapDeg = 60, flapX = 3.0, mass = 3160, N = 684, K0 = 684, thrustMax = 105418, dragK = 506, elEff = 0.0596, qDamp = 0.48, Ma = 0.00518, alpha0 = 3.3,
 ailEff = 0.0389, pDamp = 0.27, gearY = 69.2, tailStrike = 4.5, gndDrag = 0.09 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 23719, reach = { 65 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { -6, -5, 0 }, { 22, -5, -3 }, { 22, -5, 3 } },
 surf = { { 23, 0, -11, face = "east", flap = 1 }, { 23, 0, 11, face = "south", flap = 1 }, { 21, 1, -39, face = "west", roll = 1 }, { 21, 1, 39, face = "east", roll = -1 }, { 60, 1, -2, face = "down", pitch = 1 }, { 60, 1, 2, face = "west", pitch = 1 }, { 60, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 53, tipH = 4.5, tail = 41, tailH = 3.0, nose = 28, noseH = 3.0 }, inertia = { 2655980, 2655980, 295881 } }
