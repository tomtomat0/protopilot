# random aircraft: sizes 0.3x..2.5x, different wing loading, control strength off by up to 3x from what setup expects
import random,sys,math
random.seed(int(sys.argv[1])); out=sys.argv[2]
sz=math.exp(random.uniform(math.log(.3),math.log(2.2))); mass=round(2106*sz**2.4*random.uniform(.7,1.4)); wl=random.uniform(.45,1.3)
N=round(mass*11/(.97*.592*73*wl)); ne=random.choice([1,2,2,3,4]); tw=random.uniform(1.0,3.0)
span=round(39.5*sz*random.uniform(.7,1.3)); tail=round(max(6,30*sz*random.uniform(.8,1.3))); nose=round(max(5,36*sz*random.uniform(.6,1.1)))
e=.0738*(30/tail)**1.5*math.exp(random.uniform(-1,.9)); a=.0289*(39.5/span)**1.5*math.exp(random.uniform(-1,.9))
el=random.choice([0,0,1]); fw=random.randrange(4); td=random.choice([0,0,1])
F=["up","down","north","south","east","west"]; f=lambda:random.choice(F)
x0=20; sx=x0+tail-1; hs=max(3,int(span*.75)); gh=max(2,round(5*sz)); 
eng=[(x0+2,0,(i-(ne-1)/2)*4) for i in range(ne)]; eng=[(p[0],p[1],int(p[2])) for p in eng]
wh=[(x0-nose+2,-gh,0),(x0+2,-gh,-max(2,int(3*sz))),(x0+2,-gh,max(2,int(3*sz)))] if not td else [(x0-2,-gh,-3),(x0-2,-gh,3),(sx-1,-gh+1,0)]
if el: s=[(sx-1,0,-hs,"pitch = 0.5, roll = 0.5"),(sx-1,0,hs,"pitch = 0.5, roll = -0.5")]
else: s=[(x0+1,1,-hs,"roll = 1"),(x0+1,1,hs,"roll = -1"),(sx,1,-2,"pitch = 1"),(sx,1,2,"pitch = 1")]
s.append((sx,4,0,"yaw = 1"))
T=mass/2106*43200*tw
print(f"-- sz={sz:.2f} mass={mass} wl={wl:.2f} engines={ne} thrust={tw:.1f} span={span} tail={tail} elevons={el} taildragger={td} fwd={fw}",file=open(out,"w"))
open(out,"a").write(f"""return {{ P = {{ mass = {mass}, N = {N}, K0 = {N}, thrustMax = {T:.0f}, dragK = {mass*.16:.0f}, elEff = {e:.4f}, qDamp = {.5/sz**.6:.2f}, Ma = {e*.087*random.uniform(.5,1.2):.5f}, alpha0 = {random.uniform(3,6):.1f},
 ailEff = {a:.4f}, pDamp = {min(4,.383*(39.5/span)**1.2):.2f}, gearY = {63+gh+1.2:.1f}, tailStrike = {min(14,max(4.5,math.degrees(math.atan(.55*gh/tail)))):.1f}, gndDrag = {random.uniform(.05,.2):.2f} }},
 com = {{ 1000, 100, 1000 }}, fwd = {fw}, rr = {{ 0, 0, -1 }}, engKN = {T/ne/43200*29160:.0f}, reach = {{ {max(40,sx+5)} }},
 engines = {{ {", ".join("{ %d, %d, %d }"%p for p in eng)} }}, wheels = {{ {", ".join("{ %d, %d, %d }"%p for p in wh)} }},
 surf = {{ {", ".join('{ %d, %d, %d, face = "%s", %s }'%(p[0],p[1],p[2],f(),p[3]) for p in s)} }},
 router = {{ {-x0}, 0.5, 0 }}, size = {{ span = {span}, tipH = {gh*.9:.1f}, tail = {tail}, tailH = {gh*.6:.1f}, nose = {nose}, noseH = {gh*.6:.1f} }}, inertia = {{ {mass*tail**2/2:.0f}, {mass*tail**2/2:.0f}, {mass*span**2/30:.0f} }} }}
""")
