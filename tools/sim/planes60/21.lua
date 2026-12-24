-- sz=0.35 mass=176 wl=0.72 engines=1 thrust=2.6 span=13 tail=11 elevons=1 taildragger=1 fwd=0
return { P = { mass = 176, N = 64, K0 = 64, thrustMax = 9270, dragK = 28, elEff = 0.2434, qDamp = 0.94, Ma = 0.01959, alpha0 = 4.9,
 ailEff = 0.1879, pDamp = 1.45, gearY = 66.2, tailStrike = 5.7, gndDrag = 0.13 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 6257, reach = { 40 },
 engines = { { 22, 0, 0 } }, wheels = { { 18, -2, -3 }, { 18, -2, 3 }, { 29, -1, 0 } },
 surf = { { 29, 0, -9, face = "south", pitch = 0.5, roll = 0.5 }, { 29, 0, 9, face = "east", pitch = 0.5, roll = -0.5 }, { 30, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 13, tipH = 1.8, tail = 11, tailH = 1.2, nose = 12, noseH = 1.2 }, inertia = { 10648, 10648, 991 } }
