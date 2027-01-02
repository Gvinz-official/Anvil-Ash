"""Готовит записанные CC0-звуки: python3 tools/convert_recordings.py <папка sounds сборника> assets/audio"""
import sys,subprocess,wave,numpy as np,os,glob
P,O=sys.argv[1],sys.argv[2]; R=32000
def load(n):
    f=glob.glob(os.path.join(P,n+'.*')); assert f,n
    b=subprocess.run(['ffmpeg','-v','error','-i',f[0],'-ac','1','-ar',str(R),'-f','f32le','-'],capture_output=True,check=True).stdout
    y=np.frombuffer(b,np.float32).copy(); k=np.nonzero(abs(y)>.01*abs(y).max())[0]
    return y[max(k[0]-60,0):k[-1]+1]
def pitch(y,k): return np.interp(np.arange(0,len(y)-1,k),np.arange(len(y)),y)
def fit(y,t,fade=.08):
    n=int(t*R); y=np.pad(y,(0,max(0,n-len(y))))[:n].copy(); m=int(min(fade,t/2)*R); y[-m:]*=np.linspace(1,0,m)**1.5; return y
def mix(*l):
    o=np.zeros(max(len(y)+int(d*R) for y,d,g in l))
    for y,d,g in l: i=int(d*R); o[i:i+len(y)]+=y*g
    return o
def old(n):
    w=wave.open(O+'/'+n+'.wav'); return np.frombuffer(w.readframes(w.getnframes()),np.int16)/32768.
def loop(y,t,x=.6):
    n,m=int(t*R),int(x*R)
    while len(y)<n+m:
        k=min(m,len(y)//3); a=np.linspace(0,1,k); y=np.concatenate([y[:-k],y[-k:]*np.sqrt(1-a)+y[:k]*np.sqrt(a),y[k:]])
    a=np.linspace(0,1,m); o=y[:n].copy(); o[:m]=y[:m]*np.sqrt(a)+y[n:n+m]*np.sqrt(1-a); return o
def norm(y): return y/abs(y).max()
def save(n,y,peak):
    y=y-y.mean(); y=norm(y)*peak
    w=wave.open(O+'/'+n+'.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((y*32767).astype(np.int16).tobytes()); w.close(); print(n,round(len(y)/R,2),round(float(np.sqrt((y**2).mean())),3))
I='impact-sounds/';G='opengameart/';F='rpg-audio/'
if '--keep' not in sys.argv:
    pk={n:float(abs(old(n)).max()) for n in [os.path.basename(f)[:-4] for f in glob.glob(O+'/*.wav')]}
    L=lambda n:norm(load(n))
    for i,(a,b) in enumerate((('hammer-3','impactMetal_heavy_000'),('hammer-4','impactMetal_heavy_002'),('hammer-5','impactMetal_medium_001')),1):
        save('hammer_hot_%d'%i,fit(mix((L(G+a),0,.9),(L(I+b),0,.6)),.8,.3),pk['hammer_hot_1'])
    save('anvil_ring',fit(mix((L(I+'impactBell_heavy_001'),0,.7),(L(G+'hammer-3'),0,.6)),1.4,.6),pk['anvil_ring'])
    save('hammer_cold',fit(mix((L(I+'impactMetal_medium_003'),0,.9),(L(I+'impactPlate_heavy_001'),0,.5)),.4,.15),pk['hammer_cold'])
    save('test_ring',fit(mix((L(I+'impactBell_heavy_003'),0,.9),(L(I+'impactMetal_light_001'),0,.5)),1.6,.7),pk['test_ring'])
    save('hit_armor',fit(mix((L(I+'impactPlate_heavy_002'),0,.9),(L(I+'impactPunch_heavy_001'),0,.5)),.45,.15),pk['hit_armor'])
    save('metal_click',fit(L(F+'metalClick'),.3),pk['metal_click'])
    save('wood_knock',fit(L(I+'impactWood_medium_001'),.3),pk['wood_knock'])
    save('crack',fit(mix((L(I+'impactPlank_medium_002'),0,.8),(L(G+'twig_snap-1'),0,.7)),.5),pk['crack'])
    save('paper',fit(L(F+'bookFlip2'),.5),pk['paper'])
    save('coin',fit(L(F+'handleCoins'),.7),pk['coin'])
    save('whoosh',fit(L(G+'whoosh-1'),.4),pk['whoosh'])
    save('hiss',fit(mix((L(G+'hiss-1'),0,.7),(old('hiss')/pk['hiss'],0,.6)),3.0,1.0),pk['hiss'])
    save('loop_fire',loop(load(G+'campfire-1'),10,1.0),pk['loop_fire'])
    save('thunder',fit(L(G+'thunder-1'),5.5,1.5),pk['thunder'])
    for i in (1,2,3): save('step_%d'%i,fit(L(I+'footstep_wood_00%d'%i),.3),pk['step_1'])
    for i in (1,2,3): save('step_ground_%d'%i,fit(mix((L(I+'footstep_grass_00%d'%i),0,.8),(L(I+'footstep_concrete_00%d'%i),0,.35)),.3),pk['step_1'])
    save('pick_hit',fit(mix((L(I+'impactMining_001'),0,.9),(L(I+'impactMetal_light_002'),0,.3)),.5),.6)
    save('pour',fit(mix((L(G+'pour-1'),0,.5),(L(G+'hiss-2'),0,.4)),1.7,.5),.4)
    rng=np.random.default_rng(5)
    def band(y,lo,hi):
        f=np.fft.rfft(y); q=np.fft.rfftfreq(len(y),1/R); f*=1/(1+np.exp((lo-q)/120))/(1+np.exp((q-hi)/400)); return np.fft.irfft(f,len(y))
    n=int(3.6*R); t=np.arange(n)/R; base=rng.standard_normal(n)
    grind=norm(band(base,1800,9000))*(.7+.3*np.sin(t*2*np.pi*4.5)**2)+.35*norm(band(rng.standard_normal(n),250,700))
    save('loop_grind',loop(grind,3,.5),.35)
    scr=load(G+'scissors-1'); carve=norm(band(rng.standard_normal(n),2500,7000))*(.35+.65*np.clip(np.sin(t*2*np.pi*3+np.sin(t*5)),0,1)**.7)
    save('loop_carve',loop(carve,3,.5),.22)
