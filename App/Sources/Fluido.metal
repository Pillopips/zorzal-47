#include "Comun.h"

/// Lectura Catmull-Rom con cinco muestras: el fotograma inventado queda casi tan nítido como los de verdad
static float3 fina(S s, float2 uv, float2 sz) {
    float2 p = uv * sz - 0.5, f = fract(p), c = floor(p) + 0.5;
    float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f), w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f);
    float2 m = w1 + w2, a = (c - 1.0) / sz, b = (c + w2 / m) / sz, d = (c + 2.0) / sz;
    float4 r = float4(at(s, float2(b.x, a.y), sz).rgb, 1.0) * m.x * w0.y + float4(at(s, float2(a.x, b.y), sz).rgb, 1.0) * w0.x * m.y + float4(at(s, b, sz).rgb, 1.0) * m.x * m.y
             + float4(at(s, float2(d.x, b.y), sz).rgb, 1.0) * w3.x * m.y + float4(at(s, float2(b.x, d.y), sz).rgb, 1.0) * m.x * w3.y;
    return clamp(r.rgb / r.w, 0.0, 1.0);
}
/// Lo inventado sale algo más blando que lo grabado y al pasar de uno a otro parecía respirar: se le devuelve esa nitidez
static float3 viva(S s, float2 uv, float2 sz) {
    float2 o = 0.95 / sz; float3 b = (at(s, uv + o, sz).rgb + at(s, uv - o, sz).rgb + at(s, uv + float2(o.x, -o.y), sz).rgb + at(s, uv + float2(-o.x, o.y), sz).rgb) * 0.25, c = fina(s, uv, sz);
    return clamp(c + 0.35 * (c - b), 0.0, 1.0);
}
/// Fotograma intermedio entre a y b. f0 y f1: de dónde viene cada punto (en fracción del ancho y del alto) y, en z, cuánto manda a
extern "C" float4 fluido(S a, S b, S f0, S f1, float2 sz, float2 fz, D d) {
    float2 uv = uvOf(d, sz); float4 p = at(f0, uv, fz), q = at(f1, uv, fz); float k = 1.0 / (1.0 + exp(-14.0 * (clamp(p.z, 0.0, 1.0) - 0.5)));     // casi siempre manda uno solo: mezclar los dos ablandaba
    return float4(mix(viva(b, uv + q.xy, sz), viva(a, uv + p.xy, sz), k), 1.0);
}
