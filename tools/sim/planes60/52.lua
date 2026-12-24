-- sz=0.31 mass=90 wl=1.19 engines=4 thrust=1.1 span=15 tail=10 elevons=1 taildragger=0 fwd=2
return { P = { mass = 90, N = 20, K0 = 20, thrustMax = 1973, dragK = 14, elEff = 0.4605, qDamp = 1.01, Ma = 0.02900, alpha0 = 3.6,
 ailEff = 0.1181, pDamp = 1.22, gearY = 66.2, tailStrike = 6.3, gndDrag = 0.09 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 333, reach = { 40 },
 engines = { { 22, 0, -6 }, { 22, 0, -2 }, { 22, 0, 2 }, { 22, 0, 6 } }, wheels = { { 11, -2, 0 }, { 22, -2, -2 }, { 22, -2, 2 } },
 surf = { { 28, 0, -11, face = "north", pitch = 0.5, roll = 0.5 }, { 28, 0, 11, face = "south", pitch = 0.5, roll = -0.5 }, { 29, 4, 0, face = "west", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 15, tipH = 1.8, tail = 10, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 4500, 4500, 675 } }
