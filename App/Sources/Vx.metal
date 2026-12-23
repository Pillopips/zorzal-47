// VX1000: la cámara MiniDV de los vídeos de skate (tres CCD de 1/3", 1995). Solo la cámara, sin ojo de pez.
// Medido en cintas en bruto: medios y luces cálidos, sombras granates, blancos reventados, color con 4 veces menos detalle en horizontal y realce más fuerte en vertical.
#include "Comun.h"

static float3 vxYIQ(float3 c) { return float3(dot(c, float3(0.299, 0.587, 0.114)), dot(c, float3(0.596, -0.274, -0.322)), dot(c, float3(0.211, -0.523, 0.312))); }
static float3 vxRGB(float3 c) { return float3(c.x + 0.956 * c.y + 0.621 * c.z, c.x - 0.272 * c.y - 0.647 * c.z, c.x - 1.106 * c.y + 1.703 * c.z); }
/// Primero deja de parecer un móvil y pasa a ser aquel sensor. b: la escena muy desenfocada
/// a: exposición, calidez, color, sol duro · neg: negros lavados
extern "C" float4 vx_ccd(S s, S b, float2 sz, float4 a, float neg, D d) {
    float2 uv = uvOf(d, sz); float4 o = at(s, uv, sz); float3 x = max(o.rgb, 0.0);
    // El móvil aplana luces y sombras por zonas: se deshace. Lo que daba el sol se quema y lo que está a la sombra se cierra
    float ba = mix(lum(at(b, uv, sz).rgb), lum(x), 0.55); x *= exp2(a.w * 2.6 * (min(ba, 0.80) - 0.42) + a.x * 1.1);
    float l = lum(x); x = mix(x, x * x * (3.0 - 2.0 * min(x, 1.0)), 0.24);
    // Tinta de cada familia: verdes a oro, azules a lavanda, rojos y pieles a melocotón
    // El gris azulado del móvil (asfalto, hormigón a la sombra) aquí no existe: solo el azul de verdad sigue azul
    float fr = max(x.b - x.r, 0.0), fq = min(fr, 0.09 * ss(0.0, 0.3, l)) * a.y * (1.0 - ss(0.16, 0.34, fr)); x += float3(0.55, 0.05, -0.75) * fq;
    float ve = max(x.g - max(x.r, x.b), 0.0), am = max(min(x.r, x.g) - x.b, 0.0), az = max(x.b - max(x.r, x.g), 0.0), ro = max(x.r - max(x.g, x.b), 0.0);
    x += (float3(1.15, 0.02, -0.12) * ve * (0.25 + 0.75 * ss(0.12, 0.50, l)) + mix(float3(0.10, -0.05, -0.04), float3(0.02, -0.07, 0.30), ss(0.45, 0.85, l)) * am + float3(0.30, 0.05, -0.04) * az + float3(0.05, -0.04, 0.02) * ro) * a.z;
    l = lum(x); x = max(mix(float3(l), x, 1.0 + 0.22 * a.z), 0.0);
    // Luces cálidas, sombras granate
    x *= mix(float3(1.0), float3(1.130, 0.962, 0.835), a.y * ss(0.06, 0.55, l));
    float os = 1.0 - clamp(l, 0.0, 1.0); x += float3(0.016, -0.010, 0.012) * a.y * ss(0.05, 0.30, l) * ss(0.75, 0.40, l); x += (float3(0.036, -0.014, 0.030) * (0.4 + 0.6 * a.y) + 0.03 * neg) * os * os * os * os;
    // Cada canal se corta en seco por su cuenta: del melocotón al amarillo y de ahí al blanco
    float3 k = max(x - 0.82, 0.0); x = min(x, 0.82) + 0.18 * (1.0 - exp(-k * 5.0)); float q = ss(1.10, 1.70, l); return float4(mix(x, float3(1.0), q) * o.a, o.a);
}
/// Lente tipo Century: el gran angular del móvil endereza las líneas; aquí se vuelve a proyectar como un ojo de pez de verdad (radio = ángulo),
/// con el círculo de la lente asomando en las esquinas, algo de color en el borde y menos nitidez hacia fuera
extern "C" float4 century(S s, float2 sz, float k, float esq, D d) {
    float2 uv = uvOf(d, sz), a = float2(sz.x / sz.y, 1.0), p = (uv - 0.5) * a; float D2 = 0.5 * length(a), R = length(p) / D2, an = mix(0.25, 1.13, k);
    float2 n = p / max(length(p), 1e-5); float r = tan(R * an) / tan(an) * D2, ca = 0.006 * k * R * R; float4 o = float4(0.0); float bo = 0.0035 * k * ss(0.55, 1.0, R);
    for (int i = 0; i < 6; i++) {
        float g = float(i) * 2.39996, q = sqrt((float(i) + 0.5) / 6.0) * bo; float2 e = float2(cos(g), sin(g)) * q;
        o += float4(at(s, (n * r * (1.0 + ca) + e) / a + 0.5, sz).r, at(s, (n * r + e) / a + 0.5, sz).g, at(s, (n * r * (1.0 - ca) + e) / a + 0.5, sz).ba);
    }
    o /= 6.0; float Rc = mix(1.07, 0.915, esq) + 0.2 * (1.0 - ss(0.0, 0.08, esq));
    o.rgb *= (1.0 - 0.45 * max(k, esq) * ss(0.62, 0.98, R)) * ss(Rc + 0.012, Rc - 0.045, R); o.rgb += float3(0.012, 0.008, 0.020) * o.a * ss(Rc - 0.03, Rc + 0.02, R);
    return o;
}
/// Dónde hay luz que satura el sensor. s llega desenfocada, así solo queda el corazón de cada foco
extern "C" float4 vx_luz(S s, float2 sz, float corte, D d) { float3 c = at(s, uvOf(d, sz), sz).rgb; return float4(float3(ss(corte, corte + 0.012, min(c.r, min(c.g, c.b)))), 1.0); }
/// La cinta. s: lo que da vx_ccd · b: fila de la estela · c: el original
/// g: definición, realce, sangrado, ruido · h: compresión, estela, entrelazado, intensidad
extern "C" float4 vx(S s, S b, S c, float2 sz, float t, float4 g, float4 h, D d) {
    float2 uv = uvOf(d, sz); float ar = sz.x / sz.y, f = floor(t * 30.0 + 0.001);
    // Líneas de tele. En vertical alguna más: el móvil se ve de más cerca
    float N = mix(340.0, 620.0, g.x) * mix(1.0, 1.35, ss(1.1, 0.56, ar)), M = N * ar; float2 e = float2(1.0 / M, 1.0 / N), p = uv * float2(M, N), q = floor(p) + 0.5;
    // Desentrelazado barato: cada campo tiene la mitad de líneas y las diagonales salen en escalera
    float fy = p.y * 0.5 - 0.5, fi = floor(fy), yb = (fi + ss(0.20, 0.80, fy - fi) + 0.5) * 2.0; float2 u = float2(uv.x, mix(p.y, yb, h.z) * e.y);
    #define V(X, Y) at(s, u + float2(X, Y) * e, sz).rgb
    float3 c0 = V(0.0, 0.0), a1 = V(-0.9, 0.0), b1 = V(0.9, 0.0), a2 = V(-1.9, 0.0), b2 = V(1.9, 0.0), up = V(0.0, -1.0), dn = V(0.0, 1.0);
    float y0 = lum(c0), yh = lum(a1) + lum(b1), yw = lum(a2) + lum(b2), yv = lum(up) + lum(dn), yf = lum(V(-3.2, 0.0)) + lum(V(3.2, 0.0)), yg = lum(V(0.0, -2.3)) + lum(V(0.0, 2.3));
    float Y = y0 * 0.30 + yh * 0.20 + yw * 0.05 + yv * 0.10;
    // Realce gordo de cámara doméstica: contorno oscuro junto a lo claro y claro junto a lo oscuro
    float dh = Y - (yf * 0.30 + yw * 0.20), dv = Y - (yg * 0.35 + yv * 0.15); Y += (clamp(dh * 0.85, -0.16, 0.13) + clamp(dv * 0.95, -0.17, 0.14)) * g.y;
    // Color 4:1:1: una muestra cada cuatro puntos, algo caído respecto a la luz
    float2 C = float2(0.0); float cw = 0.0, xc = (floor(q.x / 4.0) * 4.0 + 2.0 - q.x) * 0.6;
    for (int i = 0; i < 7; i++) { float x = float(i) - 3.0, w = exp(-x * x * 0.16); C += vxYIQ(V(xc + x * 2.4 * g.z, 1.2 * g.z)).yz * w; cw += w; }
    C /= cw;
    // Estela del CCD: el sol o una farola dejan una raya vertical lavanda de arriba abajo. Solo luces pequeñas y del todo reventadas
    // b: una sola fila con cuánta luz reventada hay en cada columna (vx_luz + media por columnas). La raya sale solo del centro del foco
    float est = 0.0;
    if (h.y > 0.01) {
        float m = at(b, float2(uv.x, 0.5), float2(sz.x, 1.0)).r, mx = m;
        for (int i = 1; i <= 8; i++) { float w = float(i) * 0.0065 / max(ar, 0.56); mx = max(mx, max(at(b, float2(uv.x + w, 0.5), float2(sz.x, 1.0)).r, at(b, float2(uv.x - w, 0.5), float2(sz.x, 1.0)).r)); }
        // Un cielo quemado no deja rayas: solo cuentan los focos sueltos, con los lados limpios
        float lj = 0.0; for (int i = 0; i < 4; i++) { float w = (0.075 + 0.03 * float(i)) / max(ar, 0.56); lj += at(b, float2(clamp(uv.x + w, 0.0, 1.0), 0.5), float2(sz.x, 1.0)).r + at(b, float2(clamp(uv.x - w, 0.0, 1.0), 0.5), float2(sz.x, 1.0)).r; }
        est = (1.0 - ss(0.15, 0.45, lj / 8.0 / max(mx, 0.0005))) * pow(m / max(mx, 0.0005), 90.0) * ss(0.006, 0.035, mx) * (1.0 - ss(0.10, 0.22, mx)) * h.y;
    }
    // Ruido de sensor: crece en la sombra. El de compresión vive en bloques de 8 y se pega a los bordes
    float osc = 1.0 - ss(0.05, 0.65, Y), n1 = h2(q + f * 1.37) + h2(q * 1.31 + f * 2.11 + 7.0) - 1.0, n2 = ns(float2(q.x * 0.33 + f * 17.0, q.y * 0.5 + f * 9.0)) - 0.5;
    Y += (n1 * 0.050 + n2 * 0.040) * g.w * (0.25 + 0.75 * osc) * (0.45 + 0.55 * ss(0.0, 0.14, Y));
    C += (float2(ns(q * 0.22 + f * 5.3), ns(q * 0.22 + f * 7.9 + 31.0)) - 0.5) * 0.080 * g.w * (0.15 + 0.85 * osc) * ss(-0.02, 0.16, Y);
    float2 bk = floor(q / 8.0), en = fract(q / 8.0) - 0.5; float filo = clamp((abs(dh) + abs(dv)) * 2.5, 0.0, 1.0), pa = h2(bk + f * 0.37);
    Y += (cos(en.x * 6.2832 * floor(2.0 + pa * 3.0)) * cos(en.y * 6.2832 * floor(1.0 + fract(pa * 7.0) * 3.0)) * 0.055 * filo + (pa - 0.5) * 0.026 * osc) * h.x;
    C += (float2(h2(bk + 3.0 + f * 0.11), h2(bk + 9.0 + f * 0.13)) - 0.5) * 0.036 * h.x * (0.3 + 0.7 * osc) * ss(-0.02, 0.16, Y);
    #undef V
    Y = Y * 0.955 + 0.045;
    float3 x = clamp(vxRGB(float3(Y, C)), 0.0, 1.0); x += float3(0.80, 0.74, 1.0) * est * 1.1 * (1.0 - x);
    float4 o = at(c, uv, sz); o.rgb = mix(o.rgb, x * o.a, h.w); return o;
}
