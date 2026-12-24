-- sz=0.78 mass=839 wl=0.84 engines=2 thrust=1.5 span=35 tail=29 elevons=1 taildragger=0 fwd=3
return { P = { mass = 839, N = 263, K0 = 263, thrustMax = 26399, dragK = 134, elEff = 0.0744, qDamp = 0.58, Ma = 0.00679, alpha0 = 5.3,
 ailEff = 0.0829, pDamp = 0.44, gearY = 68.2, tailStrike = 4.5, gndDrag = 0.16 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 8910, reach = { 53 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -8, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 47, 0, -26, face = "east", pitch = 0.5, roll = 0.5 }, { 47, 0, 26, face = "up", pitch = 0.5, roll = -0.5 }, { 48, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 35, tipH = 3.6, tail = 29, tailH = 2.4, nose = 30, noseH = 2.4 }, inertia = { 352800, 352800, 34259 } }
