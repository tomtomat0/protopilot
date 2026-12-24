-- sz=0.35 mass=144 wl=0.71 engines=2 thrust=2.0 span=16 tail=9 elevons=0 taildragger=1 fwd=2
return { P = { mass = 144, N = 53, K0 = 53, thrustMax = 5886, dragK = 23, elEff = 0.8199, qDamp = 0.94, Ma = 0.03570, alpha0 = 5.3,
 ailEff = 0.1114, pDamp = 1.13, gearY = 66.2, tailStrike = 7.0, gndDrag = 0.07 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 1986, reach = { 40 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -2, -3 }, { 18, -2, 3 }, { 27, -1, 0 } },
 surf = { { 21, 1, -12, face = "up", roll = 1 }, { 21, 1, 12, face = "south", roll = -1 }, { 28, 1, -2, face = "west", pitch = 1 }, { 28, 1, 2, face = "down", pitch = 1 }, { 28, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 16, tipH = 1.8, tail = 9, tailH = 1.2, nose = 11, noseH = 1.2 }, inertia = { 5832, 5832, 1229 } }
