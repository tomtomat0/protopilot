-- sz=1.09 mass=3099 wl=1.26 engines=2 thrust=1.1 span=37 tail=35 elevons=0 taildragger=0 fwd=1
return { P = { mass = 3099, N = 644, K0 = 644, thrustMax = 72971, dragK = 496, elEff = 0.1051, qDamp = 0.47, Ma = 0.00983, alpha0 = 5.2,
 ailEff = 0.0252, pDamp = 0.41, gearY = 69.2, tailStrike = 4.5, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 24628, reach = { 59 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -7, -5, 0 }, { 22, -5, -3 }, { 22, -5, 3 } },
 surf = { { 21, 1, -27, face = "west", roll = 1 }, { 21, 1, 27, face = "up", roll = -1 }, { 54, 1, -2, face = "east", pitch = 1 }, { 54, 1, 2, face = "south", pitch = 1 }, { 54, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 37, tipH = 4.5, tail = 35, tailH = 3.0, nose = 29, noseH = 3.0 }, inertia = { 1898138, 1898138, 141418 } }
