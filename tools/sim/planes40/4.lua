-- sz=0.48 mass=280 wl=0.79 engines=2 thrust=1.2 span=14 tail=15 elevons=1 taildragger=0 fwd=2
return { P = { mass = 280, N = 93, K0 = 93, thrustMax = 6779, dragK = 45, elEff = 0.5038, qDamp = 0.78, Ma = 0.04584, alpha0 = 5.5,
 ailEff = 0.0563, pDamp = 1.33, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.09 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 2288, reach = { 40 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 9, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 33, 0, -10, face = "up", pitch = 0.5, roll = 0.5 }, { 33, 0, 10, face = "west", pitch = 0.5, roll = -0.5 }, { 34, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 14, tipH = 1.8, tail = 15, tailH = 1.2, nose = 13, noseH = 1.2 }, inertia = { 31500, 31500, 1829 } }
