-- planes60/33 with landing flaps
-- sz=2.12 mass=10287 wl=0.68 engines=2 thrust=2.2 span=79 tail=78 elevons=0 taildragger=0 fwd=0
return { P = { flapS = 0.20, flapDeg = 45, flapX = 6.0, mass = 10287, N = 3978, K0 = 3978, thrustMax = 465792, dragK = 1646, elEff = 0.0121, qDamp = 0.32, Ma = 0.00060, alpha0 = 4.8,
 ailEff = 0.0216, pDamp = 0.17, gearY = 75.2, tailStrike = 4.5, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 157205, reach = { 102 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -60, -11, 0 }, { 22, -11, -6 }, { 22, -11, 6 } },
 surf = { { 26, 0, -16, face = "east", flap = 1 }, { 26, 0, 16, face = "south", flap = 1 }, { 21, 1, -59, face = "north", roll = 1 }, { 21, 1, 59, face = "up", roll = -1 }, { 97, 1, -2, face = "west", pitch = 1 }, { 97, 1, 2, face = "down", pitch = 1 }, { 97, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 79, tipH = 9.9, tail = 78, tailH = 6.6, nose = 82, noseH = 6.6 }, inertia = { 31293054, 31293054, 2140039 } }
