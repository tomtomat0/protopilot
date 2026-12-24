-- planes60/14 with landing flaps
-- sz=0.57 mass=565 wl=1.12 engines=2 thrust=1.3 span=21 tail=16 elevons=0 taildragger=0 fwd=1
return { P = { flapS = 0.15, flapDeg = 30, flapX = 1.5, mass = 565, N = 132, K0 = 132, thrustMax = 14573, dragK = 90, elEff = 0.0914, qDamp = 0.70, Ma = 0.00616, alpha0 = 3.3,
 ailEff = 0.1601, pDamp = 0.82, gearY = 67.2, tailStrike = 5.9, gndDrag = 0.09 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 4918, reach = { 40 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 2, -3, 0 }, { 22, -3, -2 }, { 22, -3, 2 } },
 surf = { { 22, 0, -4, face = "east", flap = 1 }, { 22, 0, 4, face = "south", flap = 1 }, { 21, 1, -15, face = "south", roll = 1 }, { 21, 1, 15, face = "north", roll = -1 }, { 35, 1, -2, face = "west", pitch = 1 }, { 35, 1, 2, face = "south", pitch = 1 }, { 35, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 21, tipH = 2.7, tail = 16, tailH = 1.8, nose = 20, noseH = 1.8 }, inertia = { 72320, 72320, 8306 } }
