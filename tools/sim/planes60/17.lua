-- sz=1.91 mass=10546 wl=0.97 engines=2 thrust=2.4 span=61 tail=74 elevons=1 taildragger=0 fwd=1
return { P = { mass = 10546, N = 2859, K0 = 2859, thrustMax = 525579, dragK = 1687, elEff = 0.0161, qDamp = 0.34, Ma = 0.00099, alpha0 = 4.6,
 ailEff = 0.0108, pDamp = 0.23, gearY = 74.2, tailStrike = 4.5, gndDrag = 0.08 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 177383, reach = { 98 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -38, -10, 0 }, { 22, -10, -5 }, { 22, -10, 5 } },
 surf = { { 92, 0, -45, face = "north", pitch = 0.5, roll = 0.5 }, { 92, 0, 45, face = "west", pitch = 0.5, roll = -0.5 }, { 93, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 61, tipH = 9.0, tail = 74, tailH = 6.0, nose = 60, noseH = 6.0 }, inertia = { 28874948, 28874948, 1308056 } }
