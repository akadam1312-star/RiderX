# Measures tempo, key (chroma), band balance and energy over time of an audio file.
#   python3 tools/analyze_audio.py song.mp3   (needs numpy and ffmpeg)
import numpy as np, subprocess, sys
SR=22050
raw=subprocess.run(["ffmpeg","-loglevel","error","-i",sys.argv[1],"-f","s16le","-ac","1","-ar",str(SR),"-"],capture_output=True).stdout
x=np.frombuffer(raw,np.int16).astype(np.float32)/32768
print("duration %.1fs"%(len(x)/SR))
N=2048; H=512
nfr=(len(x)-N)//H
win=np.hanning(N).astype(np.float32)
f=np.fft.rfftfreq(N,1/SR)
S=np.empty((nfr,len(f)),np.float32)
for i in range(0,nfr,2000):
    j=min(nfr,i+2000)
    idx=np.arange(i,j)[:,None]*H+np.arange(N)[None,:]
    S[i:j]=np.abs(np.fft.rfft(x[idx]*win,axis=1))
fps=SR/H
bands=[("sub<60",0,60),("bass60-250",60,250),("lowmid250-1k",250,1000),("mid1-4k",1000,4000),("high4-8k",4000,8000),("air8k+",8000,11025)]
P=S**2
# onset envelopes
flux=np.maximum(0,np.diff(S,axis=0))
hi=flux[:,f>5000].sum(1); lo=flux[:,f<150].sum(1); full=flux.sum(1)
def tempo(env):
    env=env-env.mean(); ac=np.correlate(env[:int(fps*60)],env[:int(fps*60)],"full")[len(env[:int(fps*60)])-1:]
    lags=np.arange(len(ac))/fps; bpm=60/np.maximum(lags,1e-9)
    m=(bpm>70)&(bpm<180); k=np.argmax(ac*m); return bpm[k]
print("tempo est (full) %.1f  (highs) %.1f"%(tempo(full[int(fps*20):]),tempo(hi[int(fps*20):])))
names=['C','C#','D','D#','E','F','F#','G','G#','A','A#','B']
midi=69+12*np.log2(np.maximum(f,1)/440)
valid=(f>80)&(f<4000)
pc=np.round(midi).astype(int)%12
seg=int(fps*15)
print("t     rms   "+"  ".join(b[0] for b in bands)+"  hiOnsets/s loOnsets/s  top pitch classes   melody-centre")
for s0 in range(0,nfr,seg):
    sl=slice(s0,min(nfr,s0+seg))
    p=P[sl].sum(0); tot=p.sum()+1e-9
    shares=[p[(f>=a)&(f<b)].sum()/tot for _,a,b in bands]
    rms=np.sqrt((x[s0*H:(s0+seg)*H]**2).mean())
    def rate(env):
        e=env[sl]; th=e.mean()+1.5*e.std(); return ((e[1:]>th)&(e[:-1]<=th)).sum()/(len(e)/fps)
    ch=np.bincount(pc[valid],weights=p[valid],minlength=12); top=np.argsort(ch)[::-1][:4]
    mv=(f>300)&(f<3000); cen=(midi[mv]*p[mv]).sum()/(p[mv].sum()+1e-9)
    print("%4ds %.3f "%(s0/fps,rms)+"  ".join("%5.2f"%v for v in shares)+"   %5.1f     %5.1f    %s   %s"%(rate(hi),rate(lo)," ".join(names[t] for t in top),names[int(round(cen))%12]+str(int(round(cen))//12-1)))
chall=np.bincount(pc[valid],weights=P.sum(0)[valid],minlength=12)
print("overall chroma:", " ".join(f"{names[i]}:{chall[i]/chall.max():.2f}" for i in range(12)))
