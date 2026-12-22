// Curvas de color, rueda global y reducción de ruido del panel «Ajustar».
#include "Comun.h"

/// Curva por cinco puntos (sombras … luces), suave y sin pasarse entre ellos. Con 0, ¼, ½, ¾, 1 no cambia nada
static float porCurva(float x0, float4 a, float e) {
    float y[5]; y[0] = a.x; y[1] = a.y; y[2] = a.z; y[3] = a.w; y[4] = e;
    float x = clamp(x0, 0.0, 1.0) * 4.0; int i = int(min(floor(x), 3.0)); float t = x - float(i);
    float d1 = y[i + 1] - y[i], d0 = d1, d2 = d1; if (i > 0) d0 = y[i] - y[i - 1]; if (i < 3) d2 = y[i + 2] - y[i + 1];
    float m0 = d0 * d1 <= 0.0 ? 0.0 : 2.0 * d0 * d1 / (d0 + d1), m1 = d1 * d2 <= 0.0 ? 0.0 : 2.0 * d1 * d2 / (d1 + d2);
    float t2 = t * t, t3 = t2 * t;
    return y[i] * (2.0 * t3 - 3.0 * t2 + 1.0) + m0 * (t3 - 2.0 * t2 + t) + y[i + 1] * (3.0 * t2 - 2.0 * t3) + m1 * (t3 - t2);
}
/// m, r, g, b: los cuatro primeros puntos de cada curva · e: el último de cada una · gl: tono e intensidad de la rueda global
extern "C" float4 curvas(S s, float2 sz, float4 m, float4 r, float4 g, float4 b, float4 e, float4 gl, D d) {
    float2 uv = uvOf(d, sz); float4 o = at(s, uv, sz); float al = max(o.a, 1e-4); float3 c = o.rgb / al;
    if (gl.y > 0.001) {
        float3 L = float3(0.2126, 0.7152, 0.0722); float l = dot(c, L);
        float3 x = c * (1.0 + (hsv(gl.x, 1.0, 1.0) - 1.0) * gl.y * 0.6); c = x * min(l / max(dot(x, L), 0.001), 3.0);
    }
    c = float3(porCurva(c.r, m, e.x), porCurva(c.g, m, e.x), porCurva(c.b, m, e.x));
    c = float3(porCurva(c.r, r, e.y), porCurva(c.g, g, e.z), porCurva(c.b, b, e.w));
    return float4(clamp(c, 0.0, 1.0) * o.a, o.a);
}

static float3 luzColor(float3 c) { return float3(dot(c, float3(0.299, 0.587, 0.114)), dot(c, float3(0.596, -0.274, -0.322)), dot(c, float3(0.211, -0.523, 0.312))); }
/// Reducción de ruido: promedia solo con los vecinos parecidos. El color se limpia más que la luz, que es donde está el detalle
extern "C" float4 limpia(S s, float2 sz, float k, D d) {
    float2 uv = uvOf(d, sz); float4 o = at(s, uv, sz); float al = max(o.a, 1e-4); float3 y = luzColor(o.rgb / al);
    float2 e = max(min(sz.x, sz.y) / 1080.0, 0.5) / sz; float sy = 0.022 + 0.045 * k, sc = 0.05 + 0.10 * k;
    // La comparación se hace con una luz ya suavizada: con el píxel suelto, el propio ruido decidía a qué se parece
    float G = y.x * 0.25;
    for (int i = 0; i < 8; i++) { float2 q = float2(i < 3 ? -1.0 : i < 5 ? 0.0 : 1.0, i == 0 || i == 3 || i == 5 ? -1.0 : i == 1 || i == 6 ? 0.0 : 1.0); G += lum(at(s, uv + q * e * 1.5, sz).rgb) / al * (q.x * q.y == 0.0 ? 0.125 : 0.0625); }
    float w0 = exp(-(y.x - G) * (y.x - G) / (2.0 * sy * sy)), Y = y.x * w0, wy = w0, wc = 1.0; float2 C = y.yz;
    for (int i = 0; i < 32; i++) {
        float an = float(i) * 2.39996, q = sqrt((float(i) + 0.5) / 32.0); float2 v = float2(cos(an), sin(an)) * q * e;
        float3 a = luzColor(at(s, uv + v * (2.0 + 5.0 * k), sz).rgb / al), b = luzColor(at(s, uv + v * (6.0 + 16.0 * k), sz).rgb / al);
        float da = a.x - G, db = b.x - G, w = exp(-da * da / (2.0 * sy * sy)), z = exp(-db * db / (2.0 * sc * sc));
        Y += a.x * w; wy += w; C += b.yz * z; wc += z;
    }
    Y = mix(y.x, Y / max(wy, 1e-4), min(1.0, k * 1.6)); C = mix(y.yz, C / wc, min(1.0, k * 3.0));
    float3 c = float3(Y + 0.956 * C.x + 0.621 * C.y, Y - 0.272 * C.x - 0.647 * C.y, Y - 1.106 * C.x + 1.703 * C.y);
    return float4(clamp(c, 0.0, 1.0) * o.a, o.a);
}
