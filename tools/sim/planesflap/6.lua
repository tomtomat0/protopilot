-- planes60/6 with landing flaps
-- sz=1.97 mass=10394 wl=1.17 engines=2 thrust=1.3 span=55 tail=51 elevons=0 taildragger=0 fwd=2
return { P = { flapS = 0.25, flapDeg = 45, flapX = 5.0, mass = 10394, N = 2329, K0 = 2329, thrustMax = 286729, dragK = 1663, elEff = 0.0785, qDamp = 0.33, Ma = 0.00635, alpha0 = 5.0,
 ailEff = 0.0229, pDamp = 0.26, gearY = 74.2, tailStrike = 6.2, gndDrag = 0.07 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 96771, reach = { 75 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -55, -10, 0 }, { 22, -10, -5 }, { 22, -10, 5 } },
 surf = { { 25, 0, -11, face = "east", flap = 1 }, { 25, 0, 11, face = "south", flap = 1 }, { 21, 1, -41, face = "west", roll = 1 }, { 21, 1, 41, face = "up", roll = -1 }, { 70, 1, -2, face = "west", pitch = 1 }, { 70, 1, 2, face = "up", pitch = 1 }, { 70, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 55, tipH = 9.0, tail = 51, tailH = 6.0, nose = 77, noseH = 6.0 }, inertia = { 13517397, 13517397, 1048062 } }
