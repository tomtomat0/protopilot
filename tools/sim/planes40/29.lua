-- sz=0.89 mass=1517 wl=1.17 engines=2 thrust=1.2 span=44 tail=27 elevons=1 taildragger=0 fwd=1
return { P = { mass = 1517, N = 341, K0 = 341, thrustMax = 36516, dragK = 243, elEff = 0.0338, qDamp = 0.53, Ma = 0.00165, alpha0 = 4.5,
 ailEff = 0.0452, pDamp = 0.34, gearY = 68.2, tailStrike = 4.7, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 12324, reach = { 51 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 2, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 45, 0, -33, face = "east", pitch = 0.5, roll = 0.5 }, { 45, 0, 33, face = "south", pitch = 0.5, roll = -0.5 }, { 46, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 44, tipH = 3.6, tail = 27, tailH = 2.4, nose = 20, noseH = 2.4 }, inertia = { 552946, 552946, 97897 } }
