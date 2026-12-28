// VX1000: la cámara MiniDV de los vídeos de skate (tres CCD de 1/3", 1995). Es el prototipo de tools/vx1000/vx.py paso a paso.
// Se trabaja a unas 540 líneas en el lado corto, como la cinta, y al final se amplía: cuesta lo mismo en 720p que en 4K.
// vx_chico → vx_log → vx_cajah → vx_guia → vx_cajah → vx_cajav (luz de la escena por zonas) → vx_ccd → vx_campo → vx_tinta → vx_cinta → vx_sube
#include "Comun.h"

/// Encoge promediando. sz: tamaño de lo que entra · eo: del que sale
extern "C" float4 vx_chico(S s, float2 sz, float2 eo, D d) {
    float2 uv = uvOf(d, eo); float4 o = float4(0.0);
    for (int i = 0; i < 16; i++) o += at(s, uv + (float2(float(i % 4), float(i / 4)) - 1.5) * 0.25 / eo, sz);
    o /= 16.0; return float4(o.a > 0.002 ? o.rgb / o.a : float3(0.0), 1.0);
}
// Luz de la escena por zonas respetando los bordes (filtro guiado), en logaritmo y en pequeño. El +4 es para no perder precisión
static float vxLog(float3 c) { return log2(max(lum(pow(clamp(c, 0.0, 1.0), float3(2.2))), 0.00001)) + 4.0; }
extern "C" float4 vx_log(S s, float2 sz, float2 eo, D d) {
    float2 uv = uvOf(d, eo); float2 o = float2(0.0);
    for (int i = 0; i < 16; i++) { float l = vxLog(at(s, uv + (float2(float(i % 4), float(i / 4)) - 1.5) * 0.25 / eo, sz).rgb); o += float2(l, l * l); }
    return float4(o / 16.0, 0.0, 1.0);
}
// Media de una caja de 19,25 puntos. En el borde se refleja
static float2 vxCaja(S s, float2 uv, float2 paso, float2 sz) {
    float2 o = float2(0.0);
    for (int i = -10; i <= 10; i++) { float w = (i == -10 || i == 10) ? 0.125 : 1.0; o += at(s, mir(uv + float(i) * paso), sz).rg * w; }
    return o / 19.25;
}
extern "C" float4 vx_cajah(S s, float2 sz, D d) { return float4(vxCaja(s, uvOf(d, sz), float2(1.0 / sz.x, 0.0), sz), 0.0, 1.0); }
extern "C" float4 vx_cajav(S s, float2 sz, D d) { return float4(vxCaja(s, uvOf(d, sz), float2(0.0, 1.0 / sz.y), sz), 0.0, 1.0); }
extern "C" float4 vx_guia(S s, float2 sz, D d) { float2 m = vxCaja(s, uvOf(d, sz), float2(0.0, 1.0 / sz.y), sz); float v = max(m.y - m.x * m.x, 0.0), a = v / (v + 0.10); return float4(a, m.x * (1.0 - a), 0.0, 1.0); }

/// De la luz al sensor. g: la luz por zonas · a: luz normal del clip (0 a 1), exposición, noche, sol duro · b: calidez, color, quemado, negros lavados
extern "C" float4 vx_ccd(S s, S g, float2 sz, float2 gz, float4 a, float4 b, D d) {
    float2 uv = uvOf(d, sz); float3 c = clamp(at(s, uv, sz).rgb, 0.0, 1.0), x = pow(c, float3(2.2)); float n = a.z, Y = max(lum(x), 0.00001), lg = log2(Y); float2 k = at(g, uv, gz).rg; float B = k.x * (lg + 4.0) + k.y - 4.0;
    // 1. Deshacer el revelado del móvil: la luz de cada zona vuelve a separarse. El cielo azul baja
    float cielo = ss(0.02, 0.30, (x.b - x.r) / (x.r + x.g + x.b + 0.0001)) * (1.0 - ss(0.25, 0.60, uv.y)) * ss(0.05, 0.12, Y);
    float e = (B - 2.2 * log2(max(a.x, 0.05))) * (0.42 - 0.10 * n) * a.w - (lg - B) * 0.12 + 0.02 * (1.0 - n) - 1.10 * n + a.y;
    e = clamp(e - cielo * mix(0.55, 0.45, n), -6.0, 2.2) + n * ss(0.62, 0.93, max(c.r, max(c.g, c.b))) * 0.25; x *= exp2(e);
    // 2. Balance fijo de cámara: la luz de tarde y las farolas a ámbar, el cielo a lavanda, la piel sujeta
    float q = b.x * (1.0 + 0.5 * n); x *= float3(1.0 + 0.080 * q + 0.035 * n, 1.0 - 0.022 * q, 1.0 - 0.120 * q - 0.07 * n); float y = lum(x);
    float ro = ss(0.12, 0.55, (x.r - x.b) / (y * 2.0 + 0.001)), ve = ss(0.10, 0.45, (x.g - max(x.r, x.b) * 0.92) / (y + 0.001));
    float sat = (1.50 - 0.32 * n) * (1.0 - 0.35 * ss(0.45, 1.1, y)); sat = 1.0 + (sat - 1.0) * (1.0 - 0.88 * ro * (1.0 - n)) * (1.0 - 0.85 * ve); x = y + (x - y) * sat * b.y;
    y = lum(x); float az = max((x.b - y) / (y + 0.0001), 0.0), noc = 1.0 - clamp(cielo * 2.2, 0.0, 1.0); x.b -= y * az * 0.72 * (1.0 - ss(0.35, 0.95, az)) * noc;
    float ci = cielo * (1.0 - 0.35 * n); y = lum(x); x = mix(x, y * mix(float3(1.0), float3(0.55 - 0.02 * n, 0.97 - 0.02 * n, 2.25 + 0.05 * n), min(b.y, 1.2)), ci);
    // Verdes a oliva, rojos hondos y grises a cálido
    y = lum(x); float vd = ss(0.06, 0.40, (x.g - max(x.r, x.b)) / (y + 0.001)) * (1.0 - clamp(cielo * 2.0, 0.0, 1.0)); x.r += vd * (x.g - x.r) * 0.52; x.g *= 1.0 - 0.13 * vd; x.b *= 1.0 - 0.18 * vd;
    float rj = ss(0.25, 1.1, (x.r - max(x.g, x.b)) / (y + 0.001)); x *= 1.0 - 0.20 * rj; x.b *= 1.0 - 0.25 * rj;
    y = lum(x); float gr = (1.0 - ss(0.10, 0.75, (max(x.r, max(x.g, x.b)) - min(x.r, min(x.g, x.b))) / (y + 0.001))) * noc; x *= 1.0 + gr * float3(0.045, 0.012, -0.17) * b.x;
    // 3. Tres CCD: cada canal se recorta por su lado, con un codo corto. Sin halo. Quemado: 0,5 es lo medido
    float co = mix(0.50, 0.62, min(b.z * 2.0, 1.0)), f = mix(0.72, 1.28, b.z); x = max(x, 0.0) * (1.0 + 0.036 * (1.0 - n));
    x = min(x, co) + (1.0 - co) * (1.0 - exp(-max(x - co, 0.0) / (1.0 - co) * 1.15 * f));
    x = pow(clamp(x * 1.04, 0.0, 1.0), float3(0.4545455 * (1.17 - 0.12 * n))); x = clamp(x + (x - 0.45) * x * (1.0 - x) * (0.55 - 0.25 * n), 0.0, 1.0);
    float pie = mix(0.095, 0.030, n) * 2.0 * b.w; return float4(x * (0.985 - pie) + pie, 1.0);
}
/// Rojo y azul corridos menos de una línea respecto al verde (fil), y de cada dos líneas una sale casi copiada de la vecina (esc): diagonales en escalera
static float3 vxFila(S s, float2 p, float2 sz, float f) { return float3(at(s, (p + float2(0.190, -0.95) * f) / sz, sz).r, at(s, p / sz, sz).g, at(s, (p + float2(-0.2375, 0.4275) * f) / sz, sz).b); }
extern "C" float4 vx_campo(S s, float2 sz, float fil, float esc, D d) {
    float2 p = uvOf(d, sz) * sz; float r = floor(p.y), im = r - 2.0 * floor(r * 0.5); float3 c = vxFila(s, p, sz, fil);
    if (im > 0.5 && esc > 0.01) { float k = min(0.5 + 0.36 * esc, 1.0); float3 u = vxFila(s, p - float2(0.0, 1.0), sz, fil), v = vxFila(s, p + float2(0.0, 1.0), sz, fil); c = mix(c, u * k + v * (1.0 - k), ss(0.0, 0.35, esc)); }
    return float4(c, 1.0);
}
/// Primera mitad de la cinta, a lo ancho: luz fina, luz ancha (para el realce) y color con cuatro veces menos detalle, algo corrido
extern "C" float4 vx_tinta(S s, float2 sz, float sang, D d) {
    float2 uv = uvOf(d, sz); float fina = 0.0, ancha = 0.0, wa = 0.0, wb = 0.0, wc = 0.0; float2 C = float2(0.0);
    for (int i = -8; i <= 8; i++) { float x = float(i), l = lum(at(s, uv + float2(x / sz.x, 0.0), sz).rgb), a = exp(-x * x * 1.3007), b = exp(-x * x * 0.1527); fina += l * a; wa += a; ancha += l * b; wb += b; }
    for (int i = -4; i <= 4; i++) { float x = float(i) * 1.7, w = exp(-x * x * 0.0868); float3 c = at(s, uv + float2((x * sang - 1.0) / sz.x, 0.0), sz).rgb; float l = lum(c); C += float2(c.b - l, c.r - l) * w; wc += w; }
    return float4(fina / wa, ancha / wb, C / wc + 0.5);
}
// Ruido de campana de Gauss: dos valores por punto, sin que se repita el dibujo
static float2 vxRuido(float2 p, float f) {
    float3 q = fract(float3(p.x, p.y, p.x) * float3(0.1031, 0.1030, 0.0973) + f * float3(0.7548, 0.5698, 0.3217)); q += dot(q, q.yzx + 33.33); float2 u = fract((q.xx + q.yz) * q.zy);
    return sqrt(-2.0 * log(max(u.x, 0.00002))) * float2(cos(6.28318 * u.y), sin(6.28318 * u.y));
}
/// Segunda mitad, a lo alto: realce con corte, color y ruido. a: realce, ruido, noche
extern "C" float4 vx_cinta(S s, float2 sz, float t, float4 a, D d) {
    float2 uv = uvOf(d, sz), p = floor(uv * sz); float f = fmod(floor(t * 30.0 + 0.001), 997.0), n = a.z, ancha = 0.0, w = 0.0;
    for (int i = -4; i <= 4; i++) { float x = float(i), g = exp(-x * x * 0.2809); ancha += at(s, uv + float2(0.0, x / sz.y), sz).g * g; w += g; }
    float Y = at(s, uv, sz).r, e = Y - ancha / w; e = sign(e) * max(abs(e) - 0.010, 0.0); Y += clamp(e * 1.15 * a.x, -0.11 * max(a.x, 1.0), 0.06 * max(a.x, 1.0));
    float2 C = (at(s, uv - float2(0.0, 1.0 / sz.y), sz).ba * 0.855 + (at(s, uv, sz).ba + at(s, uv - float2(0.0, 2.0 / sz.y), sz).ba) * 0.0725) - 0.5;
    // El de la luz va por puntos y el del color en manchas de cuatro por dos
    float z = vxRuido(p, f).x * 0.787 + (vxRuido(p + float2(1.0, 0.0), f).x + vxRuido(p - float2(1.0, 0.0), f).x + vxRuido(p + float2(0.0, 1.0), f).x + vxRuido(p - float2(0.0, 1.0), f).x) * 0.135;
    Y += z * 1.15 * (0.013 + 0.004 * n) * a.y * (1.2 - Y) * (1.0 - 0.5 * n * (1.0 - ss(0.05, 0.22, Y)));
    float2 q = (p + 0.5) / float2(4.0, 2.0) - 0.5, i = floor(q), u = q - i; i += 1211.0;
    float2 zc = mix(mix(vxRuido(i, f), vxRuido(i + float2(1.0, 0.0), f), u.x), mix(vxRuido(i + float2(0.0, 1.0), f), vxRuido(i + float2(1.0, 1.0), f), u.x), u.y);
    C += zc * (0.011 + 0.004 * n) * a.y * (1.1 - Y) * (1.0 - 0.6 * n * (1.0 - ss(0.05, 0.25, Y)));
    float r = Y + C.y, b = Y + C.x; return float4(clamp(float3(r, (Y - 0.299 * r - 0.114 * b) / 0.587, b), 0.0, 1.0), 1.0);
}
/// Vuelve al tamaño del vídeo (cúbica, en nueve lecturas) y mezcla con el original. c: el original · b: fila de la estela · g: intensidad y estela
extern "C" float4 vx_sube(S s, S c, S b, float2 sz, float2 eo, float4 g, D d) {
    float2 uv = uvOf(d, eo), p = uv * sz - 0.5, i = floor(p), f = p - i, h = 1.0 - f;
    float2 w0 = -0.75 * f * h * h, w3 = -0.75 * h * f * f, w2 = ((-1.25 * f + 1.5) * f + 0.75) * f, w1 = 1.0 - w0 - w2 - w3, wm = w1 + w2;
    float2 p0 = (i - 0.5) / sz, p1 = (i + 0.5 + w2 / wm) / sz, p3 = (i + 2.5) / sz;
    #define V(X, Y) at(s, float2(X, Y), sz).rgb
    float3 x = (V(p0.x, p0.y) * w0.x + V(p1.x, p0.y) * wm.x + V(p3.x, p0.y) * w3.x) * w0.y + (V(p0.x, p1.y) * w0.x + V(p1.x, p1.y) * wm.x + V(p3.x, p1.y) * w3.x) * wm.y + (V(p0.x, p3.y) * w0.x + V(p1.x, p3.y) * wm.x + V(p3.x, p3.y) * w3.x) * w3.y;
    #undef V
    x = clamp(x, 0.0, 1.0);
    // Estela del CCD, solo si se pide: una farola deja una raya vertical lavanda. Solo luces pequeñas y del todo reventadas
    if (g.y > 0.01) {
        float ar = max(eo.x / eo.y, 0.56), m = at(b, float2(uv.x, 0.5), float2(eo.x, 1.0)).r, mx = m, lj = 0.0;
        for (int j = 1; j <= 8; j++) { float w = float(j) * 0.0065 / ar; mx = max(mx, max(at(b, float2(uv.x + w, 0.5), float2(eo.x, 1.0)).r, at(b, float2(uv.x - w, 0.5), float2(eo.x, 1.0)).r)); }
        for (int j = 0; j < 4; j++) { float w = (0.075 + 0.03 * float(j)) / ar; lj += at(b, float2(clamp(uv.x + w, 0.0, 1.0), 0.5), float2(eo.x, 1.0)).r + at(b, float2(clamp(uv.x - w, 0.0, 1.0), 0.5), float2(eo.x, 1.0)).r; }
        x += float3(0.80, 0.74, 1.0) * 1.1 * (1.0 - x) * (1.0 - ss(0.15, 0.45, lj / 8.0 / max(mx, 0.0005))) * pow(m / max(mx, 0.0005), 90.0) * ss(0.006, 0.035, mx) * (1.0 - ss(0.10, 0.22, mx)) * g.y;
    }
    float4 o = at(c, uv, eo); o.rgb = mix(o.rgb, x * o.a, g.x); return o;
}
/// Lente tipo Century: el gran angular del móvil endereza las líneas; aquí se vuelve a proyectar como un ojo de pez de verdad (radio = ángulo),
/// con el círculo de la lente asomando en las esquinas, algo de color en el borde y menos nitidez hacia fuera
extern "C" float4 century(S s, float2 sz, float k, float esq, D d) {
    float2 uv = uvOf(d, sz), a = float2(sz.x / sz.y, 1.0), p = (uv - 0.5) * a; float D2 = 0.5 * length(a), R = length(p) / D2, an = mix(0.25, 1.13, k);
    float2 n = p / max(length(p), 1e-5); float r = tan(R * an) / tan(an) * D2, ca = 0.011 * k * R * R * R; float4 o = float4(0.0); float bo = 0.0060 * k * ss(0.55, 1.0, R);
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
