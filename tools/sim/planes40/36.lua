-- sz=0.58 mass=783 wl=1.27 engines=2 thrust=2.8 span=16 tail=19 elevons=1 taildragger=1 fwd=2
return { P = { mass = 783, N = 162, K0 = 162, thrustMax = 44171, dragK = 125, elEff = 0.2158, qDamp = 0.70, Ma = 0.01041, alpha0 = 4.2,
 ailEff = 0.0938, pDamp = 1.13, gearY = 67.2, tailStrike = 5.0, gndDrag = 0.12 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 14908, reach = { 43 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -3, -3 }, { 18, -3, 3 }, { 37, -2, 0 } },
 surf = { { 37, 0, -12, face = "south", pitch = 0.5, roll = 0.5 }, { 37, 0, 12, face = "north", pitch = 0.5, roll = -0.5 }, { 38, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 16, tipH = 2.7, tail = 19, tailH = 1.8, nose = 15, noseH = 1.8 }, inertia = { 141332, 141332, 6682 } }
