-- sz=0.85 mass=1797 wl=1.27 engines=2 thrust=1.3 span=38 tail=27 elevons=1 taildragger=0 fwd=3
return { P = { mass = 1797, N = 372, K0 = 372, thrustMax = 49740, dragK = 288, elEff = 0.1818, qDamp = 0.55, Ma = 0.01742, alpha0 = 5.4,
 ailEff = 0.0181, pDamp = 0.40, gearY = 68.2, tailStrike = 4.7, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 3, rr = { 0, 0, -1 }, engKN = 16787, reach = { 51 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -1, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 45, 0, -28, face = "west", pitch = 0.5, roll = 0.5 }, { 45, 0, 28, face = "west", pitch = 0.5, roll = -0.5 }, { 46, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 38, tipH = 3.6, tail = 27, tailH = 2.4, nose = 23, noseH = 2.4 }, inertia = { 655006, 655006, 86496 } }
