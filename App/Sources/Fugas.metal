// Fugas de luz: solo como transición. La luz entra, tapa el corte y se va. Se suma en luz lineal, como en una cámara que se abre.
#include "Comun.h"
#define TR3(n) extern "C" float4 tr_##n(S a, S b, float2 sz, float p, D d)

static float3 tinteFuga(float L, float h) {
    float3 c = hsv(fract(h + 1.0), 1.0, 1.0); c = mix(c * float3(1.0, 0.55, 0.45), c, ss(0.05, 0.6, L)); return pow(mix(c, float3(1.0, 0.77, 0.52), 0.75 * ss(0.35, 1.5, L)), float3(2.2)) * L;
}
static float4 conFuga(S a, S b, float2 sz, float2 uv, float m, float q, float3 luz) {
    float3 x = at(a, uv, sz).rgb, y = at(b, uv, sz).rgb, c = pow(max(mix(x, y, clamp(m, 0.0, 1.0)), 0.0), float3(2.2)) * (1.0 + 0.6 * q) + luz;
    // Cada color se satura por su cuenta, como las capas de la película: lo blanco sigue blanco y lo oscuro se tiñe
    float3 z = max(c - 0.5, 0.0); c = min(c, 0.5) + 0.5 * (1.0 - exp(-z * 2.0));
    return float4(pow(clamp(c, 0.0, 1.0), float3(0.4545455)), 1.0);
}
static float vivo(float p) { return 0.9 + 0.2 * h1(floor(p * 24.0) + 3.0); }

/// Focos que cruzan el encuadre y se juntan en el centro
TR3(fuga) {
    float2 uv = uvOf(d, sz), Q = (uv - 0.5) * sz / max(sz.x, sz.y); float q = sin(p * 3.14159), e = pow(q, 1.4); float3 l = float3(0.0);
    for (int i = 0; i < 3; i++) {
        float f = float(i), g = f * 2.2 + 0.6 + p * 1.1; float2 c = float2(cos(g), sin(g)) * mix(0.66, 0.24, e) * float2(0.75, 1.0) + float2((p - 0.5) * 0.35, 0.0), z = rot(Q - c, g + 0.7) / (float2(0.34, 0.16) * (0.65 + 1.15 * e));
        float n = ns(z * float2(1.4, 3.2) + f * 9.0 + p * 2.0), L = exp(-pow(dot(z, z), 0.8) * 1.2) * (0.45 + 0.9 * n) * (1.15 - 0.2 * f) * e * 2.0; l += tinteFuga(L, i == 0 ? 0.040 : i == 1 ? -0.02 : 0.065);
    }
    return conFuga(a, b, sz, uv, ss(0.40, 0.60, p), q, l * vivo(p));
}
/// Una franja de luz barre la imagen y detrás ya está el plano siguiente
TR3(fugafranja) {
    float2 uv = uvOf(d, sz), Q = rot((uv - 0.5) * float2(1.0, sz.y / sz.x * 0.5), 0.22); float e = p * p * (3.0 - 2.0 * p), x = Q.x - mix(-0.95, 0.95, e), q = sin(p * 3.14159), n = ns(float2(Q.y * 5.0, p * 3.0)), n2 = ns(float2(Q.y * 34.0, 2.0 + p));
    float L = (exp(-x * x / 0.0075) * 2.3 + exp(-x * x / 0.085) * 0.75) * (0.55 + 0.7 * n + 0.18 * n2) * ss(0.0, 0.18, q);
    return conFuga(a, b, sz, uv, ss(0.05, -0.05, x), q * 0.4, tinteFuga(L * 1.5, 0.05 + 0.10 * x) * vivo(p));
}
/// Un haz que entra por una esquina y gira
TR3(fugahaz) {
    float2 uv = uvOf(d, sz), Q = (uv - float2(-0.06, 1.05)) * sz / max(sz.x, sz.y); float e = p * p * (3.0 - 2.0 * p), q = sin(p * 3.14159), r = length(Q), g = atan2(-Q.y, Q.x), x = g - mix(2.05, -0.62, p * 0.55 + e * 0.45), n = ns(float2(g * 26.0, r * 2.0 - p * 2.0)), n2 = ns(float2(g * 7.0 + 3.0, p * 3.0));
    float L = (exp(-x * x / 0.028) * 2.0 + exp(-x * x / 0.24) * 0.8) * (0.45 + 0.35 * n + 0.6 * n2) * (1.25 - 0.55 * r) * ss(0.0, 0.2, q);
    return conFuga(a, b, sz, uv, ss(-0.07, 0.07, x), q * 0.4, tinteFuga(L * 1.6, 0.035 + 0.035 * r) * vivo(p));
}
/// La luz inunda la imagen desde un lado, la vela y se retira por el otro
TR3(fugavelo) {
    float2 uv = uvOf(d, sz); float q = sin(p * 3.14159), s = p < 0.5 ? uv.x : 1.0 - uv.x, n = fbm(uv * float2(1.6, 1.3) * float2(1.0, sz.y / sz.x * 0.6) + float2(p * 1.6, 3.0));
    float L = ss(1.05, -0.25, s + (0.5 - n) * 0.7 - (q * 1.9 - 0.95)) * (0.75 + 0.6 * n) * pow(q, 0.7) * 2.4; return conFuga(a, b, sz, uv, ss(0.47, 0.53, p), q * 0.7, tinteFuga(L * (1.0 + 1.6 * pow(q, 40.0)), 0.072 - 0.085 * s + 0.03 * n) * vivo(p));
}
/// El borde se enciende en rojo, se cierra sobre el centro y se vuelve a abrir
TR3(fugaborde) {
    float2 uv = uvOf(d, sz), h = 0.5 * sz / min(sz.x, sz.y), Q = (uv - 0.5) * 2.0 * h; float q = sin(p * 3.14159), r = -(length(max(abs(Q) - h + 0.35, 0.0)) - 0.35); r = min(r, min(h.x - abs(Q.x), h.y - abs(Q.y)) + 0.02);
    float n = ns(Q * 1.7 + float2(p * 2.4, 5.0)), n2 = ns(Q * 3.0 + p * 2.0), w = 0.03 + 0.42 * pow(q, 2.2), L = exp(-max(r, 0.0) / w) * (0.35 + 0.85 * n + 0.25 * n2) * pow(q, 0.8) * (1.4 + 2.2 * q + 2.0 * pow(q, 14.0));
    return conFuga(a, b, sz, uv, ss(0.47, 0.53, p), q * 0.5, tinteFuga(L, 0.012 + 0.05 * n2) * vivo(p));
}
