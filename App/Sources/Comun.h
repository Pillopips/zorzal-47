// Funciones comunes de los efectos. uv de 0 a 1 con Y hacia abajo.
#pragma once
#include <CoreImage/CoreImage.h>
using namespace metal;
typedef coreimage::sampler S;
typedef coreimage::destination D;

static float2 uvOf(D d, float2 sz) { float2 p = d.coord(); return float2(p.x / sz.x, 1.0 - p.y / sz.y); }
static float4 at(S s, float2 uv, float2 sz) {
    uv = clamp(uv, 0.5 / sz, 1.0 - 0.5 / sz);
    return s.sample(s.transform(float2(uv.x * sz.x, (1.0 - uv.y) * sz.y)));
}
static float2 mir(float2 u) { return 1.0 - abs(1.0 - fmod(abs(u), 2.0)); }
static float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
static float h2(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
static float ns(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + float2(1, 0)), f.x), mix(h2(i + float2(0, 1)), h2(i + float2(1, 1)), f.x), f.y);
}
static float fbm(float2 p) { float a = 0.5, r = 0; for (int i = 0; i < 5; i++) { r += a * ns(p); p *= 2.03; a *= 0.5; } return r; }
static float lum(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }
static float3 scr(float3 a, float3 b) { return 1.0 - (1.0 - a) * (1.0 - b); }
static float2 rot(float2 p, float a) { float c = cos(a), s = sin(a); return float2(c * p.x - s * p.y, s * p.x + c * p.y); }
static float3 hsv(float h, float s, float v) { float3 p = abs(fract(float3(h, h + 2.0 / 3, h + 1.0 / 3)) * 6.0 - 3.0); return v * mix(float3(1), clamp(p - 1.0, 0.0, 1.0), s); }
static float3 rgb2hsv(float3 c) {
    float4 K = float4(0, -1.0 / 3, 2.0 / 3, -1);
    float4 p = mix(float4(c.bg, K.wz), float4(c.gb, K.xy), step(c.b, c.g));
    float4 q = mix(float4(p.xyw, c.r), float4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    return float3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-6)), d / (q.x + 1e-6), q.x);
}
static float ss(float a, float b, float x) { return smoothstep(a, b, x); }

