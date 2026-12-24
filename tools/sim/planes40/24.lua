-- sz=1.24 mass=4547 wl=0.61 engines=2 thrust=1.4 span=54 tail=31 elevons=1 taildragger=0 fwd=0
return { P = { mass = 4547, N = 1972, K0 = 1972, thrustMax = 129479, dragK = 728, elEff = 0.0345, qDamp = 0.44, Ma = 0.00248, alpha0 = 5.2,
 ailEff = 0.0255, pDamp = 0.26, gearY = 70.2, tailStrike = 6.1, gndDrag = 0.15 },
 com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 43699, reach = { 55 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -22, -6, 0 }, { 22, -6, -3 }, { 22, -6, 3 } },
 surf = { { 49, 0, -40, face = "up", pitch = 0.5, roll = 0.5 }, { 49, 0, 40, face = "east", pitch = 0.5, roll = -0.5 }, { 50, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 54, tipH = 5.4, tail = 31, tailH = 3.6, nose = 44, noseH = 3.6 }, inertia = { 2184834, 2184834, 441968 } }
