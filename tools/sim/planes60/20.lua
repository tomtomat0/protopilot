-- sz=1.83 mass=8644 wl=1.03 engines=2 thrust=1.5 span=73 tail=68 elevons=1 taildragger=1 fwd=1
return { P = { mass = 8644, N = 2202, K0 = 2202, thrustMax = 272199, dragK = 1383, elEff = 0.0469, qDamp = 0.35, Ma = 0.00380, alpha0 = 5.2,
 ailEff = 0.0064, pDamp = 0.18, gearY = 73.2, tailStrike = 4.5, gndDrag = 0.16 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 91867, reach = { 92 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -9, -3 }, { 18, -9, 3 }, { 86, -8, 0 } },
 surf = { { 86, 0, -54, face = "east", pitch = 0.5, roll = 0.5 }, { 86, 0, 54, face = "south", pitch = 0.5, roll = -0.5 }, { 87, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 73, tipH = 8.1, tail = 68, tailH = 5.4, nose = 60, noseH = 5.4 }, inertia = { 19984928, 19984928, 1535463 } }
