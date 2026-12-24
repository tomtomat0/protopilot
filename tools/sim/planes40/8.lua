-- sz=0.47 mass=476 wl=0.56 engines=1 thrust=1.2 span=16 tail=18 elevons=0 taildragger=0 fwd=3
return { P = { mass = 476, N = 224, K0 = 224, thrustMax = 11428, dragK = 76, elEff = 0.1978, qDamp = 0.79, Ma = 0.01551, alpha0 = 5.7,
 ailEff = 0.0987, pDamp = 1.13, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.11 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 7714, reach = { 42 },
 engines = { { 22, 0, 0 } }, wheels = { { 10, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -12, face = "south", roll = 1 }, { 21, 1, 12, face = "down", roll = -1 }, { 37, 1, -2, face = "up", pitch = 1 }, { 37, 1, 2, face = "west", pitch = 1 }, { 37, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 16, tipH = 1.8, tail = 18, tailH = 1.2, nose = 12, noseH = 1.2 }, inertia = { 77112, 77112, 4062 } }
