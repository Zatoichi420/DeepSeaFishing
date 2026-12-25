"""Wait for Record to be pressed in Live, then play all ten pieces with silence between them, then stop."""
import glob,os
from perf import *
REC=os.path.expanduser("~/Music/Ableton/Live Recordings"); LOG=os.path.join(os.path.dirname(os.path.abspath(__file__)),"take.json")
def files(): return {f:os.path.getsize(f) for f in glob.glob(REC+"/*/Samples/**/*.*",recursive=True)+glob.glob(REC+"/*/*.wav") if f.endswith((".wav",".aif",".aiff"))}
def play(T,i,bpm=None):
    w,k=ORDER[i]; p=SCORE[w][k]; start=launch(T,i,bpm or p.bpm); end=start+p.bars*4
    while pos()<start: time.sleep(.02)
    t=time.time()
    while pos()<end-3.2: time.sleep(.05)
    q=pos(); cmd("stop_all_clips"); r=pos(); assert r<end,("stopped late",w,k,r-end); return t,start,end,q,r
if __name__=="__main__":
    T=names()
    if len(sys.argv)>1: # rehearsal: the shortest pieces, checking that they stop on time
        cmd("start_playback")
        try:
            for i in map(int,sys.argv[1:]):
                t,s,e,q,r=play(T,i); print(ORDER[i],"stop sent at beat",round(q-s,1),"of",e-s)
                while pos()<e+4: time.sleep(.1)
                print("clips still playing:",[n for n in SCORE[ORDER[i][0]][ORDER[i][1]].n if any((c.get("clip") or {}).get("is_playing") for c in cmd("get_track_info",{"track_index":T[n][0]})["clip_slots"])])
        finally: cmd("stop_all_clips"); cmd("stop_playback")
        sys.exit()
    before=files(); print("waiting for Record",flush=True); t0=time.time(); f=None
    while time.time()-t0<36000 and not f:
        time.sleep(.5); now=files(); f=next((x for x in now if now[x]>before.get(x,0)),None)
    if not f: sys.exit("nobody pressed Record")
    began=time.time(); log={"file":f,"began":began,"pieces":[]}; print("recording to",f,flush=True)
    try:
        for i,(w,k) in enumerate(ORDER):
            t,s,e,q,r=play(T,i); log["pieces"].append([w,k,t-began]); print(w,k,flush=True); json.dump(log,open(LOG,"w"))
            while pos()<e: time.sleep(.1)
            time.sleep(6)
    finally: cmd("stop_all_clips"); cmd("stop_playback")
    print("DONE",os.path.getsize(f))
