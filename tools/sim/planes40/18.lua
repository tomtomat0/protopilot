-- sz=0.43 mass=324 wl=0.73 engines=2 thrust=2.9 span=18 tail=12 elevons=1 taildragger=0 fwd=0
return { P = { mass = 324, N = 116, K0 = 116, thrustMax = 19299, dragK = 52, elEff = 0.5787, qDamp = 0.83, Ma = 0.04358, alpha0 = 5.3,
 ailEff = 0.0502, pDamp = 0.98, gearY = 66.2, tailStrike = 5.2, gndDrag = 0.08 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 6514, reach = { 40 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 10, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 30, 0, -13, face = "down", pitch = 0.5, roll = 0.5 }, { 30, 0, 13, face = "down", pitch = 0.5, roll = -0.5 }, { 31, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 18, tipH = 1.8, tail = 12, tailH = 1.2, nose = 12, noseH = 1.2 }, inertia = { 23328, 23328, 3499 } }
