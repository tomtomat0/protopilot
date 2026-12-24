-- sz=0.88 mass=1392 wl=0.48 engines=2 thrust=3.0 span=25 tail=26 elevons=1 taildragger=0 fwd=1
return { P = { mass = 1392, N = 768, K0 = 768, thrustMax = 84344, dragK = 223, elEff = 0.0393, qDamp = 0.54, Ma = 0.00188, alpha0 = 3.5,
 ailEff = 0.0214, pDamp = 0.66, gearY = 68.2, tailStrike = 4.8, gndDrag = 0.18 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 28466, reach = { 50 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 1, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 44, 0, -18, face = "east", pitch = 0.5, roll = 0.5 }, { 44, 0, 18, face = "east", pitch = 0.5, roll = -0.5 }, { 45, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 25, tipH = 3.6, tail = 26, tailH = 2.4, nose = 21, noseH = 2.4 }, inertia = { 470496, 470496, 29000 } }
