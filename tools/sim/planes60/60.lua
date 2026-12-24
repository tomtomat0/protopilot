-- sz=0.78 mass=1477 wl=0.57 engines=2 thrust=2.6 span=23 tail=29 elevons=0 taildragger=0 fwd=2
return { P = { mass = 1477, N = 683, K0 = 683, thrustMax = 78510, dragK = 236, elEff = 0.0808, qDamp = 0.58, Ma = 0.00699, alpha0 = 3.7,
 ailEff = 0.0712, pDamp = 0.73, gearY = 68.2, tailStrike = 4.5, gndDrag = 0.10 },
 com = { 1000, 100, 1000 }, fwd = 2, rr = { 0, 0, -1 }, engKN = 26497, reach = { 53 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { -6, -4, 0 }, { 22, -4, -2 }, { 22, -4, 2 } },
 surf = { { 21, 1, -17, face = "north", roll = 1 }, { 21, 1, 17, face = "west", roll = -1 }, { 48, 1, -2, face = "east", pitch = 1 }, { 48, 1, 2, face = "north", pitch = 1 }, { 48, 4, 0, face = "up", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 23, tipH = 3.6, tail = 29, tailH = 2.4, nose = 28, noseH = 2.4 }, inertia = { 621078, 621078, 26044 } }
