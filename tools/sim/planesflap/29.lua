-- planes60/29 with landing flaps
-- sz=0.70 mass=1083 wl=0.67 engines=4 thrust=2.2 span=30 tail=20 elevons=0 taildragger=0 fwd=0
return { P = { flapS = 0.10, flapDeg = 25, flapX = 2.0, mass = 1083, N = 427, K0 = 427, thrustMax = 49173, dragK = 173, elEff = 0.2584, qDamp = 0.62, Ma = 0.02574, alpha0 = 3.5,
 ailEff = 0.0461, pDamp = 0.53, gearY = 68.2, tailStrike = 6.3, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 8298, reach = { 44 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 5, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 22, 0, -8, face = "east", flap = 1 }, { 22, 0, 8, face = "south", flap = 1 }, { 21, 1, -22, face = "up", roll = 1 }, { 21, 1, 22, face = "up", roll = -1 }, { 39, 1, -2, face = "west", pitch = 1 }, { 39, 1, 2, face = "east", pitch = 1 }, { 39, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 30, tipH = 3.6, tail = 20, tailH = 2.4, nose = 17, noseH = 2.4 }, inertia = { 216600, 216600, 32490 } }
