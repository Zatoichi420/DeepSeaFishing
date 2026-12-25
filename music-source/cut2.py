import sys,os,json,re,subprocess,numpy as np,soundfile as sf
sys.path.insert(0,"/private/tmp/claude-501/s/453908613358/scratchpad/lgmv"); from cut import load
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));
import importlib.util; sp=importlib.util.spec_from_file_location("c2",os.path.dirname(os.path.abspath(__file__))+"/compose.py"); c2=importlib.util.module_from_spec(sp); sp.loader.exec_module(c2)
H=os.path.dirname(os.path.abspath(__file__)); t=json.load(open(H+"/take.json")); x,sr=load(t["file"]); print("take",round(len(x)/sr,1),"s",sr,x.shape,"peak",round(float(abs(x).max()),2))
def lufs(a):
    sf.write(H+"/_l.wav",a,sr,subtype="FLOAT"); r=subprocess.run(["ffmpeg","-hide_banner","-nostats","-stream_loop","1","-i",H+"/_l.wav","-af","ebur128","-f","null","-"],capture_output=True,text=True).stderr; os.remove(H+"/_l.wav"); return float(re.findall(r"I:\s+(-?[\d.]+) LUFS",r)[-1])
out={}; REF=None
for w,k,at in t["pieces"]:
    p=c2.SCORE[w][k]; beat=60/p.bpm*sr; n=round((p.bars-1)*4*beat); lo=int((at-1.5)*sr); e=abs(x[lo:lo+4*sr]).max(1); on=np.flatnonzero(e>e[int(.0*sr):int(2.8*sr)].max()*.25)[0]; c0=lo+on; win=int(.08*sr); mono=x.mean(1)
    if REF is None: REF=mono[c0-200:c0+win].copy(); off=0
    else:
        cc=[float(np.dot(REF,mono[c0-200+d:c0-200+d+len(REF)])) for d in range(-600,601)]; off=int(np.argmax(cc))-600
    print(k,"click shift from detector, samples",off); s=c0+off+round(4*beat)-int(.012*sr)
    pre=abs(x[s-int(.05*sr):s-20]).max(); a=x[s:s+n].copy()
    if k in("won","lost"):
        a=x[s:s+n+int(2*sr)].copy(); a=a[:min(len(a),int((8.5 if k=="won" else 8)*sr))]; f=int(1.5*sr); a[-f:]*=np.linspace(1,0,f)[:,None]
    else:
        tail=x[s+n:s+n+int(4.5*sr)].copy(); tail*=np.minimum(1,np.linspace(4,0,len(tail)))[:,None]; a[:len(tail)]+=tail
    out[k]=a; print(k,"click at",round((lo+on)/sr,3),"launch",round(at,3),"left before music",round(float(pre),4),"len",round(len(a)/sr,3),"LUFS",round(lufs(a),1))
# timing: do the layers' drum hits agree? compare onset envelopes of hook and drive, drive and legend
def env(a): m=np.abs(np.diff(a.mean(1),prepend=0)); h=sr//1000; m=m[:len(m)//h*h].reshape(-1,h).max(1); d=np.maximum(0,np.diff(m,prepend=0)); return d-d.mean()
E={k:env(out[k]) for k in("hook","drive","reel","legend")}
for a,b in(("hook","drive"),("hook","legend"),("hook","reel")):
    cc=[float(np.dot(E[a],np.roll(E[b],s))) for s in range(-60,61)]; print(a,b,"offset ms",int(np.argmax(cc))-60)
g=10**((-15-lufs(out["hook"]+out["drive"]+out["reel"]))/20); m=out["hook"]+out["drive"]+out["reel"]+out["legend"]; print("gain",round(g,2),"peak of all four",round(float(abs(m*g).max()),2),"peaks",{k:round(float(abs(out[k]*g).max()),2) for k in E})
D=os.path.expanduser("~/Desktop/My Fishing Game/DeepSeaFishing/Sounds")
g=min(g,.97/max(abs(out[k]).max() for k in E))
def save(name,a):
    a=np.clip(a,-.98,.98); sf.write(H+"/"+name+".wav",a,sr,subtype="PCM_16"); subprocess.run(["ffmpeg","-v","error","-y","-i",H+"/"+name+".wav","-c:a","alac",D+"/"+name+".m4a"],check=True); j=json.loads(subprocess.run(["ffprobe","-v","error","-show_entries","stream=duration_ts,sample_rate","-of","json",D+"/"+name+".m4a"],capture_output=True,text=True).stdout)["streams"][0]; print(name,len(a),j["duration_ts"],os.path.getsize(D+"/"+name+".m4a")//1024,"KB")
for k in E: save("music_fight_"+k,out[k]*g)
for k,L in(("won",-15),("lost",-18)): save("music_"+k,out[k]*min(10**((L-lufs(out[k]))/20),.97/abs(out[k]).max()))
