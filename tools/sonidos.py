"""Genera los efectos de sonido (originales, sintetizados) y los guarda como m4a en App/Resources."""
import numpy as np, subprocess, sys, os, wave
R=44100; rng=np.random.default_rng(7); out=sys.argv[1]
t=lambda d:np.arange(int(R*d))/R
def noise(d): return rng.standard_normal(int(R*d))
def lp(x,fc):
    fc=np.broadcast_to(fc,x.shape); a=1-np.exp(-2*np.pi*fc/R); y=np.empty_like(x); s=s2=0.
    for i in range(len(x)): s+=a[i]*(x[i]-s); s2+=a[i]*(s-s2); y[i]=s2
    return y
def bp(x,f,q=1.2):
    f=np.broadcast_to(f,x.shape); lo=b=0.; y=np.empty_like(x); g=2*np.sin(np.pi*np.minimum(f,R/7)/R)
    for i in range(len(x)): lo+=g[i]*b; h=x[i]-lo-b/q; b+=g[i]*h; y[i]=b
    return y
def sweep(f): return np.sin(2*np.pi*np.cumsum(f)/R)
def verb(x,d=1.2,w=.25):
    n=int(R*d); ir=rng.standard_normal(n)*np.exp(-6*np.arange(n)/n); L=len(x)+n; N=1<<(L-1).bit_length()
    y=np.fft.irfft(np.fft.rfft(x,N)*np.fft.rfft(ir,N),N)[:L]; y/=abs(y).max()+1e-9; return np.pad(x,(0,n))*(1-w)+y*w*abs(x).max()
S={}
def whoosh(d,lo,hi,p=.45): T=t(d)/d; e=np.where(T<p,(T/p)**2.2,((1-T)/(1-p))**1.6); f=lo+(hi-lo)*np.exp(-((T-p)/.2)**2); return bp(noise(d),f,1.6)*e
S['whoosh']=whoosh(.5,300,2600); S['whoosh2']=whoosh(1.2,160,1900,.6); S['swish']=whoosh(.24,1400,6000,.4)
T=t(1.6); S['subida']=(bp(noise(1.6),300*2**(T/1.6*4),3)*1.2+.3*sweep(180*2**(T/1.6*3)))*(T/1.6)**2
S['bajada']=(bp(noise(1.3),4000*2**(-t(1.3)*3.2),2)+.5*sweep(700*2**(-t(1.3)*2.6)))*np.exp(-t(1.3)*2.4)
T=t(.14); S['pop']=sweep(320+900*np.exp(-T*55)*0+1000*T/.14)*np.exp(-T*34)
T=t(.05); S['clic']=(noise(.05)*.5+np.sin(2*np.pi*2300*T))*np.exp(-T*190)
T=t(.11); S['tecla']=lp(noise(.11),3200)*np.exp(-T*70)*2+np.sin(2*np.pi*190*T)*np.exp(-T*60)*.5
def bell(fs,d,k): T=t(d); return sum(a*np.sin(2*np.pi*f*T)*np.exp(-T*k*(1+i*.5)) for i,(f,a) in enumerate(fs))
a=bell([(880,1),(1760,.35)],.7,7); b=bell([(1318.5,1),(2637,.35)],.7,6); x=np.zeros(int(R*.9)); x[:len(a)]+=a*.7; o=int(R*.13); x[o:o+len(b)]+=b; S['aviso']=x
a=np.sign(np.sin(2*np.pi*988*t(.08)))*.5; T=t(.55); S['moneda']=np.concatenate([a,np.sign(np.sin(2*np.pi*1319*T))*.5*np.exp(-T*6)])
T=t(.5); S['error']=np.sign(np.sin(2*np.pi*150*T))*((T<.18)|((T>.25)&(T<.46)))*.5; S['error']=lp(S['error'],1800)
x=np.zeros(int(R*.32));
for o,k,g in [(0,140,1),(.07,90,.8),(.17,120,.9)]: n=noise(.09)*np.exp(-t(.09)*k)*g; i=int(o*R); x[i:i+len(n)]+=n
S['camara']=bp(x,3000,.9)
T=t(.9); S['impacto']=verb(np.tanh((sweep(45+140*np.exp(-T*28))*np.exp(-T*5)+lp(noise(.9),1500)*np.exp(-T*30)*1.5)*2),1.1,.2)
T=t(2.2); S['boom']=np.tanh(sweep(30+75*np.exp(-T*7))*np.exp(-T*2)*2.2)+lp(noise(2.2),260)*np.exp(-T*2.6)*.8
T=t(.28); S['golpe']=np.tanh((sweep(75+190*np.exp(-T*45))*np.exp(-T*17)+noise(.28)*np.exp(-T*110)*.4)*2)
x=np.zeros(int(R*.3))
for o in [0,.011,.021,.03]: n=noise(.2)*np.exp(-t(.2)*(38 if o==.03 else 170)); i=int(o*R); x[i:i+len(n)]+=n
S['palmada']=bp(x,1500,.8)
T=t(1.8); S['platillo']=(noise(1.8)-lp(noise(1.8),5000)*.2); S['platillo']=(S['platillo']-lp(S['platillo'],4200))*np.exp(-T*2.6)
S['campana']=bell([(523,1),(1046*1.003,.6),(1569*1.19,.45),(2093*1.36,.3),(2900,.2)],2.4,1.7)
x=np.zeros(int(R*1.5))
for i,f in enumerate([1568,1976,2349,2637,3136,3951,4699]): b=bell([(f,1),(f*2.01,.3)],.9,5); o=int(i*.055*R); x[o:o+len(b)]+=b*.5
S['brillo']=verb(x,1.3,.3)
T=t(.35); S['laser']=np.sign(sweep(2600*np.exp(-T*9)+110))*np.exp(-T*8)*.5
S['bip']=np.sin(2*np.pi*1000*t(1.))*np.minimum(1,np.minimum(t(1.)*200,(1-t(1.))*200))
T=t(2.4); S['sirena']=lp(np.sign(sweep(720+260*np.sin(2*np.pi*.85*T)))*.6,2600)*np.minimum(1,(2.4-T)*4)
T=t(1.); S['rebobinar']=bp(noise(1.),1200+1500*np.abs(np.sin(2*np.pi*11*T)),4)*.8+.25*sweep(500+900*T+260*np.sin(2*np.pi*17*T)); S['rebobinar']*=np.minimum(1,(1-T)*12)
x=np.zeros(int(R*.6)); i=0
while i<len(x)-3000:
    n=int(rng.integers(500,3000)); k=rng.integers(0,4); T=np.arange(n)/R
    x[i:i+n]=[np.sign(np.sin(2*np.pi*rng.integers(80,2400)*T))*.6,rng.standard_normal(n)*.5,np.zeros(n),np.sin(2*np.pi*rng.integers(200,5000)*T)][k]; i+=n
S['glitch']=x
x=np.zeros(int(R*1.8))
for o,g in [(0,1),(.26,.7),(.9,1),(1.16,.7)]: T=t(.25); n=sweep(42+45*np.exp(-T*30))*np.exp(-T*15)*g; i=int(o*R); x[i:i+len(n)]+=n
S['latido']=np.tanh(x*1.8)
x=lp(noise(4.),900)*.12
for _ in range(90): i=int(rng.integers(0,len(x)-400)); x[i:i+300]+=noise(300/R)[:300]*np.exp(-np.arange(300)/28)*rng.uniform(.2,1)
S['vinilo']=x
x=noise(5.); x=(x-lp(x,700))*.25
for _ in range(900): i=int(rng.integers(0,len(x)-900)); n=np.arange(800)/R; x[i:i+800]+=np.sin(2*np.pi*rng.uniform(1500,6000)*n)*np.exp(-n*260)*rng.uniform(.02,.25)
S['lluvia']=x*np.minimum(1,np.minimum(t(5.)*4,(5-t(5.))*4))
T=t(5.); S['viento']=bp(noise(5.),420+260*np.sin(2*np.pi*.23*T)+120*np.sin(2*np.pi*.61*T),3.5)*(.6+.4*np.sin(2*np.pi*.31*T+1))*np.minimum(1,np.minimum(T*2,(5-T)*2))
# ---- Analógico
def clicks(d,rate,k,fc,g,jit=.002):
    x=np.zeros(int(R*d)+R//4)
    for i in range(int(d*rate)):
        n=noise(.05)*np.exp(-t(.05)*k)*g*rng.uniform(.75,1.1); o=int((i/rate+rng.uniform(0,jit))*R); x[o:o+len(n)]+=n
    return bp(x,fc,1.1)[:int(R*d)]
def motor(d,f): T=t(d); return sum(np.sin(2*np.pi*f*h*T+rng.uniform(0,6))*a for h,a in ((1,.5),(2,.35),(3,.2),(5,.12)))
def proy(d,rate=18): return clicks(d,rate,95,1900,1.)+clicks(d,rate,60,700,.8)*.8+clicks(d,rate*2,160,3600,.35)+motor(d,97)*.05+lp(noise(d),1400)*.10
x=proy(6.); f=int(.03*R); x[:f]*=np.linspace(0,1,f); x[-f:]*=np.linspace(1,0,f); S['proyector']=x
d=2.2; x=np.zeros(int(R*d)); pos=.25
n=noise(.06)*np.exp(-t(.06)*90); x[:len(n)]+=bp(n,900,1)*2
while pos<d-.1:
    r=2+16*min(1,(pos-.2)/1.4)**.8; n=bp(noise(.05)*np.exp(-t(.05)*90),1500,1.1)*1.3; o=int(pos*R); x[o:o+len(n)]+=n; pos+=1/r
S['arranque']=x+(motor(d,60)*0+sweep(25+75*np.minimum(1,t(d)/1.5)))*.07*np.minimum(1,t(d)*2)+lp(noise(d),1200)*.09*np.minimum(1,t(d))
x=np.zeros(int(R*.34))
for o,k,fc,g in ((0,120,1100,1.),(.012,60,420,.9),(.085,150,2300,.9),(.10,70,500,.8),(.19,45,1500,.25)):
    n=bp(noise(.13)*np.exp(-t(.13)*k),fc,1.2)*g; i=int(o*R); x[i:i+len(n)]+=n
S['obturador']=x
x=np.zeros(int(R*1.25))
for i in range(17): o=int((.05+i*.045+rng.uniform(0,.006))*R); n=bp(noise(.03)*np.exp(-t(.03)*200),2700+rng.uniform(-300,300),1.6)*(.5+.03*i); x[o:o+len(n)]+=n
n=bp(noise(.1)*np.exp(-t(.1)*70),1000,1)*1.6; o=int(.95*R); x[o:o+len(n)]+=n; S['carrete']=x+np.pad(bp(noise(.9),1500,1)*.09,(0,int(R*1.25)-int(R*.9)))
x=np.zeros(int(R*2.3))
for o,k,fc,g in ((.0,45,650,.8),(.32,50,380,1.),(.40,90,1700,.6),(.95,60,300,1.1),(1.02,120,1500,.7),(1.75,70,450,.8)): n=bp(noise(.25)*np.exp(-t(.25)*k),fc,1.1)*g*2; i=int(o*R); x[i:i+len(n)]+=n
T=t(2.3); S['cintadentro']=x+np.sin(2*np.pi*np.cumsum(140+60*np.sin(2*np.pi*.7*T))/R)*.06*((T>.45)&(T<1.75))+lp(noise(2.3),900)*.05*((T>.4))
T=t(6.); x=noise(6.); x=x-lp(x,1200); S['soplido']=x*(.8+.2*np.sin(2*np.pi*.4*T))*.35+np.sin(2*np.pi*50*T)*.02
T=t(3.); S['estatica']=noise(3.)*.5+np.sign(np.sin(2*np.pi*50*T))*.03
for k in ('moneda','error','camara','brillo','laser','sirena'): S.pop(k,None)
def save(x,p,g=.89):
    x=x/(abs(x).max()+1e-9)*g; w=wave.open('/tmp/s.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
    subprocess.run(['ffmpeg','-v','error','-y','-i','/tmp/s.wav','-c:a','aac','-b:a','112k',p],check=True)
for k,v in S.items(): save(v,os.path.join(out,f'sfx_{k}.m4a'),.35 if k in ('soplido','estatica') else .89)
print(len(S))
