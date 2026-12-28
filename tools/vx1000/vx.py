import cv2,numpy as np
cv2.setNumThreads(2)
ss=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
LW=np.array([.114,.587,.299],np.float32)   # BGR
def base(Y,r):  # luz de la escena por zonas, respetando bordes (filtro guiado)
    I=Y; k=(2*r+1,)*2; m=cv2.blur(I,k); v=cv2.blur(I*I,k)-m*m; a=v/(v+.10); return cv2.blur(a,k)*I+cv2.blur(m*(1-a),k)
def escena(fr):  # una vez por clip: exposición y si es de noche
    i=cv2.resize(fr,(270,480),interpolation=cv2.INTER_AREA).astype(np.float32)/255; Y=(i@LW); up=i[:120]; sky=up[(up[...,0]>up[...,2]*1.15)]
    # el cielo decide: azul oscuro es noche, claro es día; sin cielo azul manda lo más claro de arriba
    v=np.median(sky@LW) if len(sky)>8000 else np.percentile(up@LW,85)-.12; n=float(ss(.46,.34,np.float32(v)))
    return dict(p50=float(np.percentile(Y,50)),p90=float(np.percentile(Y,90)),noche=n)
def vx(fr,E,t=0,noche=None,quem=1.0,cal=1.0,res=1.0,fil=1.0,esc=1.0,rng=np.random.default_rng(1)):
    n=E['noche'] if noche is None else noche; H0,W0=fr.shape[:2]; k0=540*res/min(H0,W0); W,H=int(round(W0*k0/2)*2),int(round(H0*k0/2)*2)
    s=cv2.resize(fr,(W,H),interpolation=cv2.INTER_AREA).astype(np.float32)/255; L=s**2.2; Y=np.maximum(L@LW,1e-5); lg=np.log2(Y); B=base(lg,min(W,H)//14)
    # 1. deshacer el revelado del móvil: la luz de cada zona vuelve a separarse
    piv=np.log2(max(E['p50'],.05)**2.2); ke=.42-.10*n; g=(B-piv)*ke+(lg-B)*-.12
    ev=(.02*(1-n)-1.10*n)
    b,gr,r=L[...,0],L[...,1],L[...,2]; azul=ss(.02,.30,(b-r)/(b+gr+r+1e-4)); alto=1-ss(.25,.6,np.linspace(0,1,H,dtype=np.float32))[:,None]; cielo=azul*alto*ss(.05,.12,Y)
    g=np.clip(g+ev-cielo*(.55*(1-n)+.45*n),-6,2.2); 
    luz=ss(.62,.93,s.max(2)); g=g+n*luz*.25                               # de noche solo mandan las luces
    L=L*np.exp2(g)[...,None]
    # 2. balance fijo de cámara: la luz de tarde y las farolas se van a ámbar, el cielo a lavanda
    c=cal*(1+.5*n); L=L*np.array([1-.120*c-.07*n,1-.022*c,1+.080*c+.035*n],np.float32); y=(L@LW)[...,None]; sat=(1.50-.32*n)*(1-.35*ss(.45,1.1,y)); ro=ss(.12,.55,(L[...,2:]-L[...,:1])/(y*2+1e-3)); ve=ss(.10,.45,(L[...,1:2]-np.maximum(L[...,2:],L[...,:1])*.92)/(y+1e-3)); sat=1+(sat-1)*(1-.88*ro*(1-n))*(1-.85*ve); L=y+(L-y)*sat
    y=(L@LW)[...,None]; az=np.maximum((L[...,:1]-y)/(y+1e-4),0); L[...,:1]-=y*az*(.72*(1-ss(.35,.95,az)))*(1-np.clip(cielo*2.2,0,1))[...,None]; ci=(cielo*(1-.35*n))[...,None]; y=(L@LW)[...,None]; L=L*(1-ci)+ci*y*np.array([2.25+.05*n,.97-.02*n,.55-.02*n],np.float32)
    # verdes a oliva, rojos hondos
    y=L@LW; vd=ss(.06,.40,(L[...,1]-np.maximum(L[...,2],L[...,0]))/(y+1e-3))*(1-np.clip(cielo*2,0,1)); L[...,2]+=vd*(L[...,1]-L[...,2])*.52; L[...,1]*=1-.13*vd; L[...,0]*=1-.18*vd
    rj=ss(.25,1.1,(L[...,2]-np.maximum(L[...,1],L[...,0]))/(y+1e-3)); L*=(1-.20*rj)[...,None]; L[...,0]*=1-.25*rj
    # grises y sombras a cálido oliva, como en la cinta
    y=(L@LW); gr0=(1-ss(.10,.75,(L.max(2)-L.min(2))/(y+1e-3)))*(1-np.clip(cielo*2.2,0,1)); L*=1+gr0[...,None]*np.array([-.17,.012,.045],np.float32)*cal
    # halo de la óptica
    h=cv2.GaussianBlur(np.maximum(L-.9,0),(0,0),12); L=L+h*.0
    # 3. tres CCD: cada canal se recorta por su lado, con un codo corto
    L=np.maximum(L,0)*(1.0+.09*quem*(1-n)*.4); k=.62; L=np.where(L<k,L,k+(1-k)*(1-np.exp(-(L-k)/(1-k)*1.15)))
    V=np.minimum(L*1.04,1)**((1/2.2)*(1.17-.12*n)); V=np.clip(V+(V-.45)*V*(1-V)*(.55-.25*n),0,1); pie=.095*(1-n)+.030*n; V=V*(.985-pie)+pie
    # raya de las luces reventadas
    hot=(ss(.985,1.0,V.min(2))).astype(np.float32); 
    d1=.95*fil; m=lambda c,dy,dx:cv2.warpAffine(c,np.float32([[1,0,dx],[0,1,dy]]),(W,H),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
    V=np.stack([m(V[...,0],-.45*d1,.25*d1),V[...,1],m(V[...,2],d1,-.20*d1)],2)
    if esc>0:   # medio cuadro: una línea de cada dos, y la otra copiada casi entera de su vecina
        a=V[0::2]; b=np.concatenate([a[1:],a[-1:]]); q=V.copy(); k=.5+.36*esc; q[1::2]=(a*k+b*(1-k))[:q[1::2].shape[0]]; V=q
    # 4. cinta: luz con realce gordo, color con cuatro veces menos detalle y corrido
    y=V@LW; cb,cr=V[...,0]-y,V[...,2]-y; y0=cv2.GaussianBlur(y,(0,0),sigmaX=.62,sigmaY=.30); d=y0-cv2.GaussianBlur(y0,(0,0),sigmaX=1.7,sigmaY=1.3); d=np.sign(d)*np.maximum(np.abs(d)-.010,0); y=y0+np.clip(d*1.15,-.11,.06)
    q=lambda c:np.roll(cv2.GaussianBlur(cv2.resize(cv2.resize(c,(W//4,H),interpolation=cv2.INTER_AREA),(W,H),interpolation=cv2.INTER_LINEAR),(0,0),sigmaX=1.5,sigmaY=.45),1,1); cb,cr=q(cb),q(cr)
    z=rng.standard_normal((H,W)).astype(np.float32); z=cv2.GaussianBlur(z,(0,0),.5)*1.4; amp=.013+.004*n; y=y+z*amp*(1.2-y)*(1-.5*n*(1-ss(.05,.22,y))); zc=cv2.resize(rng.standard_normal((H//2,W//4,2)).astype(np.float32),(W,H)); zc=zc*((1.1-y)*(1-.6*n*(1-ss(.05,.25,y))))[...,None]; cb=cb+zc[...,0]*(.011+.004*n); cr=cr+zc[...,1]*(.011+.004*n)
    r=y+cr;b=y+cb;gg=(y-.299*r-.114*b)/.587; o=np.clip(np.stack([b,gg,r],2),0,1); return cv2.resize((o*255+.5).astype(np.uint8),(W0,H0),interpolation=cv2.INTER_CUBIC)
