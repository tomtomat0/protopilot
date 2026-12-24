-- sz=2.10 mass=14405 wl=0.74 engines=2 thrust=2.4 span=82 tail=77 elevons=1 taildragger=1 fwd=1
return { P = { mass = 14405, N = 5131, K0 = 5131, thrustMax = 699230, dragK = 2305, elEff = 0.0068, qDamp = 0.32, Ma = 0.00071, alpha0 = 3.2,
 ailEff = 0.0188, pDamp = 0.16, gearY = 75.2, tailStrike = 4.5, gndDrag = 0.14 },
 com = { 1000, 100, 1000 }, fwd = 1, rr = { 0, 0, -1 }, engKN = 235990, reach = { 101 },
 engines = { { 22, 0, -2 }, { 22, 0, 2 } }, wheels = { { 18, -11, -3 }, { 18, -11, 3 }, { 95, -10, 0 } },
 surf = { { 95, 0, -61, face = "down", pitch = 0.5, roll = 0.5 }, { 95, 0, 61, face = "west", pitch = 0.5, roll = -0.5 }, { 96, 4, 0, face = "down", yaw = 1 } },
 router = { -20, 0.5, 0 }, size = { span = 82, tipH = 9.9, tail = 77, tailH = 6.6, nose = 57, noseH = 6.6 }, inertia = { 42703622, 42703622, 3228641 } }
