# Lleva cada clip a la curva medida en dos cintas VX1000 en bruto (GrcbCkfrPIU y qxgdjzeaDmI): 188 s, 150 golpes
import numpy as np, subprocess, sys, json, os
from scipy.signal import fftconvolve, butter, sosfilt, lfilter
SR=48000
F=np.array([100,160,250,400,630,1000,1600,2500,4000,6300,8000,10000,12500,15000,17500.])
TR=np.array([-14.9,-13.2,-6.6,-4.4,-3,-2.9,-4.7,-10.1,-12.3,-16.5,-21.7,-25,-32.5,-41,-59])     # rodar
TH=np.array([-27.9,-25.4,-15.3,-10.9,-7.3,-4,-4.8,-8,-11.1,-16.4,-21.2,-25.4,-32.4,-40.6,-68])  # golpe
TC=np.array([-31.1,-29,-22.7,-19.6,-17.6,-17.6,-18.6,-23,-25.4,-29,-33.6,-37.5,-44.4,-53,-74])  # 50-90 ms después
IR=np.array([3.3,1.9,5,2,.4,-1.7,-6.1,-12.7,-13.8,-11.6,-16.9,-10.5,-15.7,-15.7,-17.4]); IH=np.array([-19.4,-18.8,-9.3,-8.6,-7.4,-4.2,-4.5,-8.6,-12.9,-15.6,-22.3,-19.1,-23.5,-24.2,-26.4])
N=1024;H=240;w=np.hanning(N+1)[:N]
ed=np.r_[F[0]/1.26,np.sqrt(F[1:]*F[:-1]),F[-1]*1.1]*N/SR; LO=np.maximum(1,np.round(ed[:-1]).astype(int)); HI=np.maximum(LO+1,np.round(ed[1:]).astype(int))
db=lambda x:10*np.log10(x+1e-13)
def bandas(m):
    T=(len(m)-N)//H; X=np.abs(np.fft.rfft(np.lib.stride_tricks.sliding_window_view(m,N)[::H][:T]*w))**2/N/N
    return np.stack([X[:,a:b].sum(1) for a,b in zip(LO,HI)],1)
def golpes(E):
    tot=db(E[:,2:11].sum(1)); hf=db(E[:,5:11].sum(1)); m0=np.median(tot[tot>-90]); T=len(E); ev=[]
    for t in range(12,T-6):
        if ev and t-ev[-1]<24: continue
        a=max(0,t-27); pre=db((10**(hf[a:t-3]/10)).mean())
        if hf[t]-pre>9 and hf[t]>m0: ev.append(t+int(np.argmax(hf[t:t+4])))
    c=np.zeros(T,bool)
    for t in ev: c[max(0,t-6):t+40]=1
    r=[t for t in range(T) if not c[t] and m0-8<tot[t]<m0+10]
    return ev,(r if len(r)>20 else [t for t in range(T) if not c[t]] or list(range(T))),tot
rel=lambda e:db((10**(e[...,5:8]/10)).sum(-1))[...,None]
def fir(g,n=2048,suave=1.0):   # curva en dB por bandas a filtro de fase mínima
    f=np.fft.rfftfreq(n,1/SR); G=np.interp(np.log(np.maximum(f,20)),np.log(np.r_[40,F,24000]),np.r_[g[0]-6,g,g[-1]-6]); M=np.r_[G,G[-2:0:-1]]*np.log(10)/20
    c=np.fft.ifft(M).real; k=np.zeros(n); k[0]=c[0]; k[1:n//2]=2*c[1:n//2]; k[n//2]=c[n//2]; h=np.fft.ifft(np.exp(np.fft.fft(k))).real; h[n//2:]*=0; h[n//4:n//2]*=np.cos(np.linspace(0,np.pi/2,n//4))**2; return h[:n//2]
def env(x,ta,tr):   # sube rápido, baja despacio
    y=np.empty(len(x)); g=0.; a=1-np.exp(-1/(SR*ta)); r=1-np.exp(-1/(SR*tr))
    for i,v in enumerate(x): g+=(v-g)*(a if v>g else r); y[i]=g
    return y
RG=np.random.default_rng(7)
def cinta(x,al=.85,cola=1.0,comp=1.0,choque=1.0,info=None):
    x=np.atleast_2d(x.T).T.astype(np.float64); m=x.mean(1); E=bandas(m); ev,rod,tot=golpes(E); e=db(E)
    R=np.median(e[rod]-rel(e[rod]),0); n=len(ev); h=(np.median(e[ev]-rel(e[ev]),0) if n else IH); k=n/(n+3); h=h*k+IH*(1-k); k=len(rod)/(len(rod)+60); R=R*k+IR*(1-k)
    lim=lambda g:np.clip(np.convolve(np.pad(g,1,'edge'),[.2,.6,.2],'valid'),-26,9)
    gR,gH=lim((TR-R)*al),lim((TH-h)*al); gR[-2:]=np.minimum(gR[-2:],[-24,-40]); gH[-2:]=np.minimum(gH[-2:],[-16,-40])
    s=np.zeros(len(m)); at=int(.0015*SR)
    for t in ev:
        c=t*H+N//2-int(.005*SR); a=max(0,c-at); s[a:c]=np.maximum(s[a:c],np.linspace(0,1,c-a)); q=np.exp(-np.arange(int(.5*SR))/(.055*SR)); b=s[c:c+len(q)]; s[c:c+len(q)]=np.maximum(b,q[:len(b)])
    fR,fH=fir(gR),fir(gH); L=len(m); y=np.stack([fftconvolve(x[:,j],fR)[:L]*(1-s)+fftconvolve(x[:,j],fH)[:L]*s for j in range(x.shape[1])],1)
    # cola: difusa, sin tono propio, solo tras el golpe y con el color medido
    if cola>0 and n:
        P=int(.32*SR); tt=np.arange(P)/SR; g=np.exp(-tt/.085)*np.minimum(1,tt/.004); z=sosfilt(butter(1,[190,2600],'band',fs=SR,output='sos'),RG.standard_normal((P,x.shape[1]))*g[:,None],axis=0); z/=np.sqrt((z**2).sum(0)); 
        ex=y*np.where(s>.35,1,0)[:,None]; y=y+cola*.42*np.stack([fftconvolve(ex[:,j],z[:,j])[:L] for j in range(x.shape[1])],1)
    # volumen de cámara: el rodar siempre alto, el golpe lo pisa y se recupera en medio segundo
    d=sosfilt(butter(1,200,'high',fs=SR,output='sos'),y.mean(1)); p=lfilter([1-np.exp(-1/(SR*.010))],[1,-np.exp(-1/(SR*.010))],d*d); nv=db(p); ref=np.median(nv[::480][nv[::480]>-75]) if (nv[::480]>-75).any() else -40
    q=nv-ref; red=np.where(q>1,(q-1)*.42,np.where(q<-2,np.maximum(q+2,-14)*.45,0))*comp; red=np.where(q<-30,0,red); y=y*10**(-env(np.maximum(red,-7)+7,.012,.35)+7)[:,None]**(1/20) if False else y*(10**((7-env(red+7,.012,.35))/20))[:,None]
    # la entrada de la cámara recorta el pico del golpe
    pk=np.percentile(np.abs(y),99.97); u=pk*(.62 if choque else 9); y=np.where(np.abs(y)<u,y,np.sign(y)*(u+(np.abs(y)-u)*(1-.8*choque))) if choque else y
    if info is not None: info.update(ev=n,gR=gR.round(1).tolist(),gH=gH.round(1).tolist())
    return y
def oido(y): q=sosfilt(butter(2,[250,9000],'band',fs=SR,output='sos'),np.asarray(y,float),axis=0); return 10*np.log10((q**2).mean()+1e-12)
def lee(f,a=0,z=8): return np.frombuffer(subprocess.run(['ffmpeg','-v','error','-ss',str(a),'-t',str(z-a),'-i',f,'-f','f32le','-ac','2','-ar','48000','-'],capture_output=True).stdout,np.float32).reshape(-1,2).copy()
