-- sz=0.42 mass=305 wl=0.99 engines=3 thrust=2.7 span=21 tail=13 elevons=0 taildragger=0 fwd=0
return { P = { mass = 305, N = 81, K0 = 81, thrustMax = 16808, dragK = 49, elEff = 0.1349, qDamp = 0.85, Ma = 0.01353, alpha0 = 4.3,
 ailEff = 0.0747, pDamp = 0.82, gearY = 66.2, tailStrike = 4.8, gndDrag = 0.07 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 3782, reach = { 40 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 6, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 21, 1, -15, face = "down", roll = 1 }, { 21, 1, 15, face = "down", roll = -1 }, { 32, 1, -2, face = "west", pitch = 1 }, { 32, 1, 2, face = "up", pitch = 1 }, { 32, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 21, tipH = 1.8, tail = 13, tailH = 1.2, nose = 16, noseH = 1.2 }, inertia = { 25772, 25772, 4484 } }
