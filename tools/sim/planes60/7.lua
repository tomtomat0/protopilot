-- sz=0.58 mass=756 wl=0.62 engines=2 thrust=2.3 span=16 tail=17 elevons=1 taildragger=1 fwd=1
return { P = { mass = 756, N = 319, K0 = 319, thrustMax = 35615, dragK = 121, elEff = 0.0946, qDamp = 0.69, Ma = 0.00703, alpha0 = 3.9,
 ailEff = 0.2332, pDamp = 1.13, gearY = 67.2, tailStrike = 5.5, gndDrag = 0.08 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 12020, reach = { 41 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -3, -3 }, { 18, -3, 3 }, { 35, -2, 0 } },
 surf = { { 35, 0, -12, face = "west", pitch = 0.5, roll = 0.5 }, { 35, 0, 12, face = "down", pitch = 0.5, roll = -0.5 }, { 36, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 16, tipH = 2.7, tail = 17, tailH = 1.8, nose = 14, noseH = 1.8 }, inertia = { 109242, 109242, 6451 } }
