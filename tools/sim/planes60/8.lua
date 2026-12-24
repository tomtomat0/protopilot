-- sz=1.00 mass=2099 wl=0.74 engines=2 thrust=2.5 span=44 tail=28 elevons=1 taildragger=1 fwd=2
return { P = { mass = 2099, N = 745, K0 = 745, thrustMax = 107017, dragK = 336, elEff = 0.0314, qDamp = 0.50, Ma = 0.00279, alpha0 = 5.3,
 ailEff = 0.0328, pDamp = 0.34, gearY = 69.2, tailStrike = 5.6, gndDrag = 0.11 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 36118, reach = { 52 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -5, -3 }, { 18, -5, 3 }, { 46, -4, 0 } },
 surf = { { 46, 0, -33, face = "up", pitch = 0.5, roll = 0.5 }, { 46, 0, 33, face = "north", pitch = 0.5, roll = -0.5 }, { 47, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 44, tipH = 4.5, tail = 28, tailH = 3.0, nose = 22, noseH = 3.0 }, inertia = { 822808, 822808, 135455 } }
