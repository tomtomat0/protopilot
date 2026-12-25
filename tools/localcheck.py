"""The game's Lua counts the variables of a function together with those of the functions around it, and refuses above 200;
it also refuses functions that use more than 60 variables from outside (_ENV not counted).
Prints the worst sum of FILE and exits 1 above 195. A second function T.name(...) of the same name silently replaces the first: that is refused as well."""
import re,subprocess,sys
o=subprocess.run(['luac','-l','-l','-o','/dev/null',sys.argv[1]],capture_output=True,text=True).stdout
seen={}
for i,l in enumerate(open(sys.argv[1],encoding='utf-8'),1):
    m=re.match(r'\s*function ([\w]+[.:][\w.:]+)\(',l)
    if m and m[1] in seen: print('TWO FUNCTIONS WITH ONE NAME: %s (lines %d and %d)'%(m[1],seen[m[1]],i)); sys.exit(1)
    if m: seen[m[1]]=i
F=[]
for m in re.finditer(r'^(?:main|function) <[^:]*:(\d+),(\d+)>.*?(?=^(?:main|function) <|\Z)',o,re.M|re.S):
    a,b=int(m[1]),int(m[2]); t=m[0]
    line={int(x):int(y) for x,y in re.findall(r'^\t(\d+)\t\[(\d+)\]',t,re.M)}
    i=t.find('\nlocals ('); loc=[(int(s),int(e)) for s,e in re.findall(r'^\t\d+\t\S.*?\t(\d+)\t(\d+)$',t[i:t.find('\nupvalues',i)],re.M)]
    main=t.startswith('main'); F.append((0 if main else a,10**9 if main else b,line,loc))
def act(f,pc): return sum(s<=pc<e for s,e in f[3])
def at(f,ln):      # most variables alive in f while line ln is compiled
    P=[p for p,l in f[2].items() if l==ln] or [min((p for p,l in f[2].items() if l>=ln),default=max(f[2]))]
    return max(act(f,p) for p in P)
w=(0,0)
for f in F:
    own=max((act(f,p) for p in f[2]),default=0)
    out=sum(at(g,f[1]) for g in F if g is not f and g[0]<=f[0] and f[1]<=g[1] and (g[0],g[1])!=(f[0],f[1]))
    w=max(w,(own+out,f[0]))
U=max(((int(m[2]) - ('_ENV' in m[0]), int(m[1])) for m in re.finditer(r'^function <[^:]*:(\d+),\d+>.*?^upvalues \((\d+)\).*?(?=^function <|\Z)',o,re.M|re.S)),default=(0,0))
if U[0]>60: print('TOO MANY OUTSIDE VARIABLES: %d (function at line %d)'%U); sys.exit(1)
print('outside variables: %d of 60 (function at line %d)'%U)
print('most variables at once: %d (function at line %d)'%w); sys.exit(w[0]>195)
