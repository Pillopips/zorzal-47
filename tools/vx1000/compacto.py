# Sonido con cuerpo y compacto: tres bandas comprimidas, algo de saturación en paralelo y el golpe por delante. Sin cola, sin eco y sin quitar graves
import numpy as np
from scipy.signal import butter,sosfilt,sosfiltfilt,lfilter
from cinta import lee,oido,golpes,bandas,SR,H,N,db
import numba as nb
@nb.njit(cache=True)
def seg(p,at,rl):
    y=np.empty(len(p)); g=0.
    for i in range(len(p)):
        g+=(p[i]-g)*(at if p[i]<g else rl); y[i]=g
    return y
def comp(b,ratio,at,rl,um,kn=6.,sube=0.,tope=5.):   # b: canales; umbral respecto a lo que suena normalmente
    m=b.mean(1) if b.ndim>1 else b; a=np.exp(-1/(SR*.006)); nv=10*np.log10(lfilter([1-a],[1,-a],m*m)+1e-11); z=nv[::240]; ref=np.median(z[z>-80]) if (z>-80).any() else -50
    o=nv-ref-um; q=np.where(o<-kn/2,0,np.where(o>kn/2,o,(o+kn/2)**2/(2*kn))); g=np.maximum(-q*(1-1/ratio),-tope); lo=np.clip(-(nv-ref)-3,0,12); g=g+lo*sube*(nv-ref>-26)
    g=seg(g,1-np.exp(-1/(SR*at)),1-np.exp(-1/(SR*rl))); return b*10**(g/20)[:,None]
def camp(x,f,q,g):
    A=10**(g/40);w=2*np.pi*f/SR;al=np.sin(w)/2/q;c=np.cos(w);b=np.array([1+al*A,-2*c,1-al*A]);a=np.array([1+al/A,-2*c,1-al/A]);return lfilter(b/a[0],a/a[0],x,axis=0)
def est(x,f,g,alto):
    A=10**(g/40);w=2*np.pi*f/SR;c=np.cos(w);r=np.sin(w)/2*np.sqrt(2)*2*np.sqrt(A);s=-1 if alto else 1
    b=np.array([A*((A+1)-s*(A-1)*c+r),s*2*A*((A-1)-s*(A+1)*c),A*((A+1)-s*(A-1)*c-r)]);a=np.array([(A+1)+s*(A-1)*c+r,-s*2*((A-1)+s*(A+1)*c),(A+1)+s*(A-1)*c-r]);return lfilter(b/a[0],a/a[0],x,axis=0)
def compacto(x,cuerpo=1.,frente=1.,denso=1.,info=None):
    x=np.asarray(x,float); m=x.mean(1); ev,_,_=golpes(bandas(m)); g=np.zeros(len(m))
    for t in ev:
        c=t*H+N//2-int(.006*SR); a=max(0,c-60); g[a:c]=np.maximum(g[a:c],np.linspace(0,1,c-a)); q=np.exp(-np.arange(int(.2*SR))/(.028*SR)); k=g[c:c+len(q)]; g[c:c+len(q)]=np.maximum(k,q[:len(k)])
    y=sosfilt(butter(2,48,'high',fs=SR,output='sos'),x,axis=0)
    # centro más firme: los lados bajan y no llevan graves
    if y.shape[1]==2:
        M=y.mean(1);S=(y[:,0]-y[:,1])/2; S=sosfilt(butter(1,260,'high',fs=SR,output='sos'),S)*.62; y=np.stack([M+S,M-S],1)
    # tres bandas de fase lineal: suman exactamente el original
    lo=sosfiltfilt(butter(2,210,fs=SR,output='sos'),y,axis=0); hi=y-sosfiltfilt(butter(2,2600,fs=SR,output='sos'),y,axis=0); me=y-lo-hi
    lo=comp(lo,1+3*denso,.006,.11,3); me=comp(me,1+2*denso,.004,.16,6,sube=.12*denso); hi=comp(hi,1+1.6*denso,.003,.09,7,sube=.12*denso)
    G=g[:,None]; y=lo*10**((1.5*cuerpo+3.5*cuerpo*G)/20)+me*10**(1.5*cuerpo*G/20)+hi*10**((2.2*frente+3*frente*G)/20)
    y=camp(y,560,.8,-2.4); y=camp(y,125,.9,2.2*cuerpo); y=camp(y,3300,.7,2.6*frente); y=est(y,10500,-2.5,True); y=sosfilt(butter(4,15200,fs=SR,output='sos'),y,axis=0)
    # saturación suave en paralelo: arma el sonido y le da grano de cámara sin romper el golpe
    b=sosfilt(butter(1,[130,5200],'band',fs=SR,output='sos'),y,axis=0); r=np.sqrt(np.median(lfilter(np.ones(480)/480,1,b.mean(1)**2)[::480])+1e-12); d=np.tanh(b/(r*3.2)+.15)-np.tanh(.15); y=y+d*r*3.2*.45*denso
    y=y-y.mean(0); y=comp(y,1.5,.012,.22,8)
    if info is not None: info['ev']=len(ev)
    return y

@nb.njit(cache=True)
def _lim(p,la,rl):
    n=len(p); m=np.ones(n); 
    for i in range(n):
        v=1.
        for j in range(i,min(n,i+la)):
            if p[j]<v: v=p[j]
        m[i]=v
    g=1.
    for i in range(n):
        g=m[i] if m[i]<g else g+(m[i]-g)*rl; m[i]=g
    return m
def limita(y,t=.89,cr=None):
    if cr: t=min(t,np.percentile(np.abs(y).max(1),99.8)*cr)   # con adelanto: el pico baja entero, no se aplasta
    pk=np.abs(y).max(1); la=int(.002*SR); g=_lim(np.minimum(1,t/np.maximum(pk,1e-9)),la,1-np.exp(-1/(SR*.05))); g=np.convolve(np.r_[np.ones(la-1)*g[0],g],np.ones(la)/la,'valid'); return np.clip(y*g[:,None],-t,t)
def igual(x,y):   # mismo volumen al oído, contando lo que quita el limitador
    b=oido(x)
    for _ in range(3): z=limita(y); y=y*10**((b-oido(z))/20)
    return limita(y)
def sonoro(x):   # volumen como lo percibe el oído (sonios): ni manda solo el golpe ni solo el rodar
    q=sosfilt(butter(2,[180,9000],'band',fs=SR,output='sos'),x,axis=0).mean(1)**2; n=len(q)//2400; return 10/.3*np.log10((q[:n*2400].reshape(n,2400).mean(1)**.3).mean()+1e-9)
def igual(x,y):
    b=sonoro(x)
    for _ in range(4): y=y*10**((b-sonoro(limita(y,cr=1.5)))/20)
    return limita(y,cr=1.5)
