-- sz=0.93 mass=2046 wl=1.14 engines=2 thrust=2.0 span=45 tail=30 elevons=1 taildragger=1 fwd=2
return { P = { mass = 2046, N = 469, K0 = 469, thrustMax = 82173, dragK = 327, elEff = 0.1745, qDamp = 0.52, Ma = 0.01320, alpha0 = 4.3,
 ailEff = 0.0488, pDamp = 0.33, gearY = 69.2, tailStrike = 5.2, gndDrag = 0.19 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 27733, reach = { 54 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -5, -3 }, { 18, -5, 3 }, { 48, -4, 0 } },
 surf = { { 48, 0, -33, face = "west", pitch = 0.5, roll = 0.5 }, { 48, 0, 33, face = "up", pitch = 0.5, roll = -0.5 }, { 49, 4, 0, face = "north", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 45, tipH = 4.5, tail = 30, tailH = 3.0, nose = 29, noseH = 3.0 }, inertia = { 920700, 920700, 138105 } }
