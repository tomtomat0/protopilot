-- sz=2.05 mass=12818 wl=1.26 engines=4 thrust=2.9 span=97 tail=67 elevons=0 taildragger=1 fwd=3
return { P = { mass = 12818, N = 2664, K0 = 2664, thrustMax = 752780, dragK = 2051, elEff = 0.0090, qDamp = 0.32, Ma = 0.00050, alpha0 = 4.1,
 ailEff = 0.0031, pDamp = 0.13, gearY = 74.2, tailStrike = 4.7, gndDrag = 0.13 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 127032, reach = { 91 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 18, -10, -3 }, { 18, -10, 3 }, { 85, -9, 0 } },
 surf = { { 21, 1, -72, face = "down", roll = 1 }, { 21, 1, 72, face = "down", roll = -1 }, { 86, 1, -2, face = "down", pitch = 1 }, { 86, 1, 2, face = "down", pitch = 1 }, { 86, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 97, tipH = 9.0, tail = 67, tailH = 6.0, nose = 71, noseH = 6.0 }, inertia = { 28770001, 28770001, 4020152 } }
