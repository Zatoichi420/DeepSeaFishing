"""Original fight music for Deep Sea Fishing: one 16 bar tune in rolling triplets, split into layers that play in sync.
Every piece starts with one count-in bar holding a single click, so the layers can be lined up exactly and the click cut off."""
K,S,H,OH,T1,T2,CR,RIM=36,38,42,46,43,47,49,37
Dm,C,F,Gm,A,Bb=(50,"m"),(48,"M"),(53,"M"),(43,"m"),(45,"M"),(46,"M")
PROG=[Dm,Dm,C,Dm,F,C,Gm,A,Dm,Bb,F,C,Gm,Dm,A,Dm]
t=1/3
MEL=[(74,2*t),(76,t),(77,1),(81,1),(79,2*t),(77,t), (81,1),(79,2*t),(77,t),(74,2), (76,1),(79,2*t),(76,t),(72,1),(76,1), (74,3),(69,1),
 (77,2*t),(79,t),(81,1),(84,1),(81,2*t),(77,t), (79,2),(76,1),(72,1), (74,2*t),(77,t),(82,1),(79,1),(77,1), (76,2),(73,1),(69,1),
 (81,1),(81,2*t),(79,t),(77,1),(81,1), (82,2),(77,1),(74,1), (81,1),(77,2*t),(81,t),(84,2), (79,1),(76,2*t),(79,t),(72,2),
 (82,1),(81,2*t),(79,t),(77,1),(79,1), (81,2),(77,1),(74,1), (76,2*t),(77,t),(79,1),(76,1),(73,1), (74,4)]
assert abs(sum(d for _,d in MEL)-64)<1e-6
def tri(r,q): return [r,r+(3 if q=="m" else 4),r+7]
class P:
    def __init__(s,bpm,bars): s.bpm,s.bars,s.n=bpm,bars+1,{"drums":[(RIM,0,.1,110)]}
    def add(s,part,p,at,d,v): s.n.setdefault(part,[]).append((int(p),round(at+4,3),round(min(d,(s.bars-1)*4-at),3),int(v)))
    def line(s,part,oct,vel):
        at=0
        for p,d in MEL: s.add(part,p+oct,at,d*.95,vel+(8 if at%4==0 else 0)); at+=d
BPM=126
hook,drive,reel,legend=(P(BPM,16) for _ in range(4))
for b,(r,q) in enumerate(PROG):
    x=b*4; low=r-12 if r>=48 else r
    # hook: heartbeat drums, rolling bass, plucked strings
    for tt,v in ((0,100),(2*t,64),(2,92),(2+2*t,60)): hook.add("drums",K,x+tt,.2,v)
    for i in range(4): hook.add("drums",H,x+i,.1,48); hook.add("drums",H,x+i+2*t,.1,34)
    for i,iv in enumerate((0,None,0,7,None,0,0,None,0,7,None,5 if q=="m" else 7)):
        if iv is not None: hook.add("bass",low+iv,x+i*t,t*.85,92 if i%6==0 else 72)
    for i in range(4): hook.add("stac",r+12+(0,7,12,7)[i],x+i,.4,62)
    # drive: backbeat, triplet strings, harmonium
    for tt,v in ((1,100),(3,106)): drive.add("drums",S,x+tt,.2,v)
    for i in range(12): drive.add("drums",OH if i==11 else H,x+i*t,.1,58 if i%3==0 else 38)
    if b%4==3:
        for i,d in enumerate((S,S,T2,T2,T1,T1)): drive.add("drums",d,x+2+i*t,.2,82+i*5)
    for i,iv in enumerate((0,7,12)*4): drive.add("stac",r+12+(iv if i%6 else 0),x+i*t,t*.8,78 if i%3==0 else 58)
    for p in tri(r+12,q): drive.add("harm",p,x,1.9,74); drive.add("harm",p,x+2,.6,66); drive.add("harm",p,x+2+2*t,1.2,70)
    # reel: brass tune, soaring strings, crashes
    for p in tri(r+12,q): reel.add("strings",p+12,x,3.9,72)
    for tt in (0,2*t,2): 
        for p in (r,r+7): reel.add("horn",p,x+tt,.5,88)
    if b%4==0: reel.add("drums",CR,x,.5,104); reel.add("boom",38,x,3,96)
    # legend: dark low weight
    for p in (low,low+7): legend.add("horn",p,x,3.7,92)
    for p in tri(r,q): legend.add("pad",p,x,4,84)
    for tt,v in ((0,112),(1+2*t,80),(2,100),(3+t,84),(3+2*t,92)): legend.add("drums",T1,x+tt,.3,v)
    if b%2==0: legend.add("boom",38,x,4,112)
reel.line("brass",0,100); reel.line("harm",0,72)
def sting(bpm,bars): return P(bpm,bars)
won=sting(126,5)
for i in range(6): won.add("drums",S,i*t,.2,60+i*9)
for p,at,d in ((69,2,2*t),(74,2+2*t,t),(77,3,1),(76,4,2*t),(79,4+2*t,t),(81,5,1),(86,6,6)): won.add("brass",p,at,d,112); won.add("horn",p-12,at,d,98); won.add("harm",p,at,d,80)
for p in (50,57,62,66,69,74): won.add("strings",p+12 if p<60 else p,6,6,92)
for p in (38,45): won.add("bass",p,6,5,88)
won.add("drums",CR,6,.5,118); won.add("boom",38,6,5,108)
lost=sting(84,4)
for i,(p,d) in enumerate(((74,1),(72,1),(69,1),(65,1),(62,5))): lost.add("horn",p-12,min(i,4),d,84-i*3); lost.add("strings",p,min(i,4),d,62)
for p in (50,53,57): lost.add("pad",p,4,6,70)
lost.add("boom",38,4,5,92)
SCORE={"fight":{"hook":hook,"drive":drive,"reel":reel,"legend":legend,"won":won,"lost":lost}}
EXTRA={"harm":("sounds/Piano & Keys","Harmonium Synth")}
if __name__=="__main__":
    for k,p in SCORE["fight"].items(): print(k,round(p.bars*4*60/p.bpm,1),"s",{a:len(v) for a,v in p.n.items()}); assert all(x[2]>0 and 0<x[3]<=127 for v in p.n.values() for x in v)
