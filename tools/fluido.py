"""Convierte RIFE 4.17 (https://github.com/hzwer/Practical-RIFE, licencia MIT) en App/Resources/ModeloFluido.mlpackage.
Python 3.11 con torch==2.7.0, coremltools==9.0 y numpy<2.1. Pesos:
https://github.com/Fannovel16/ComfyUI-Frame-Interpolation/releases/download/models/rife417.pth
"""
import numpy as np, coremltools as ct
import torch, torch.nn as nn, torch.nn.functional as F
FIJO=None   # (alto, ancho) al convertir
def conv(i,o,s=1): return nn.Sequential(nn.Conv2d(i,o,3,s,1),nn.LeakyReLU(0.2))
class Res(nn.Module):
    def __init__(s,c): super().__init__(); s.conv=nn.Conv2d(c,c,3,1,1); s.beta=nn.Parameter(torch.ones(1,c,1,1)); s.relu=nn.LeakyReLU(0.2)
    def forward(s,x): return s.relu(s.conv(x)*s.beta+x)
class Block(nn.Module):
    def __init__(s,i,c,out):
        super().__init__(); s.conv0=nn.Sequential(conv(i,c//2,2),conv(c//2,c,2)); s.convblock=nn.Sequential(*[Res(c) for _ in range(8)]); s.lastconv=nn.Sequential(nn.ConvTranspose2d(c,4*out,4,2,1),nn.PixelShuffle(2))
    def forward(s,x,flow,k):
        H,W=FIJO or (int(x.shape[2]),int(x.shape[3]))
        if k!=1: x=F.interpolate(x,size=(H//k,W//k),mode='bilinear',align_corners=False)
        if flow is not None:
            if k!=1: flow=F.interpolate(flow,size=(H//k,W//k),mode='bilinear',align_corners=False)/k
            x=torch.cat((x,flow),1)
        t=s.lastconv(s.convblock(s.conv0(x)))
        if k!=1: t=F.interpolate(t,size=(H,W),mode='bilinear',align_corners=False)
        return t[:,:4]*k,t[:,4:5],t[:,5:]
class Head(nn.Module):
    def __init__(s,a,b): super().__init__(); s.cnn0=nn.Conv2d(3,a,3,2,1); s.cnn1=nn.Conv2d(a,a,3,1,1); s.cnn2=nn.Conv2d(a,a,3,1,1); s.cnn3=nn.ConvTranspose2d(a,b,4,2,1); s.relu=nn.LeakyReLU(0.2)
    def forward(s,x): return s.cnn3(s.relu(s.cnn2(s.relu(s.cnn1(s.relu(s.cnn0(x)))))))
REJ={}
def warp(x,f):
    H,W=FIJO or (int(x.shape[2]),int(x.shape[3]))
    k=(H,W)
    if k not in REJ: REJ[k]=(torch.linspace(-1,1,W).view(1,1,W).repeat(1,H,1),torch.linspace(-1,1,H).view(1,H,1).repeat(1,1,W))
    gx=REJ[k][0]+f[:,0]*(2/(W-1)); gy=REJ[k][1]+f[:,1]*(2/(H-1))
    return F.grid_sample(x,torch.stack((gx,gy),3),mode='bilinear',padding_mode='border',align_corners=True)
class Net(nn.Module):
    def __init__(s,v):
        super().__init__(); s.v=v
        if v=='4.7': s.encode=nn.Sequential(nn.Conv2d(3,16,3,2,1),nn.ConvTranspose2d(16,4,4,2,1)); e=8; o=6; cs=[192,128,96,64]; ex=0
        if v=='4.17': s.encode=Head(32,8); e=16; o=6; cs=[192,128,96,64]; ex=0
        if v=='4.26': s.encode=Head(16,4); e=8; o=13; cs=[192,128,96,64,32]; ex=8
        s.n=len(cs)
        for i,c in enumerate(cs): setattr(s,f'block{i}',Block(7+e if i==0 else 12+e+ex,c,o))
    def forward(s,a,b,t,ks=None):
        ks=ks or ([16,8,4,2,1] if s.v=='4.26' else [8,4,2,1])
        f0,f1=s.encode(a),s.encode(b); T=a[:,:1]*0+t; fl=None
        for i in range(s.n):
            bl=getattr(s,f'block{i}')
            if fl is None: fl,m,ft=bl(torch.cat((a,b,f0,f1,T),1),None,ks[i])
            else:
                x=[warp(a,fl[:,:2]),warp(b,fl[:,2:4]),warp(f0,fl[:,:2]),warp(f1,fl[:,2:4]),T,m]+([ft] if s.v=='4.26' else [])
                d,m,ft=bl(torch.cat(x,1),fl,ks[i]); fl=fl+d
        return fl,m
def load(p,v):
    n=Net(v); sd=torch.load(p,map_location='cpu',weights_only=True); sd={k.replace('module.',''):w for k,w in sd.items()}
    r=n.load_state_dict(sd,strict=False); 
    if r.missing_keys: print('faltan',r.missing_keys[:5])
    if r.unexpected_keys: print('sobran',r.unexpected_keys[:3])
    return n.eval()
H,W=384,640
class M(nn.Module):
    def __init__(s): super().__init__(); s.n=load('rife417.pth','4.17')
    def forward(s,a,b,t):
        f,m=s.n(a,b,t); m=torch.sigmoid(m); u=m*0+1
        # fracción del ancho y del alto; sale por filas para leerlo como una imagen
        x=torch.cat((f[:,0:1]/W,f[:,1:2]/H,m,u),1).permute(0,2,3,1); y=torch.cat((f[:,2:3]/W,f[:,3:4]/H,m,u),1).permute(0,2,3,1)
        return x,y
FIJO=(H,W)
m=M().eval(); a=torch.rand(1,3,H,W); b=torch.rand(1,3,H,W); t=torch.full((1,1,1,1),.5)
with torch.no_grad(): m(a,b,t); tr=torch.jit.trace(m,(a,b,t),check_trace=False)
k=ct.convert(tr,inputs=[ct.ImageType('a',shape=a.shape,scale=1/255.,color_layout=ct.colorlayout.RGB),ct.ImageType('b',shape=b.shape,scale=1/255.,color_layout=ct.colorlayout.RGB),ct.TensorType('t',shape=t.shape)],
  outputs=[ct.TensorType('f0',dtype=np.float16),ct.TensorType('f1',dtype=np.float16)],minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT16,convert_to='mlprogram')
k.author='RIFE 4.17 (hzwer, MIT)'; k.short_description='Fotogramas intermedios'; k.save('ModeloFluido.mlpackage')
from collections import Counter
print(Counter(o.op_type for o in k._mil_program.functions['main'].operations).most_common(20))
