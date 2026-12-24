import re,sys
n=0;bad=[];rounds=0;tot=[]
for l in open(sys.argv[1],errors='replace'):
    if ' TRIP ' not in l: continue
    n+=1; ev=[(int(a),b) for a,b in re.findall(r'(\d+):([^>]*?)(?= >|$)',l.strip())]
    if 'NO ROOM' in l: rounds+=1
    if 'not established' in l or not l.startswith('PASS'): bad.append(l[:760])
    ap=None
    for t,m in ev:
        if m.startswith('APPR'): ap=t
        if m.startswith('FLARE') and ap is not None:
            tot.append((t-ap,l.split()[2]))
print(n,'trips,',rounds,'with NO ROOM; failed or not established:',len(bad)); [print(b) for b in bad]
tot.sort(); print('shortest finals (s, trip):',tot[:12])
