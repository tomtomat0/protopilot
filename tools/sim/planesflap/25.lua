-- planes60/25 with landing flaps
-- sz=0.45 mass=221 wl=0.64 engines=3 thrust=1.9 span=22 tail=17 elevons=0 taildragger=0 fwd=0
return { P = { flapS = 0.20, flapDeg = 20, flapX = 1.5, mass = 221, N = 90, K0 = 90, thrustMax = 8810, dragK = 35, elEff = 0.3195, qDamp = 0.81, Ma = 0.03003, alpha0 = 3.9,
 ailEff = 0.1510, pDamp = 0.77, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 1982, reach = { 41 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 7, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 22, 0, -6, face = "east", flap = 1 }, { 22, 0, 6, face = "south", flap = 1 }, { 21, 1, -16, face = "down", roll = 1 }, { 21, 1, 16, face = "up", roll = -1 }, { 36, 1, -2, face = "north", pitch = 1 }, { 36, 1, 2, face = "east", pitch = 1 }, { 36, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 22, tipH = 1.8, tail = 17, tailH = 1.2, nose = 15, noseH = 1.2 }, inertia = { 31934, 31934, 3565 } }
