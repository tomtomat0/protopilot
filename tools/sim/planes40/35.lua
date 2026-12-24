-- sz=0.90 mass=1978 wl=1.09 engines=2 thrust=1.6 span=45 tail=29 elevons=0 taildragger=1 fwd=2
return { P = { mass = 1978, N = 478, K0 = 478, thrustMax = 63775, dragK = 316, elEff = 0.1199, qDamp = 0.53, Ma = 0.01193, alpha0 = 5.8,
 ailEff = 0.0511, pDamp = 0.33, gearY = 68.2, tailStrike = 4.5, gndDrag = 0.06 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 21524, reach = { 53 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -4, -3 }, { 18, -4, 3 }, { 47, -3, 0 } },
 surf = { { 21, 1, -33, face = "up", roll = 1 }, { 21, 1, 33, face = "east", roll = -1 }, { 48, 1, -2, face = "up", pitch = 1 }, { 48, 1, 2, face = "up", pitch = 1 }, { 48, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 45, tipH = 3.6, tail = 29, tailH = 2.4, nose = 31, noseH = 2.4 }, inertia = { 831749, 831749, 133515 } }
