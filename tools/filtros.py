"""Prepara los filtros de PipsVids a partir de Editor 2 (repo app-2-nativa).
uso: python3 tools/filtros.py ../app-2-nativa/nativa/Resources
Deja App/Resources/filtros.bin (tablas 25x25x25 en RGB de 8 bits, R la más rápida) y filtros.json (lista).
Orden del .bin: una tabla por filtro y, detrás, 6 más por cada filtro con Carácter: -6, -3, +3, +6 y Calidez -6, +6."""
import json,sys,os,numpy as np,cv2
R=sys.argv[1].rstrip('/')+'/'
fl=[x for x in json.load(open(R+'filters.json')) if not x.get('custom')]
B=np.fromfile(R+'vslut.bin','u1').reshape(-1,46875); V=np.fromfile(R+'vsub.bin','u1').reshape(-1,6,46875); vs={x['id']:(i,x['cal']) for i,x in enumerate(json.load(open(R+'vsub.json')))}
SEL=[('Película','KP4 KG2 KU4 KA1 KP7 KP9 FP8 FP1 FA1 FT6 FV5 AV8'),('Cine','HB1 HB2 C1 C7 G8 H5 P8 T1 M5 IND2 P5 L11'),('Retrato','A6 A4 E4 G3 K2 S2 U4'),('B y N','B5 X1 X4 X6 IH5 KT32')]
REC='Portra 400,Gold 200,Ektar 100,Superia 400,CineStill 800T,Velvia 50,Cross-process,Tri-X 400'.split(',')
L=np.array([.2126,.7152,.0722],'f4'); ss=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def h2r(h): return np.clip(np.abs(((h+np.array([0,2/3,1/3]))%1)*6-3)-1,0,1).astype('f4')
def receta(d,c0,mean=.47):
    g=lambda k,x=0.: d.get(k,x); c=c0.reshape(-1,3).astype('f4')/255; org=c.copy()
    l=np.maximum(c,0)**2.2*2**g('exposure'); t,ti=g('temp'),g('tint')
    l=l*np.array([(1+t*.3)*(1+ti*.05),1-ti*.15,(1-t*.3)*(1+ti*.05)],'f4'); c=l**(1/2.2)
    wp,bp=1-g('whites')*.2,-g('blacks')*.1; c=(c-bp)/(wp-bp)
    y=(c@L)[:,None]; c=np.maximum(c+g('shadows')*.3*np.clip(1-y,0,1)**2+g('highlights')*.3*np.clip(y,0,1)**2,0)
    pv=.5+(np.clip(mean,.25,.7)-.5)*.6; cc=np.clip(c,0,1); tt=np.where(cc>=pv,.5+.5*(cc-pv)/(1-pv),.5*cc/pv); s=tt*tt*(3-2*tt); sc=np.where(s>=.5,pv+2*(s-.5)*(1-pv),2*s*pv)
    k=g('contrast'); c=c+(sc-c)*np.clip(k,0,1)
    if k<0: w=1-np.clip(np.abs(c-pv)/max(pv,1-pv),0,1); c=c+(pv-c)*(-k*.5*w)
    if g('rolloff')>0: kn=1-.5*g('rolloff')**.7; o=np.maximum(c-kn,0); c=c-o+(1-kn)*np.tanh(o/(1-kn))
    if g('fade')>0:
        fd=g('fade')*1.0; fog=1+(h2r(g('shHue',200)/360)*1.15-1)*min(1,g('shSat'))*.8; c=c*(1-fd*.04)+fd*.17*np.clip(1-c,0,1)**2*fog
    y=(c@L)[:,None]; sm=(c.max(1)-c.min(1))[:,None]; k=(1+g('saturation'))*(1+g('vibrance')*(1-np.clip(sm*1.5,0,1))); dk=k-1; dk=np.where(dk>0,dk*(1-.22*ss(.78,1,y)-.18*(1-ss(0,.12,y))),dk); c=np.maximum(y+(c-y)*(1+dk),0)
    if g('skin'):
        r=np.clip(c,0,1); Y=r@np.array([.299,.587,.114],'f4'); rng=.5; q=np.hypot(((r[:,2]-Y)*.564+.095)/(.06*(.6+rng)),((r[:,0]-Y)*.713-.095)/(.056*(.6+rng))); e=1-ss(.75,1.25,q)
        mx,mn=r.max(1),r.min(1); st=(mx-mn)/np.maximum(mx,1e-3); sw=ss(.14,.26,st)*(1-ss(.52,.7,st)); hr=(r[:,1]-r[:,2])/np.maximum(r[:,0]-r[:,2],1e-3); hw=ss(.1,.2,hr)*(1-ss(.52,.66,hr)); od=ss(-.01,.03,r[:,0]-r[:,1])*ss(-.01,.04,r[:,1]-r[:,2])
        sk=e*sw*hw*od*ss(.07,.2,Y)*(1-ss(.93,1,Y)); a=-g('skin')*.32*sk; I=c@np.array([.596,-.274,-.322]);Q=c@np.array([.211,-.523,.312]);yy=c@np.array([.299,.587,.114]);I2=I*np.cos(a)-Q*np.sin(a);Q2=I*np.sin(a)+Q*np.cos(a)
        c=np.maximum(np.stack([yy+.956*I2+.621*Q2,yy-.272*I2-.647*Q2,yy-1.106*I2+1.703*Q2],1),0)
    if any(x.startswith('hsl') for x in d):
        h=cv2.cvtColor(np.clip(c,0,1).astype('f4').reshape(-1,1,3),cv2.COLOR_RGB2HSV).reshape(-1,3); D=np.zeros_like(h); sw=ss(.02,.2,h[:,1])
        for i,cen in enumerate([0,30,60,120,180,240,280,320]):
            w=np.maximum(1-np.abs((h[:,0]-cen+180)%360-180)/40,0); w=w*w*(3-2*w)
            for j,n in enumerate('HSL'): D[:,j]+=w*g(f'hsl{n}{i}')
        h[:,0]=(h[:,0]+D[:,0]*sw*30)%360; h[:,1]=np.clip(h[:,1]*(1+D[:,1]*sw),0,1); h[:,2]=np.clip(h[:,2]*(1+D[:,2]*sw*.5),0,1); c=cv2.cvtColor(h.astype('f4').reshape(-1,1,3),cv2.COLOR_HSV2RGB).reshape(-1,3)
    if g('shSat')or g('hiSat')or g('midSat'):
        lq=np.clip(np.clip(c,0,1)@L,0,1)[:,None]; md=1-np.abs(2*lq-1); md=md*md*(3-2*md)
        ct=c*(1+(h2r(g('shHue',200)/360)-1)*np.minimum(g('shSat')*.9*(1-lq)**1.4,1))*(1+(h2r(g('hiHue',40)/360)-1)*np.minimum(g('hiSat')*.4*lq**1.4,1))*(1+(h2r(g('midHue',30)/360)-1)*np.minimum(g('midSat')*.7*md,1))
        c=ct*np.minimum((c@L)[:,None]/np.maximum((ct@L)[:,None],1e-3),3)
    lo=(org@L)[:,None]; lc=(c@L)[:,None]; cn3=c-lc; co=np.linalg.norm(org-lo,axis=1,keepdims=True); cn=np.linalg.norm(cn3,axis=1,keepdims=True); lq=np.clip(lc,0,1)
    al=co*1.5+(.115+(.022-.115)*ss(.6,.95,lq))*np.clip(lq/.4,.2,1)*d.get('cap',1); xq=cn/al; yq=np.where(xq<.7,xq,.7+.3*np.tanh((xq-.7)/.3)); c=np.where(cn>1e-4,lc+cn3*(yq*al/np.maximum(cn,1e-6)),c)
    return (np.clip(c,0,1)*255).reshape(c0.shape)
def cubo(d,n=25):
    v=np.linspace(0,255,n); b,gg,r=np.meshgrid(v,v,v,indexing='ij'); return receta(d,np.stack([r,gg,b],-1).astype('f4'))
film=json.load(open(R+'looks.json'))['film']

# Más carácter que en Editor 2: en vídeo las recetas se parecían demasiado entre sí y al original
F={'Portra 400':1.9,'Gold 200':1.9,'Ektar 100':1.8,'Superia 400':2.3,'CineStill 800T':2.2,'Velvia 50':1.45,'Cross-process':1.9,'Tri-X 400':1.2}
NO={'rolloff','shHue','hiHue','midHue','grain','grainSize','grainColor','grainSoft','grainClump','grainRough','grainOutlier','halation','vignette','glow','glowSize','aberration'}
EX={'Portra 400':dict(hslH5=-.35,hslS5=-.25,hslS1=.06,exposure=.14),'Gold 200':dict(hslS2=.25,hslH5=-.25,exposure=.06),'Ektar 100':dict(hslS0=.4,hslS1=-.12,hslH4=.25,hslS4=.1,hslS5=.05,contrast=.26,temp=.09,shSat=.1,shHue=20,hiSat=.12,hiHue=35),'Superia 400':dict(hslS3=.3,hslH3=.25,shSat=.32,tint=-.2),'CineStill 800T':dict(hslS4=.25,shSat=.42,hiSat=.3),'Velvia 50':dict(hslS1=-.15,hslS3=.35,hslH3=.15,hslH4=.35,hslH5=.45,hslS5=.2,tint=.12,temp=-.05,shSat=.3,shHue=275,contrast=.42,hiSat=.05),'Cross-process':dict(shSat=.5,hiSat=.5,hslH5=-.4),'Tri-X 400':dict()}
def fuerte(n):
    d=dict(next(x['d'] for x in film if x['name']==n)); f=F[n]
    d={k:(v if k in NO else v*f) for k,v in d.items()}; d.update(EX[n]); d['saturation']=max(-1,d.get('saturation',0)); d['cap']=f; return d
base=[];sub=[];out=[]
for cat,l in SEL:
    for n in l.split():
        k=next(i for i,x in enumerate(fl) if x['name']==n); e=dict(id='v:'+n,name=n,cat=cat); base.append(B[k])
        if fl[k]['id'] in vs: s,cal=vs[fl[k]['id']]; e['sub']=len(sub); e['cal']=cal; sub.append(V[s])
        out.append(e)
for n in REC:
    d=next(x['d'] for x in film if x['name']==n); base.append(cubo(fuerte(n)).round().astype('u1').ravel()); g=lambda k,v=0.: d.get(k,v)
    e=dict(id='r:'+n,name=n,cat='Recetas',gran=round(g('grain')*.62,3),tam=round(min(2.2,max(1,g('grainSize',1)*1.25)),2),cro=round(g('grainColor'),2),agl=round(g('grainClump'),2))
    if g('halation'): e['hal']=round(min(1.2,g('halation')*2.3),2)
    if g('vignette'): e['vin']=round(-g('vignette')*1.2,2)
    out.append(e)
P=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','App','Resources')
np.concatenate([np.stack(base).ravel(),np.stack(sub).ravel()]).tofile(os.path.join(P,'filtros.bin')); json.dump(out,open(os.path.join(P,'filtros.json'),'w'),ensure_ascii=False,separators=(',',':'))
print(len(base),'filtros,',len(sub),'con Carácter,',sum(e.get('cal',False) for e in out),'con Calidez')
