-- planes60/41 with landing flaps
-- sz=1.36 mass=4584 wl=1.22 engines=3 thrust=2.2 span=38 tail=34 elevons=0 taildragger=0 fwd=2
return { P = { flapS = 0.30, flapDeg = 30, flapX = 4.0, mass = 4584, N = 988, K0 = 988, thrustMax = 204496, dragK = 733, elEff = 0.1313, qDamp = 0.42, Ma = 0.01349, alpha0 = 5.1,
 ailEff = 0.0414, pDamp = 0.40, gearY = 71.2, tailStrike = 6.5, gndDrag = 0.08 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 46012, reach = { 58 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { -26, -7, 0 }, { 22, -7, -4 }, { 22, -7, 4 } },
 surf = { { 24, 0, -8, face = "east", flap = 1 }, { 24, 0, 8, face = "south", flap = 1 }, { 21, 1, -28, face = "west", roll = 1 }, { 21, 1, 28, face = "south", roll = -1 }, { 53, 1, -2, face = "down", pitch = 1 }, { 53, 1, 2, face = "up", pitch = 1 }, { 53, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 38, tipH = 6.3, tail = 34, tailH = 4.2, nose = 48, noseH = 4.2 }, inertia = { 2649552, 2649552, 220643 } }
