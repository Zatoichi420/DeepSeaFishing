import json,time,sys
from live2 import cmd
from compose import SCORE
ROW=10
ORDER=[(w,k) for w in SCORE for k in SCORE[w]]
def names(): return {t["name"]:(t["track_index"],t["target_id"]) for t in cmd("get_tracks_overview")["tracks"]}
def mixer(idx,tid,**k): return cmd("set_track_mixer",dict({"track_index":idx,"track_type":"track","target_id":tid},**k))
def pos(): return cmd("get_transport")["current_song_time"]
def launch(T,i,bpm,slow=48):
    """Fire every part on the same bar line, at a slow tempo, then set the real tempo before the bar arrives."""
    cmd("set_song_settings",{"tempo":slow}); p=pos(); b=int(p//4)+1
    while pos()<b*4+.05: time.sleep(.05)
    w,k=ORDER[i]
    for part in SCORE[w][k].n: cmd("fire_clip",{"track_index":T[part][0],"clip_index":ROW+i})
    p=pos(); assert p<b*4+3.6,("too late",p-b*4); cmd("set_song_settings",{"tempo":bpm}); return (b+1)*4
