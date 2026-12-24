-- sz=0.46 mass=310 wl=0.62 engines=3 thrust=2.5 span=13 tail=16 elevons=0 taildragger=1 fwd=2
return { P = { mass = 310, N = 132, K0 = 132, thrustMax = 15628, dragK = 50, elEff = 0.2688, qDamp = 0.80, Ma = 0.02615, alpha0 = 3.2,
 ailEff = 0.3482, pDamp = 1.45, gearY = 66.2, tailStrike = 4.5, gndDrag = 0.05 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 3516, reach = { 40 },
 engines = { { 22, 0, -4 }, { 22, 0, 0 }, { 22, 0, 4 } }, wheels = { { 18, -2, -3 }, { 18, -2, 3 }, { 34, -1, 0 } },
 surf = { { 21, 1, -9, face = "south", roll = 1 }, { 21, 1, 9, face = "north", roll = -1 }, { 35, 1, -2, face = "south", pitch = 1 }, { 35, 1, 2, face = "up", pitch = 1 }, { 35, 4, 0, face = "south", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 13, tipH = 1.8, tail = 16, tailH = 1.2, nose = 15, noseH = 1.2 }, inertia = { 39680, 39680, 1746 } }
