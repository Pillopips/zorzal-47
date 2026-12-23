// VX1000: la cámara MiniDV de los vídeos de skate (tres CCD de 1/3", 1995). Solo la cámara, sin ojo de pez.
// Medido en cintas en bruto: medios y luces cálidos, sombras granates, blancos reventados, color con 4 veces menos detalle en horizontal y realce más fuerte en vertical.
#include "Comun.h"

static float3 vxYIQ(float3 c) { return float3(dot(c, float3(0.299, 0.587, 0.114)), dot(c, float3(0.596, -0.274, -0.322)), dot(c, float3(0.211, -0.523, 0.312))); }
static float3 vxRGB(float3 c) { return float3(c.x + 0.956 * c.y + 0.621 * c.z, c.x - 0.272 * c.y - 0.647 * c.z, c.x - 1.106 * c.y + 1.703 * c.z); }
/// Sensor y proceso de la cámara: exposición generosa, blancos de exterior y colores Sony. e: exposición, w: calidez, c: color
static float3 vxCcd(float3 x, float e, float w, float c) {
    x = max(x, 0.0);
    // Tinta de cada familia: los verdes tiran a dorado, los azules a lavanda y los rojos se cierran
    float ve = max(x.g - max(x.r, x.b), 0.0), az = max(x.b - max(x.r, x.g), 0.0), ro = max(x.r - max(x.g, x.b), 0.0);
    x += (float3(0.46, -0.10, -0.04) * ve + float3(0.24, 0.05, -0.16) * az + float3(0.02, -0.05, 0.0) * ro) * c;
    float l = lum(x); x = mix(float3(l), x, 1.0 + 0.16 * c);
    // Contraste de vídeo doméstico y ganancia; cada canal se corta por su cuenta, por eso los blancos pasan antes por el amarillo
    x = max(x, 0.0) * exp2(e * 0.9); x = mix(x, x * x * (3.0 - 2.0 * min(x, 1.0)), 0.30);
    l = clamp(lum(x), 0.0, 1.0); float os = 1.0 - l;
    x *= mix(float3(1.0), float3(1.125, 0.970, 0.860), w * ss(0.05, 0.40, l));
    x += float3(0.030, -0.016, 0.022) * os * os * os * (0.4 + 0.6 * w);
    float3 k = max(x - 0.90, 0.0); return min(x, 0.90) + 0.10 * (1.0 - exp(-k * 14.0));
}
/// a: intensidad, exposición, calidez, color · g: definición, realce, sangrado, ruido · h: compresión, estela, entrelazado, negros
extern "C" float4 vx(S s, S b, float2 sz, float t, float4 a, float4 g, float4 h, D d) {
    float2 uv = uvOf(d, sz); float ar = sz.x / sz.y, f = floor(t * 30.0 + 0.001);
    // En vertical se reparten más líneas: el vídeo del móvil se ve más de cerca que una tele
    float N = mix(480.0, 720.0, ss(1.1, 0.56, ar)) * mix(0.8, 1.2, g.x), M = N * ar * 1.125; float2 e = float2(1.0 / M, 1.0 / N), p = uv * float2(M, N), q = floor(p) + 0.5;
    float2 u = mix(uv, q * e, float2(0.35, 0.55)); float ly = q.y;
    u.x += (fmod(ly, 2.0) - 0.5) * h.z * 0.35 * e.x;
    #define VX(o) vxCcd(at(s, u + (o) * e, sz).rgb, a.y, a.z, a.w)
    // Luz: algo menos fina en horizontal que en vertical
    float3 c0 = VX(float2(0.0)), l1 = VX(float2(-1.0, 0.0)), r1 = VX(float2(1.0, 0.0)), up = VX(float2(0.0, -1.5)), dn = VX(float2(0.0, 1.5)), l2 = VX(float2(-2.2, 0.0)), r2 = VX(float2(2.2, 0.0));
    float y0 = lum(c0), yl = lum(l1), yr = lum(r1), yu = lum(up), yd = lum(dn), yl2 = lum(l2), yr2 = lum(r2);
    float Y = y0 * 0.42 + (yl + yr) * 0.19 + (yl2 + yr2) * 0.05 + (yu + yd) * 0.05;
    // Realce de la cámara: filo claro alrededor de lo oscuro, más marcado en vertical, con tope
    float dh = y0 - (yl2 + yr2) * 0.5, dv = y0 - (yu + yd) * 0.5; Y += (clamp(dh * 0.45, -0.12, 0.10) + clamp(dv * 0.62, -0.16, 0.14)) * g.y;
    // Color 4:1:1: una muestra cada cuatro puntos, media línea por encima de la luz
    float2 C = float2(0.0); float cw = 0.0, xc = (floor(q.x / 4.0) * 4.0 + 2.0 - q.x) * 0.6;
    for (int i = 0; i < 7; i++) { float x = float(i) - 3.0, w = exp(-x * x * 0.16); C += vxYIQ(VX(float2(xc + x * 1.7 * g.z * 1.6, 0.8 * g.z))).yz * w; cw += w; }
    C /= cw;
    // Estela del CCD: una luz muy fuerte deja una columna clara
    if (h.y > 0.01) { float m = 0.0; for (int i = 0; i < 12; i++) m += ss(0.90, 1.0, lum(at(b, float2(uv.x, (float(i) + 0.5) / 12.0), sz).rgb)); m /= 12.0; Y += m * (1.0 - ss(0.12, 0.45, m)) * h.y * 0.9 * (1.0 - Y); }
    // Ruido de sensor: crece en la sombra. El de compresión vive en bloques de 8 y se pega a los bordes
    float osc = 1.0 - ss(0.05, 0.65, Y), n1 = h2(q + f * 1.37) + h2(q * 1.31 + f * 2.11 + 7.0) - 1.0, n2 = ns(float2(q.x * 0.33 + f * 17.0, q.y * 0.5 + f * 9.0)) - 0.5;
    Y += (n1 * 0.050 + n2 * 0.035) * g.w * (0.22 + 0.78 * osc) * (0.45 + 0.55 * ss(0.0, 0.14, Y));
    C += (float2(ns(q * 0.22 + f * 5.3), ns(q * 0.22 + f * 7.9 + 31.0)) - 0.5) * 0.055 * g.w * (0.15 + 0.85 * osc) * ss(-0.02, 0.16, Y);
    float2 bk = floor(q / 8.0), en = fract(q / 8.0) - 0.5; float filo = clamp((abs(dh) + abs(dv)) * 3.0, 0.0, 1.0), pa = h2(bk + f * 0.37);
    Y += (cos(en.x * 6.2832 * floor(2.0 + pa * 3.0)) * cos(en.y * 6.2832 * floor(1.0 + fract(pa * 7.0) * 3.0)) * 0.030 * filo + (pa - 0.5) * 0.022 * osc) * h.x;
    C += (float2(h2(bk + 3.0 + f * 0.11), h2(bk + 9.0 + f * 0.13)) - 0.5) * 0.024 * h.x * (0.3 + 0.7 * osc) * ss(-0.02, 0.16, Y);
    #undef VX
    // Salida de vídeo: el negro nunca es cero y el blanco se corta en seco
    Y = Y * (0.945 - 0.05 * h.w) + 0.052 + 0.04 * h.w;
    float3 x = clamp(vxRGB(float3(Y, C)), 0.0, 0.992);
    float4 o = at(s, uv, sz); o.rgb = mix(o.rgb, x * o.a, a.x); return o;
}
