"""Pasa los efectos de Metal a GLSL (para Android/web y para probarlos aquí sin iPhone).
uso: from a_glsl import glsl; glsl('grano_pro') → código del shader con uniforms p0.. según la firma"""
import re, os
SRC=os.path.join(os.path.dirname(__file__),'..','App','Sources')
def load():
    t=''
    for f in ('Comun.h','Kernels.metal','Analogico.metal','Revelado.metal','Fugas.metal','Color.metal','Vx.metal'): t+=open(os.path.join(SRC,f),encoding='utf-8').read()+'\n'
    t=re.sub(r'#include.*|#pragma.*|using namespace.*|typedef.*','',t); t=re.sub(r'//.*','',t)
    return t
def expand(t):
    """las macros cortas de los efectos"""
    t=re.sub(r'#define (FX|TR|TR2|TR3|UV|TV|T|B|TA|TB)\b.*','',t)
    t=re.sub(r'\bFX\((\w+)\)',r'extern "C" float4 fx_\1(S s, S b, float2 sz, float t, float k, D d)',t); t=re.sub(r'\bTR[23]?\((\w+)\)',r'extern "C" float4 tr_\1(S a, S b, float2 sz, float p, D d)',t)
    t=re.sub(r'\bUV\b','float2 uv = uvOf(d, sz); float ar = sz.x / sz.y;',t); t=re.sub(r'\bTV\b','float2 uv = uvOf(d, sz); float ar = sz.x / sz.y;',t)
    for m,s in (('TA','a'),('TB','b'),('T','s'),('B','b')): t=re.sub(rf'\b{m}\(',f'at({s}, sz, ',t)
    return t
def conv(t):
    t=re.sub(r'\bstatic\b','',t); t=re.sub(r'\bfloat([234])\b',r'vec\1',t); t=re.sub(r'\bS (\w)\b',r'sampler2D \1',t); t=t.replace('thread float &ruido','inout float ruido')
    t=re.sub(r'\bfmod\(','mod(',t); t=re.sub(r'\bfract\b','fract',t); t=re.sub(r'\batan2\(','atan(',t); t=re.sub(r'(\d)\.0?f\b',r'\1.0',t); t=t.replace('float in =','float dentro_ =')
    t=re.sub(r'(vec[234]) (\w+) = 0;',r'\1 \2 = \1(0.0);',t); t=re.sub(r'\(void\)\w+;','',t)
    return t
def funcs(t):
    out=[];i=0
    for m in re.finditer(r'extern "C" float4 (\w+)\(([^{]*)\) ?\{',t):
        k=m.end();n=1
        while n: n+= {'{':1,'}':-1}.get(t[k],0); k+=1
        out.append((m.group(1),m.group(2),t[m.end():k-1],m.start(),k))
    return out
def glsl(name):
    t=expand(load()); fs=funcs(t); body=t
    for f in reversed(fs): body=body[:f[3]]+body[f[4]:]
    f=next(x for x in fs if x[0]==name); args=[a.strip().rsplit(' ',1) for a in f[1].split(',')]
    uni=''
    for ty,n in args:
        if ty=='D': continue
        uni+=f"uniform {dict(S='sampler2D',float='float',float2='vec2',float4='vec4').get(ty,ty)} {n};\n"
    head='#version 330\nprecision highp float;\nout vec4 sal_;\n'
    common=conv(body).replace('D d','vec2 d').replace('d.coord()','d')
    common=re.sub(r'vec4 at\(sampler2D s, vec2 uv, vec2 sz\) \{.*?\n\}','vec4 at(sampler2D s, vec2 uv, vec2 sz) { uv = clamp(uv, 0.5 / sz, 1.0 - 0.5 / sz); return texture(s, uv); }\nvec4 at(sampler2D s, vec2 sz, vec2 uv) { return at(s, uv, sz); }',common,flags=re.S)
    b=conv(f[2]); b=re.sub(r'\breturn ([^;]+);',r'{ sal_ = \1; return; }',b); b=re.sub(r'\bin\b','dentro_',b)
    # evitar at() ambiguo: las macros usan (s, sz, uv)
    common=common.replace('vec4 at(sampler2D s, vec2 sz, vec2 uv)','vec4 atm(sampler2D s, vec2 sz, vec2 uv)'); b=re.sub(r'\bat\((\w), sz, ',r'atm(\1, sz, ',b)
    return head+common.replace('#define','//')+uni+'void main() { vec2 d = gl_FragCoord.xy;\n'+b+'\n}\n', args
