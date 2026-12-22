// Efectos y transiciones. Matemática pura sobre uv (0…1, Y hacia abajo) para poder llevarla tal cual a GLSL (Android y web).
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

// b = la misma imagen ya desenfocada (solo en los efectos que lo piden; si no, es igual que s)
#define FX(n) extern "C" float4 fx_##n(S s, S b, float2 sz, float t, float k, D d)
#define UV float2 uv = uvOf(d, sz); float ar = sz.x / sz.y; (void)ar; (void)b; (void)t;
#define T(u) at(s, (u), sz)
#define B(u) at(b, (u), sz)

// ---- Básicos / movimiento
FX(latido) { UV float q = pow(max(0.0, sin(t * 6.2832 * 1.0)), 3.0); return T((uv - 0.5) / (1.0 + 0.28 * k * q) + 0.5); }
FX(temblor) { UV float f = floor(t * 18.0); float2 o = (float2(h1(f), h1(f + 7.0)) - 0.5) * 0.09 * k; float z = 1.0 + 0.1 * k; return T(rot((uv - 0.5) / z, (h1(f + 3.0) - 0.5) * 0.06 * k) + 0.5 + o); }
FX(zoomlento) { UV float q = 0.5 - 0.5 * cos(t * 0.9); return T((uv - 0.5) / (1.0 + 0.5 * k * q) + 0.5); }
FX(camara) { UV float2 o = (float2(ns(float2(t * 1.1, 1.0)), ns(float2(3.0, t * 1.3))) - 0.5) * 0.12 * k; return T(rot((uv - 0.5) / (1.0 + 0.13 * k), (ns(float2(t * 0.8, 9.0)) - 0.5) * 0.08 * k) + 0.5 + o); }
FX(golpe) { UV float q = exp(-fract(t * 2.0) * 7.0) * k; float2 c = uv - 0.5; float4 r = 0; for (int i = 0; i < 14; i++) r += T(c * (1.0 - 0.25 * q * float(i) / 14.0) + 0.5); return r / 14.0; }
FX(estrobo) { UV float4 c = T(uv); float q = step(0.5, fract(t * 7.0)); c.rgb = mix(c.rgb, float3(c.a), q * k); return c; }
FX(parpadeo) { UV float4 c = T(uv); c.rgb *= 1.0 - k * 0.8 * step(0.55, ns(float2(t * 14.0, 2.0))); return c; }
FX(desenfoque) { UV return mix(T(uv), B(uv), clamp(k * 1.4, 0.0, 1.0)); }
FX(desenfpulso) { UV float q = 0.5 + 0.5 * sin(t * 5.0); return mix(T(uv), B(uv), q * k); }
FX(movimiento) { UV float4 r = 0; for (int i = 0; i < 24; i++) r += T(uv + float2((float(i) / 23.0 - 0.5) * 0.14 * k, 0)); return r / 24.0; }
FX(radial) { UV float4 r = 0; float2 c = uv - 0.5; for (int i = 0; i < 28; i++) r += T(c * (1.0 - 0.35 * k * float(i) / 28.0) + 0.5); return r / 28.0; }
FX(girozoom) { UV float2 c = (uv - 0.5) * float2(ar, 1); float4 r = 0; for (int i = 0; i < 24; i++) { float2 q = rot(c, (float(i) / 23.0 - 0.5) * 0.35 * k); r += T(q / float2(ar, 1) + 0.5); } return r / 24.0; }
FX(tilt) { UV float m = ss(0.12, 0.42, abs(uv.y - 0.5)); float4 c = mix(T(uv), B(uv), m * min(1.0, k * 1.5)); return c; }

// ---- Glitch
FX(rgb) { UV float o = 0.022 * k * (0.6 + 0.4 * sin(t * 9.0)); float4 c = T(uv); return float4(T(uv + float2(o, 0)).r, c.g, T(uv - float2(o, 0)).b, c.a); }
FX(glitch) { UV float f = floor(t * 11.0); float on = step(0.35, h1(f)); float l = floor(uv.y * (6.0 + 22.0 * h1(f + 2.0))); float j = (h1(l + f * 3.1) - 0.5) * step(0.62, h1(l * 1.7 + f)) * 0.32 * k * on;
    float2 u = float2(fract(uv.x + j + 1.0), uv.y); float o = 0.018 * k * on; float4 c = T(u); c.r = T(u + float2(o, 0)).r; c.b = T(u - float2(o, 0)).b; return c; }
FX(bloques) { UV float f = floor(t * 9.0); float2 g = floor(uv * float2(8, 14)); float r = h2(g + f); float2 u = uv; if (r > 1.0 - 0.3 * k) u += (float2(h2(g + f + 1.0), h2(g + f + 2.0)) - 0.5) * 0.35; float4 c = T(fract(u + 1.0)); if (r > 1.0 - 0.08 * k) c.rgb = c.gbr; return c; }
FX(vhs) { UV float n = ns(float2(uv.y * 60.0, t * 9.0)); float2 u = uv; u.x += (n - 0.5) * 0.012 * k; float bar = ss(0.03, 0.0, abs(uv.y - fract(t * 0.23))); u.x += bar * 0.06 * k * (h1(floor(uv.y * 240.0) + floor(t * 30.0)) - 0.3);
    float4 c = T(u); float o = 0.008 * k; float3 q = float3(T(u + float2(o, 0)).r, c.g, T(u - float2(o * 1.4, 0)).b); q = mix(float3(lum(q)), q, 1.0 - 0.25 * k); q += (h2(uv * sz * 0.5 + t * 60.0) - 0.5) * 0.16 * k; q *= 1.0 - 0.10 * k * step(0.5, fract(uv.y * sz.y / 4.0)); q = q * (1.0 - 0.1 * k) + float3(0.05, 0.03, 0.07) * k; return float4(clamp(q, 0.0, 1.0) * c.a, c.a); }
FX(crt) { UV float2 c = uv * 2.0 - 1.0; c *= 1.0 + 0.09 * k * dot(c.yx, c.yx); float2 u = c * 0.5 + 0.5; float in = step(0.0, u.x) * step(u.x, 1.0) * step(0.0, u.y) * step(u.y, 1.0); float4 p = T(u); float3 q = scr(p.rgb, B(u).rgb * 0.35 * k); q *= 1.0 - 0.35 * k * (0.5 + 0.5 * sin(u.y * 700.0)); float m = fmod(floor(uv.x * sz.x / 2.0), 3.0); q *= mix(float3(1), float3(m == 0.0 ? 1.25 : 0.85, m == 1.0 ? 1.25 : 0.85, m == 2.0 ? 1.25 : 0.85), k); q *= 1.0 - 0.45 * k * dot(c, c) * 0.5; return float4(q * in * p.a, p.a); }
FX(nieve) { UV float4 c = T(uv); float n = h2(floor(uv * sz / 3.0) + floor(t * 24.0) * 1.37); c.rgb = mix(c.rgb, float3(n) * c.a, 0.55 * k); return c; }
FX(entrelazado) { UV float l = step(0.5, fract(uv.y * 90.0)); float o = (l * 2.0 - 1.0) * 0.02 * k * sin(t * 4.0); return T(uv + float2(o, 0)); }

// ---- Retro / película
FX(grano) { UV float4 c = T(uv); float f = floor(t * 24.0); float g = (ns(uv * sz / 1.7 + f * 17.3) + ns(uv * sz / 1.1 + f * 31.7) - 1.0); float l = lum(c.rgb); c.rgb = clamp(c.rgb + g * 0.42 * k * (1.0 - 0.65 * abs(l * 2.0 - 1.0)) * c.a, 0.0, 1.0); return c; }
FX(pelicula) { UV float f = floor(t * 18.0); float2 u = uv + (float2(h1(f), h1(f + 5.0)) - 0.5) * 0.006 * k; float4 c = T(u); float3 q = c.rgb; q = scr(q, max(B(u).rgb - 0.55, 0.0) * float3(1.0, 0.45, 0.2) * 1.3 * k); q = mix(q, q * float3(1.08, 0.98, 0.8) + float3(0.05, 0.02, 0.0), k); q *= 1.0 + (h1(f + 9.0) - 0.5) * 0.14 * k; q += (ns(uv * sz / 1.6 + f * 13.0) - 0.5) * 0.2 * k; float2 v = uv - 0.5; q *= 1.0 - 1.1 * k * dot(v, v);
    float sx = h1(floor(t * 3.0)); q += ss(0.0012, 0.0, abs(uv.x - sx - 0.003 * sin(uv.y * 20.0))) * 0.35 * k * step(0.5, h1(f + 1.0)); float2 dp = float2(h1(f * 1.3), h1(f * 2.1)); q *= 1.0 - k * ss(0.008, 0.004, length((uv - dp) * float2(ar, 1))) * 0.9; return float4(clamp(q, 0.0, 1.0) * c.a, c.a); }
FX(cineviejo) { UV float f = floor(t * 16.0); float2 u = uv + float2(0, (h1(f) - 0.5) * 0.02 * k); float4 c = T(u); float l = lum(c.rgb); l = ss(0.05, 0.95, l); float3 q = mix(c.rgb, float3(l) * float3(1.0, 0.93, 0.8), min(1.0, k * 1.5)); q *= 1.0 + (h1(f + 2.0) - 0.5) * 0.3 * k; for (int i = 0; i < 3; i++) { float x = h1(floor(t * 5.0) + float(i) * 7.0); q *= 1.0 - 0.5 * k * ss(0.0015, 0.0, abs(uv.x - x)); } float2 v = uv - 0.5; q *= 1.0 - 1.8 * k * dot(v, v); q += (h2(uv * sz + f) - 0.5) * 0.16 * k; return float4(clamp(q, 0.0, 1.0) * c.a, c.a); }
FX(fuga) { UV float4 c = T(uv); float a = fbm(float2(uv.x * 1.4 - t * 0.35, uv.y * 0.9 + t * 0.12)); float e = ss(0.42, 1.0, a + 0.85 * abs(uv.x - 0.5 + 0.35 * sin(t * 0.7))); float3 l = mix(float3(1.0, 0.25, 0.05), float3(1.0, 0.75, 0.3), a) * e * 1.9 * k; c.rgb = scr(c.rgb, clamp(l, 0.0, 1.0)) * c.a; return c; }
FX(halacion) { UV float4 c = T(uv); float3 g = max(B(uv).rgb - 0.45, 0.0) * 1.9; c.rgb = scr(c.rgb, clamp(g * float3(1.0, 0.32, 0.12) * k * 1.3, 0.0, 1.0)); return c; }
FX(vineta) { UV float4 c = T(uv); float2 v = (uv - 0.5); c.rgb *= 1.0 - ss(0.15, 0.85, length(v) * 1.15) * k * 1.1; return c; }
FX(polvo) { UV float4 c = T(uv); float f = floor(t * 10.0); float q = 0.0; for (int i = 0; i < 14; i++) { float2 p = float2(h1(f + float(i) * 3.1), h1(f * 1.7 + float(i) * 5.3)); float r = 0.003 + 0.009 * h1(float(i) + f); float2 w = (uv - p) * float2(ar, 1); w += (ns(uv * 140.0 + float(i)) - 0.5) * 0.004; q += ss(r, r * 0.4, length(w)); } c.rgb = mix(c.rgb, float3(c.a), clamp(q, 0.0, 1.0) * k); return c; }

// ---- Lente
FX(ojopez) { UV float2 c = uv * 2.0 - 1.0; float r = length(c); float2 u = c * mix(1.0, (0.45 + 0.55 * r * r * 0.7), k); return T(u * 0.5 + 0.5); }
FX(cromatica) { UV float2 c = uv - 0.5; float o = 0.09 * k * dot(c, c) * 2.0; float4 m = T(uv); return float4(T(uv + c * o).r, m.g, T(uv - c * o).b, m.a); }
FX(espejo) { UV float2 u = uv; float x = 0.5 - abs(uv.x - 0.5); u.x = mix(uv.x, x, step(0.01, k)); return T(u); }
FX(espejo4) { UV return T(0.5 - abs(uv - 0.5)); }
FX(caleido) { UV float2 c = (uv - 0.5) * float2(ar, 1); float a = atan2(c.y, c.x) + t * 0.25, r = length(c); float n = 3.14159 / (3.0 + floor(k * 5.0)); a = abs(fmod(a + 62.8318, 2.0 * n) - n); float2 u = float2(cos(a), sin(a)) * r; return T(mir(u / float2(ar, 1) + 0.5)); }
FX(ondas) { UV return T(uv + float2(sin(uv.y * 18.0 + t * 4.0), cos(uv.x * 14.0 + t * 3.0)) * 0.018 * k); }
FX(gota) { UV float2 c = (uv - 0.5) * float2(ar, 1); float r = length(c); float w = sin(r * 45.0 - t * 9.0) * 0.022 * k * ss(0.8, 0.0, r); return T(uv + normalize(c + 1e-5) * w / float2(ar, 1)); }
FX(remolino) { UV float2 c = (uv - 0.5) * float2(ar, 1); float r = length(c); float a = 3.5 * k * ss(0.6, 0.0, r) * sin(t * 1.2); return T(rot(c, a) / float2(ar, 1) + 0.5); }
FX(cristal) { UV float2 g = floor(uv * float2(18.0 * ar + 6.0, 24)); float2 o = float2(h2(g), h2(g + 9.0)) - 0.5; return T(uv + o * 0.07 * k); }
FX(clones) { UV float4 r = 0; float w = 0; for (int i = -2; i <= 2; i++) { float a = i == 0 ? 1.0 : 0.55; r += T(uv + float2(float(i) * 0.2 * k, 0)) * a; w += a; } return r / w; }
FX(eco) { UV float4 r = T(uv); float2 c = uv - 0.5; for (int i = 1; i < 6; i++) { float q = float(i) * 0.09 * k; float4 e = T(c / (1.0 + q) + 0.5); r = max(r, e * (0.85 - 0.13 * float(i))); } return r; }

// ---- Pantalla partida
FX(rejilla) { UV float2 u = uv * 3.0; float2 f = fract(u); float2 i = floor(u); float z = 1.0 + 0.5 * h2(i); float4 c = T((f - 0.5) / z + 0.5); float e = step(0.02, min(min(f.x, 1.0 - f.x) * ar * 1.7, min(f.y, 1.0 - f.y))); return c * float4(float3(e), 1); }
FX(tres) { UV float2 u = float2(uv.x, fract(uv.y * 3.0) / 3.0 + 1.0 / 3.0); return T(u); }
FX(dos) { UV return T(float2(uv.x, fract(uv.y * 2.0) * 0.5 + 0.25)); }
FX(cuatro) { UV float2 f = fract(uv * 2.0); float4 c = T(f); float2 i = floor(uv * 2.0); float n = i.x + i.y * 2.0; float3 tn = n == 0.0 ? float3(1, 0.5, 0.7) : n == 1.0 ? float3(0.5, 1, 0.8) : n == 2.0 ? float3(1, 0.9, 0.4) : float3(0.5, 0.7, 1); c.rgb = mix(c.rgb, lum(c.rgb) * tn, k); return c; }
FX(cinta) { UV float2 u = uv; u.y = fract(uv.y + t * 0.35 * k); return T(u); }

// ---- Luz
FX(sueno) { UV float4 c = T(uv); float3 g = B(uv).rgb; float3 q = scr(c.rgb, g * 0.65 * k); q = mix(q, g, 0.22 * k); q = mix(float3(lum(q)), q, 1.0 + 0.2 * k); return float4(clamp(q, 0.0, 1.0), c.a); }
FX(neon) { UV float2 e = 1.6 / sz; float3 a = T(uv - float2(e.x, 0)).rgb, b2 = T(uv + float2(e.x, 0)).rgb, c1 = T(uv - float2(0, e.y)).rgb, d1 = T(uv + float2(0, e.y)).rgb; float g = length(a - b2) + length(c1 - d1); float4 c = T(uv); float3 n = hsv(fract(uv.x * 0.4 + uv.y * 0.5 + t * 0.15), 0.85, 1.0) * clamp(g * 2.6, 0.0, 1.0); c.rgb = mix(c.rgb, c.rgb * 0.22 + n, k) ; return c; }
FX(arcoiris) { UV float4 c = T(uv); float w = fract(uv.x * 0.7 + uv.y * 0.5 + 0.1 * sin(uv.y * 5.0 + t) - t * 0.12); c.rgb = scr(c.rgb, hsv(w, 0.8, 0.45) * k) * c.a; return c; }
FX(destello) { UV float4 c = T(uv); float q = exp(-fract(t * 1.0) * 5.0) * k; c.rgb = mix(scr(c.rgb, B(uv).rgb * q), float3(c.a), q * 0.75); return c; }
FX(disco) { UV float4 c = T(uv); float3 l = 0; for (int i = 0; i < 4; i++) { float f = float(i); float2 p = 0.5 + 0.45 * float2(sin(t * (0.9 + f * 0.3) + f * 2.0), cos(t * (0.7 + f * 0.2) + f)); l += hsv(f * 0.25 + t * 0.1, 0.9, 1.0) * ss(0.55, 0.0, length((uv - p) * float2(ar, 1))) * 0.7; } c.rgb = scr(c.rgb, clamp(l * k, 0.0, 1.0)) * c.a; return c; }
FX(calor) { UV float n = fbm(float2(uv.x * 9.0, uv.y * 14.0 + t * 2.2)); return T(uv + float2(n - 0.5, 0) * 0.045 * k); }
FX(rayos) { UV float4 c = T(uv); float3 r = 0; float2 p = uv, dl = (uv - float2(0.5, -0.05)) / 30.0 * 0.8; float w = 1.0; for (int i = 0; i < 30; i++) { p -= dl; r += max(B(p).rgb - 0.5, 0.0) * w; w *= 0.95; } c.rgb = scr(c.rgb, clamp(r * 0.13 * k * float3(1.0, 0.93, 0.8) * 1.6, 0.0, 1.0)) * c.a; return c; }

// ---- Estilo
FX(pixel) { UV float n = mix(220.0, 26.0, k); float2 g = float2(floor(n * ar), n); return T((floor(uv * g) + 0.5) / g); }
FX(semitono) { UV float n = mix(150.0, 55.0, k); float2 q = rot(uv * float2(ar, 1) * n, 0.5); float2 g = (floor(q) + 0.5); float2 w = rot(g, -0.5) / n / float2(ar, 1); float4 c = T(w); float r = sqrt(1.0 - lum(c.rgb)) * 0.72; float m = ss(r + 0.08, r - 0.08, length(fract(q) - 0.5)); float4 o = T(uv); o.rgb = mix(o.rgb, mix(float3(0.97, 0.95, 0.9), c.rgb * 0.55, m), min(1.0, k * 1.6)); return o; }
FX(poster) { UV float4 c = T(uv); float n = mix(12.0, 3.0, k); c.rgb = floor(c.rgb * n + 0.5) / n; return c; }
FX(boceto) { UV float4 c = T(uv); float l = lum(c.rgb), b2 = lum(B(uv).rgb); float q = clamp(l / max(b2, 0.02), 0.0, 1.0); q = pow(q, 3.0); q *= 0.94 + 0.06 * h2(floor(uv * sz * 0.7)); c.rgb = mix(c.rgb, float3(q) * float3(1.0, 0.99, 0.95), min(1.0, k * 1.5)); return c; }
FX(termica) { UV float4 c = T(uv); float l = lum(c.rgb); float3 h = l < 0.25 ? mix(float3(0.02, 0, 0.2), float3(0.35, 0, 0.65), l * 4.0) : l < 0.5 ? mix(float3(0.35, 0, 0.65), float3(0.95, 0.15, 0.25), l * 4.0 - 1.0) : l < 0.75 ? mix(float3(0.95, 0.15, 0.25), float3(1, 0.7, 0.05), l * 4.0 - 2.0) : mix(float3(1, 0.7, 0.05), float3(1, 1, 0.85), l * 4.0 - 3.0); c.rgb = mix(c.rgb, h, min(1.0, k * 1.5)); return c; }
FX(duotono) { UV float4 c = T(uv); float l = ss(0.05, 0.95, lum(c.rgb)); c.rgb = mix(c.rgb, mix(float3(0.16, 0.05, 0.42), float3(1.0, 0.62, 0.45), l), min(1.0, k * 1.5)); return c; }
FX(nocturna) { UV float4 c = T(uv); float l = pow(lum(c.rgb), 0.7); l += (h2(uv * sz * 0.5 + floor(t * 24.0)) - 0.5) * 0.25 * k; float2 v = uv - 0.5; float3 q = float3(0.15, 1.0, 0.3) * l * (1.0 - 1.4 * dot(v, v)) * (0.92 + 0.08 * sin(uv.y * 500.0)); c.rgb = mix(c.rgb, clamp(q, 0.0, 1.0), min(1.0, k * 1.5)); return c; }
FX(negativo) { UV float4 c = T(uv); c.rgb = mix(c.rgb, c.a - c.rgb, k); return c; }
FX(comic) { UV float4 c = T(uv); float2 e = 1.3 / sz; float g = 0; g += abs(lum(T(uv + float2(e.x, 0)).rgb) - lum(T(uv - float2(e.x, 0)).rgb)); g += abs(lum(T(uv + float2(0, e.y)).rgb) - lum(T(uv - float2(0, e.y)).rgb)); float3 q = floor(mix(c.rgb, B(uv).rgb, 0.35) * 5.0 + 0.5) / 5.0; q = mix(float3(lum(q)), q, 1.6); q *= 1.0 - ss(0.12, 0.3, g); c.rgb = mix(c.rgb, clamp(q, 0.0, 1.0), min(1.0, k * 1.5)); return c; }
FX(selectivo) { UV float4 c = T(uv); float3 h = rgb2hsv(c.rgb); float m = max(ss(0.07, 0.03, h.x), ss(0.92, 0.96, h.x)) * ss(0.25, 0.5, h.y); c.rgb = mix(c.rgb, mix(float3(lum(c.rgb)), c.rgb, m), min(1.0, k * 1.5)); return c; }
FX(ciclo) { UV float4 c = T(uv); float3 h = rgb2hsv(c.rgb); c.rgb = mix(c.rgb, hsv(fract(h.x + t * 0.35), h.y, h.z), k); return c; }

// ---- Transiciones: a = sale, b = entra, p = 0…1
#define TR(n) extern "C" float4 tr_##n(S a, S b, float2 sz, float p, D d)
#define TV float2 uv = uvOf(d, sz); float ar = sz.x / sz.y; (void)ar;
#define TA(u) at(a, (u), sz)
#define TB(u) at(b, (u), sz)
static float ez(float p) { return p < 0.5 ? 4.0 * p * p * p : 1.0 - pow(-2.0 * p + 2.0, 3.0) / 2.0; }
static float4 push(S a, S b, float2 sz, float2 uv, float2 dir, float p) { float2 u = uv + dir * p; float2 v = floor(u); return (v.x == 0.0 && v.y == 0.0) ? at(a, u, sz) : at(b, u - dir, sz); }
static float4 whip(S a, S b, float2 sz, float2 uv, float2 dir, float p) { float e = ez(p), v = sin(p * 3.14159) * 0.16; float4 r = 0; for (int i = 0; i < 18; i++) r += push(a, b, sz, uv, dir, clamp(e + (float(i) / 17.0 - 0.5) * v, 0.0, 1.0)); return r / 18.0; }

TR(fundido) { TV return mix(TA(uv), TB(uv), p); }
TR(negro) { TV float4 k = float4(0, 0, 0, 1); return p < 0.5 ? mix(TA(uv), k, ss(0.0, 1.0, p * 2.0)) : mix(k, TB(uv), ss(0.0, 1.0, p * 2.0 - 1.0)); }
TR(blanco) { TV float4 k = float4(1); return p < 0.5 ? mix(TA(uv), k, p * 2.0) : mix(k, TB(uv), p * 2.0 - 1.0); }
TR(flash) { TV float q = 1.0 - abs(p * 2.0 - 1.0); float4 c = p < 0.5 ? TA(uv) : TB(uv); c.rgb = clamp(c.rgb * (1.0 + 3.0 * q) + pow(q, 3.0) * 0.8, 0.0, 1.0); return c; }
TR(empujarizq) { TV return push(a, b, sz, uv, float2(1, 0), ez(p)); }
TR(empujarder) { TV return push(a, b, sz, uv, float2(-1, 0), ez(p)); }
TR(empujararriba) { TV return push(a, b, sz, uv, float2(0, 1), ez(p)); }
TR(empujarabajo) { TV return push(a, b, sz, uv, float2(0, -1), ez(p)); }
TR(latigoizq) { TV return whip(a, b, sz, uv, float2(1, 0), p); }
TR(latigoder) { TV return whip(a, b, sz, uv, float2(-1, 0), p); }
TR(latigoarriba) { TV return whip(a, b, sz, uv, float2(0, 1), p); }
TR(cubrir) { TV float e = ez(p); float x = uv.x + e - 1.0; float4 c = TA(uv + float2(e * 0.25, 0)); c.rgb *= 1.0 - 0.5 * e; return x >= 0.0 ? TB(float2(x, uv.y)) : c * float4(float3(1.0 - 0.4 * ss(-0.08, 0.0, x)), 1); }
TR(barrido) { TV float m = ss(-0.03, 0.03, ez(p) * 1.06 - 0.03 - uv.x); return mix(TA(uv), TB(uv), m); }
TR(diagonal) { TV float q = (uv.x + uv.y) * 0.5; float m = ss(-0.02, 0.02, ez(p) * 1.04 - 0.02 - q); return mix(TA(uv), TB(uv), m); }
TR(circulo) { TV float r = length((uv - 0.5) * float2(ar, 1)); float R = ez(p) * length(float2(ar, 1)) * 0.52; return mix(TB(uv), TA(uv), ss(R - 0.01, R + 0.01, r)); }
TR(cierre) { TV float r = length((uv - 0.5) * float2(ar, 1)); float R = (1.0 - ez(p)) * length(float2(ar, 1)) * 0.52; return mix(TA(uv), TB(uv), ss(R - 0.01, R + 0.01, r)); }
TR(corazon) { TV float2 q = (uv - 0.5) * float2(ar, 1) / max(0.001, ez(p) * 2.4); q.y = -q.y + 0.1; float h = pow(q.x * q.x + q.y * q.y - 0.09, 3.0) - q.x * q.x * q.y * q.y * q.y * 0.3; return p > 0.985 ? TB(uv) : (h < 0.0 ? TB(uv) : TA(uv)); }
TR(reloj) { TV float2 c = (uv - 0.5) * float2(ar, 1); float g = fract(atan2(c.x, -c.y) / 6.28318 + 1.0); return mix(TA(uv), TB(uv), ss(-0.01, 0.01, p * 1.02 - 0.01 - g)); }
TR(persianas) { TV float f = fract(uv.y * 9.0); return f < ez(p) ? TB(uv) : TA(uv); }
TR(puertas) { TV float e = ez(p) * 0.5; if (uv.x < 0.5 - e) return TA(uv + float2(e, 0)); if (uv.x > 0.5 + e) return TA(uv - float2(e, 0)); return TB((uv - 0.5) / (0.8 + 0.4 * e) + 0.5); }
TR(acercar) { TV float e = ez(p); float2 c = uv - 0.5; float4 r = 0; for (int i = 0; i < 16; i++) { float j = float(i) / 16.0 * 0.22 * sin(p * 3.14159); r += e < 0.5 ? TA(c / (1.0 + e * 3.0 + j) + 0.5) : TB(mir(c / (0.35 + 0.65 * (e * 2.0 - 1.0) + j * 0.4) + 0.5)); } return r / 16.0; }
TR(alejar) { TV float e = ez(p); float2 c = uv - 0.5; float4 r = 0; for (int i = 0; i < 16; i++) { float j = float(i) / 16.0 * 0.22 * sin(p * 3.14159); r += e < 0.5 ? TA(mir(c / (1.0 - e * 1.2 + j * 0.4) + 0.5)) : TB(c / (1.0 + (1.0 - e) * 3.0 + j) + 0.5); } return r / 16.0; }
TR(giro) { TV float e = ez(p); float an = e < 0.5 ? e * 3.2 : (e - 1.0) * 3.2; float2 c = (uv - 0.5) * float2(ar, 1); float4 r = 0; for (int i = 0; i < 16; i++) { float j = (float(i) / 15.0 - 0.5) * 0.5 * sin(p * 3.14159); float2 u = mir(rot(c, -(an + j)) / float2(ar, 1) + 0.5); r += e < 0.5 ? TA(u) : TB(u); } return r / 16.0; }
TR(desenfoque) { TV float q = sin(p * 3.14159) * 0.05; float4 x = 0, y = 0; for (int i = 0; i < 28; i++) { float f = float(i); float r = sqrt((f + 0.5) / 28.0) * q; float g = f * 2.39996; float2 o = float2(cos(g) / ar, sin(g)) * r; x += TA(uv + o); y += TB(uv + o); } return mix(x, y, ss(0.3, 0.7, p)) / 28.0; }
TR(glitch) { TV float f = floor(p * 14.0); float q = sin(p * 3.14159); float l = floor(uv.y * 16.0); float j = (h1(l + f * 7.0) - 0.5) * 0.5 * q * step(0.4, h1(l * 3.0 + f)); float2 u = float2(fract(uv.x + j + 1.0), uv.y); bool sb = h2(float2(l, f)) < p; float o = 0.03 * q; float4 c = sb ? TB(u) : TA(u); c.r = (sb ? TB(u + float2(o, 0)) : TA(u + float2(o, 0))).r; c.b = (sb ? TB(u - float2(o, 0)) : TA(u - float2(o, 0))).b; return c; }
TR(rgb) { TV float q = sin(p * 3.14159) * 0.12; float m = ss(0.35, 0.65, p); float4 g = mix(TA(uv), TB(uv), m); g.r = mix(TA(uv + float2(q, 0)), TB(uv + float2(q, 0)), m).r; g.b = mix(TA(uv - float2(q, 0)), TB(uv - float2(q, 0)), m).b; return g; }
TR(pixel) { TV float q = 1.0 - abs(p * 2.0 - 1.0); float n = mix(300.0, 12.0, pow(q, 0.5)); float2 g = float2(max(2.0, floor(n * ar)), n); float2 u = q < 0.02 ? uv : (floor(uv * g) + 0.5) / g; return p < 0.5 ? TA(u) : TB(u); }
TR(tinta) { TV float n = ss(0.2, 0.7, fbm(uv * float2(ar, 1) * 3.5 + 2.0) * 0.75 + 0.25 * length((uv - 0.5) * float2(ar, 1))); return mix(TA(uv), TB(uv), ss(-0.07, 0.07, p * 1.2 - 0.1 - n)); }
TR(quemado) { TV float n = fbm(uv * float2(ar, 1) * 4.0); float e = p * 1.25 - 0.12 - n; float4 c = mix(TA(uv), TB(uv), step(0.0, e)); float g = ss(0.09, 0.0, abs(e)); c.rgb = clamp(c.rgb * (1.0 - ss(0.12, 0.0, -e) * step(e, 0.0) * 0.8) + float3(1.0, 0.45, 0.08) * g * 1.3 * step(0.001, p) * step(p, 0.999), 0.0, 1.0); return c; }
TR(brillo) { TV float4 x = TA(uv), y = TB(uv); float l = 1.0 - lum(x.rgb); return mix(x, y, ss(-0.12, 0.12, p * 1.25 - 0.12 - l)); }
TR(ondas) { TV float2 c = (uv - 0.5) * float2(ar, 1); float r = length(c); float w = sin(r * 40.0 - p * 26.0) * 0.05 * sin(p * 3.14159); float2 u = uv + normalize(c + 1e-5) * w; return mix(TA(u), TB(u), ss(0.25, 0.75, p)); }
TR(temblor) { TV float q = sin(p * 3.14159); float f = floor(p * 16.0); float2 o = (float2(h1(f), h1(f + 4.0)) - 0.5) * 0.18 * q; float4 r = 0; for (int i = 0; i < 8; i++) { float2 u = mir(uv + o * (1.0 + float(i) * 0.07)); r += p < 0.5 ? TA(u) : TB(u); } return r / 8.0; }
TR(estirar) { TV float e = ez(p); float q = sin(p * 3.14159); float2 u = uv; u.x = 0.5 + (uv.x - 0.5) * (1.0 - 0.85 * q); float4 r = 0; for (int i = 0; i < 12; i++) { float2 v = u + float2((float(i) / 11.0 - 0.5) * 0.12 * q, 0); r += e < 0.5 ? TA(v) : TB(v); } return r / 12.0; }
TR(fuga) { TV float q = sin(p * 3.14159); float n = fbm(float2(uv.x * 1.5 - p * 2.0, uv.y)); float3 l = mix(float3(1, 0.3, 0.05), float3(1, 0.85, 0.5), n) * ss(0.15, 0.8, n + q * 0.45) * q * 1.7; float4 c = mix(TA(uv), TB(uv), ss(0.35, 0.65, p)); c.rgb = scr(c.rgb, clamp(l, 0.0, 1.0)); return c; }
TR(cubo) { TV float e = ez(p); float x = uv.x; float s0 = 1.0 - e; if (x < s0) { float q = x / max(s0, 1e-3); float z = 1.0 - 0.35 * e * q; return TA(float2(q, (uv.y - 0.5) / z + 0.5)) * float4(float3(1.0 - 0.6 * e * 0.8), 1) * step(abs(uv.y - 0.5), 0.5 * z); } float q = (x - s0) / max(e, 1e-3); float z = 1.0 - 0.35 * (1.0 - e) * (1.0 - q); return TB(float2(q, (uv.y - 0.5) / z + 0.5)) * float4(float3(0.4 + 0.6 * e), 1) * step(abs(uv.y - 0.5), 0.5 * z); }
TR(mosaico) { TV float2 g = floor(uv * float2(6, 10)); float n = h2(g) * 0.7; float e = ss(n, n + 0.3, p); float2 f = fract(uv * float2(6, 10)) - 0.5; return max(abs(f.x), abs(f.y)) < e * 0.5 + 0.001 ? TB(uv) : TA(uv); }
TR(caleido) { TV float q = sin(p * 3.14159); float2 c = (uv - 0.5) * float2(ar, 1); float g = atan2(c.y, c.x) + p * 3.0 * q, r = length(c); float n = 3.14159 / 6.0; float g2 = abs(fmod(g + 62.8318, 2.0 * n) - n); float2 u = mix(uv, mir(float2(cos(g2), sin(g2)) * r / float2(ar, 1) + 0.5), ss(0.0, 0.35, q)); return mix(TA(u), TB(u), ss(0.4, 0.6, p)); }

// ---- Color, máscara, croma, silueta
// p0: exposición, contraste, luces, sombras · p1: blancos, negros, saturación, viveza · p2: temperatura, tinte, desvanecer, viñeta · p3: nitidez, claridad, grano, tiempo
extern "C" float4 ajuste(S s, S b, float2 sz, float4 p0, float4 p1, float4 p2, float4 p3, D d) {
    float2 uv = uvOf(d, sz); float4 o = at(s, uv, sz); float al = max(o.a, 1e-4); float3 c = o.rgb / al;
    if (p3.x != 0.0) { float2 e = 1.0 / sz; float3 m = (at(s, uv + float2(e.x, 0), sz).rgb + at(s, uv - float2(e.x, 0), sz).rgb + at(s, uv + float2(0, e.y), sz).rgb + at(s, uv - float2(0, e.y), sz).rgb) * 0.25 / al; c += (c - m) * p3.x * 2.2; }
    if (p3.y != 0.0) { float3 m = at(b, uv, sz).rgb / al; float l = lum(c); c += (l - lum(m)) * p3.y * 0.9 * (1.0 - abs(l * 2.0 - 1.0) * 0.6); }
    c *= pow(2.0, p0.x * 1.6);
    c = mix(c, (c - 0.5) * (1.0 + p0.y) + 0.5, 1.0);
    float l = clamp(lum(c), 0.0, 1.0);
    c += p0.z * 0.38 * ss(0.45, 1.0, l) * (p0.z > 0.0 ? (1.0 - l * 0.5) : 1.0);
    c += p0.w * 0.34 * (1.0 - ss(0.0, 0.55, l)) * (p0.w < 0.0 ? 0.7 : 0.25 + l * 1.8);
    c += p1.x * 0.22 * l * l; c += p1.y * 0.2 * (1.0 - l) * (1.0 - l);
    c.r += p2.x * 0.13; c.b -= p2.x * 0.13; c.g -= p2.y * 0.09; c.r += p2.y * 0.04; c.b += p2.y * 0.04;
    l = lum(c); c = mix(float3(l), c, 1.0 + p1.z);
    float sa = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)); c = mix(float3(l), c, 1.0 + p1.w * (1.0 - clamp(sa, 0.0, 1.0)));
    c = mix(c, c * 0.82 + 0.14, p2.z);
    float2 v = uv - 0.5; c *= 1.0 - p2.w * ss(0.1, 0.8, length(v)) ;
    if (p3.z > 0.0) { float f = floor(p3.w * 24.0); c += (ns(uv * sz / 1.7 + f * 17.3) + ns(uv * sz / 1.1 + f * 31.7) - 1.0) * 0.36 * p3.z * (1.0 - 0.6 * abs(l * 2.0 - 1.0)); }
    return float4(clamp(c, 0.0, 1.0) * o.a, o.a);
}
extern "C" float4 croma(S s, float2 sz, float4 key, float4 p, D d) {
    float2 uv = uvOf(d, sz); float4 o = at(s, uv, sz); float3 c = o.rgb / max(o.a, 1e-4);
    float2 q = float2(dot(c, float3(-0.169, -0.331, 0.5)), dot(c, float3(0.5, -0.419, -0.081)));
    float2 g = float2(dot(key.rgb, float3(-0.169, -0.331, 0.5)), dot(key.rgb, float3(0.5, -0.419, -0.081)));
    float ds = length(q - g); float t0 = p.x * 0.45; float al = ss(t0, t0 + p.y * 0.4 + 0.004, ds);
    float2 gd = normalize(g + 1e-5); float sp = max(0.0, dot(q, gd)) * p.z * ss(t0 + 0.45, t0, ds);
    float l = lum(c); c = mix(c, float3(l), clamp(sp * 3.0, 0.0, 1.0));
    return float4(c, 1.0) * o.a * al;
}
// tipo: 0 línea, 1 espejo, 2 círculo, 3 rectángulo, 4 corazón, 5 estrella
static float shape(float2 uv, float2 sz, float type, float4 r, float4 q) {
    float ar = sz.x / sz.y; float2 c = (uv - 0.5 - r.xy) * float2(ar, 1); c = rot(c, -q.x); float2 h = max(r.zw * 0.5 * float2(ar, 1), 0.001); float f = max(q.y * 0.35, 0.0015); float dd;
    if (type < 0.5) dd = c.y;
    else if (type < 1.5) dd = abs(c.y) - h.y;
    else if (type < 2.5) dd = (length(c / h) - 1.0) * min(h.x, h.y);
    else if (type < 3.5) { float rr = q.z * min(h.x, h.y); float2 w = abs(c) - h + rr; dd = length(max(w, 0.0)) + min(max(w.x, w.y), 0.0) - rr; }
    else if (type < 4.5) { float2 w = c / h * 1.15; w.y = -w.y * 1.05 + 0.1; float x2 = w.x * w.x, y2 = w.y * w.y; float v = pow(x2 + y2 - 0.75, 3.0) - x2 * y2 * w.y; dd = (v < 0.0 ? -1.0 : 1.0) * pow(abs(v), 0.3333) * 0.35 * min(h.x, h.y); }
    else { float2 w = c / h; float g = atan2(w.x, -w.y), m = 6.28318 / 5.0; g = abs(fmod(g + 31.4159, m) - m * 0.5); float rad = length(w); float2 e = float2(sin(m * 0.5 - g), cos(m * 0.5 - g)) * rad; float2 p1 = float2(0, 1), p2 = float2(sin(m * 0.5), cos(m * 0.5)) * 0.42; float2 n = normalize(float2(p1.y - p2.y, p2.x - p1.x)); dd = dot(e - p1, n) * min(h.x, h.y); }
    float al = ss(f, -f, dd); return q.w > 0.5 ? 1.0 - al : al;
}
extern "C" float4 mascara(S s, float2 sz, float type, float4 r, float4 q, D d) { float2 uv = uvOf(d, sz); return at(s, uv, sz) * shape(uv, sz, type, r, q); }
extern "C" float4 silueta(S s, S m, float2 sz, float inv, D d) { float2 uv = uvOf(d, sz); float a = ss(0.18, 0.82, at(m, uv, sz).r); return at(s, uv, sz) * (inv > 0.5 ? 1.0 - a : a); }
extern "C" float4 contorno(S m, S g, float2 sz, float4 col, float4 p, D d) {
    float2 uv = uvOf(d, sz); float a = ss(0.18, 0.82, at(m, uv, sz).r); float w = p.x * 0.03; float ar = sz.x / sz.y; float mx = 0.0;
    if (p.y > 3.5) { float q = at(g, uv - float2(0.02, 0.03) * p.x, sz).r; return float4(0, 0, 0, 0.75) * q * (1.0 - a); }
    if (p.y > 2.5) { float q = clamp(at(g, uv, sz).r * 1.9, 0.0, 1.0); return float4(col.rgb, 1) * q * (1.0 - a); }
    for (int i = 0; i < 32; i++) { float an = float(i) * 0.19635; float2 o = float2(cos(an) / ar, sin(an)); float v = at(m, uv + o * w, sz).r; if (p.y > 1.5) { v = max(at(m, uv + o * w, sz).r * 1.0, 0.0); float iv = at(m, uv + o * w * 0.55, sz).r; mx = max(mx, max(v - iv * 0.0, 0.0)); } else mx = max(mx, max(v, at(m, uv + o * w * 0.5, sz).r)); }
    float e = ss(0.3, 0.7, mx);
    if (p.y > 1.5) { float in = 0.0; for (int i = 0; i < 24; i++) { float an = float(i) * 0.2618; in = max(in, at(m, uv + float2(cos(an) / ar, sin(an)) * w * 0.6, sz).r); } e *= 1.0 - ss(0.3, 0.7, in); }
    return float4(col.rgb, 1) * e * (1.0 - a);
}
extern "C" float4 opaco(coreimage::sample_t c, float k) { return c * k; }
