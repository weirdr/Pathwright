import re,glob,sqlite3,sys
db=sqlite3.connect("data/forever.sqlite")
Q={r[0]:r[1:] for r in db.execute("select id,name,level,coalesce(xp,0) from m_quest")}
def fac(pl,ql):
    d=pl-ql
    return 1 if d<=5 else {6:.8,7:.6,8:.4,9:.2}.get(d,.1)
G={}
for f in glob.glob("addon/Pathwright_Guide/Builtin/*.lua"):
    t=open(f).read()
    name=re.search(r'name = "([^"]+)"',t); nxt=re.search(r'next = "([^"]+)"',t)
    steps=[]
    for m in re.finditer(r'\{ k = "(\w+)", t = "((?:[^"\\]|\\.)*)"(.*)',t):
        rest=m.group(3)
        q=re.search(r'\bq = (\d+)',rest); lv=re.search(r'\blvl = (\d+)',rest); bg=re.search(r'\bbg = true',rest)
        mp=re.search(r'\bm = (\d+)',rest)
        steps.append((m.group(1),int(q.group(1)) if q else None,int(lv.group(1)) if lv else None,int(mp.group(1)) if mp else None))
    G[name.group(1)]=(nxt.group(1) if nxt else None,steps,f)
nexts={v[0] for v in G.values()}
order=[]
for s in sorted(n for n in G if n not in nexts):
    n=s
    while n in G and n not in order: order.append(n); n=G[n][0]
pos=0; done={}; out=[]
last=None
for gi,g in enumerate(order):
    nxt,steps,f=G[g]
    for k,q,lv,mp in steps:
        pos+=1
        if lv is None: lv=last
        last=lv
        if q is None: continue
        if k in("accept","objective"): done[q]=(pos,lv,gi,g,mp,k)
        elif k=="turnin" and q in done and q in Q and Q[q][1] and lv and done[q][1]:
            p0,l0,g0,gn0,m0,k0=done.pop(q); name,ql,xp=Q[q]
            f0,f1=fac(l0,ql),fac(lv,ql)
            out.append(dict(q=q,name=name,ql=ql,xp=xp,l0=l0,l1=lv,steps=pos-p0,guides=gi-g0,gdone=gn0,gturn=g,loss=int(xp*(f0-f1)),f1=f1,obj=(k0=="objective"),m0=m0,m1=mp))
mode=sys.argv[1] if len(sys.argv)>1 else "all"
print("turn-ins analysed:",len(out))
loss=[o for o in out if o["loss"]>0]
print("\n== hand-ins that lose XP by waiting (classic rule: reduced from 6 levels above the quest):",len(loss),"total XP",sum(o["loss"] for o in loss))
for o in sorted(loss,key=lambda o:-o["loss"]): print(f'  {o["q"]} {o["name"]} (L{o["ql"]}, {o["xp"]} XP): done at {o["l0"]} in {o["gdone"]}, handed in at {o["l1"]} in {o["gturn"]}: -{o["loss"]} XP')
held=[o for o in out if o["obj"] and o["guides"]>=1]
print("\n== finished quests (objectives done) handed in a guide or more later:",len(held))
for o in sorted(held,key=lambda o:(-(o["l1"]-o["l0"]),-o["guides"])): print(f'  {o["q"]} {o["name"]} (L{o["ql"]}): done at {o["l0"]} in {o["gdone"]} -> handed in at {o["l1"]} in {o["gturn"]} ({o["guides"]} guide(s) later, {"same zone" if o["m0"]==o["m1"] else "other zone"})')
late=[o for o in out if o["f1"]<1 and o["loss"]==0]
print("\n== hand-ins already below full XP when done (not caused by waiting):",len(late))
for o in late[:15]: print(f'  {o["q"]} {o["name"]} (L{o["ql"]}) at {o["l1"]} in {o["gturn"]}')
big=[o for o in out if o["obj"] and o["guides"]==0 and o["l1"]-o["l0"]>=2]
print("\n== within one guide, finished and handed in two or more levels later:",len(big))
for o in sorted(big,key=lambda o:-(o["l1"]-o["l0"])): print(f'  {o["q"]} {o["name"]} (L{o["ql"]}): done at {o["l0"]}, handed in at {o["l1"]}, {o["steps"]} steps later, in {o["gturn"]}')
