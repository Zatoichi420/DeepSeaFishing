from perf import *
def lv(x): return max([x[q] or 0 for q in ("output_meter_left","output_meter_right","output_meter_level") if q in x] or [0])
def meter(T,i,bpm,secs):
    launch(T,i,bpm); m={}; t0=time.time(); used=list(SCORE[ORDER[i][0]][ORDER[i][1]].n)
    while time.time()-t0<secs:
        for n in used: m[n]=max(m.get(n,0),lv(cmd("get_track_info",{"track_index":T[n][0]})))
        m["MAIN"]=max(m.get("MAIN",0),lv(cmd("get_session_info")["master_track"]))
    cmd("stop_all_clips"); return {k:round(v,2) for k,v in m.items()}
if __name__=="__main__":
    T=names(); t0=time.time(); [pos() for _ in range(5)]; print("ms per command",round((time.time()-t0)*200)); cmd("stop_all_clips"); cmd("start_playback")
    try:
        for i,s in ((3,22),(5,22),(6,9)): print(ORDER[i],meter(T,i,290,s),flush=True)
    finally: cmd("stop_all_clips"); cmd("stop_playback")
