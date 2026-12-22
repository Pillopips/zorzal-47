// Película y cinta. Cada paso imita algo físico: el orden importa.
// a, g, h: tres grupos de cuatro controles (ver Catalog.swift).
#include "Comun.h"

static float3 h3(float2 p, float s) {
    float3 q = fract(float3(p.x, p.y, p.x) * float3(0.1031, 0.1030, 0.0973) + s * 0.0713);
    q += dot(q, q.yxz + 33.33);
    return fract((q.xxy + q.yzz) * q.zyx);
}
/// Cristales sueltos: manchas en posiciones irregulares, claras y oscuras. No es una textura, no se repite nunca.
static float cristales(float2 p, float s) {
    float2 i = floor(p), f = p - i; float r = 0.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        float2 o = float2(float(x), float(y)); float3 q = h3(i + o, s);
        float2 e = o + q.xy - f; float w = max(0.0, 1.0 - dot(e, e) * 0.85);
        r += (q.z * 2.0 - 1.0) * w * w * w;
    }
    return r;
}
static float emulsion(float2 px, float tam, float rug, float s) {
    float fino = cristales(px / tam, s), grueso = cristales(px / (tam * 2.6) + 31.7, s + 5.0);
    return fino * (1.25 - 0.35 * rug) + grueso * rug * 0.95;
}
/// a: cantidad, tamaño (px a 1080), rugosidad, color · g: sombras, medios, luces, integración · h.x: fotogramas/s del grano
static float3 granular(float3 c, float2 px, float t, float4 a, float4 g, float fps) {
    float f = floor(t * fps + 0.001), s = fmod(f * 7.13, 211.0);
    float l = clamp(lum(c), 0.0, 1.0);
    float n0 = emulsion(px, a.y, a.z, s);
    float3 n = float3(n0);
    if (a.w > 0.01) n = mix(n, float3(emulsion(px + 11.3, a.y, a.z, s + 23.0), emulsion(px + 47.9, a.y * 0.92, a.z, s + 41.0), emulsion(px + 83.1, a.y * 1.22, a.z, s + 67.0) * 1.15), a.w);
    // Reparto por tonos: el negro profundo y el blanco puro apenas llevan grano
    float ws = 1.0 - ss(0.12, 0.42, l), wh = ss(0.58, 0.88, l), wm = 1.0 - ws - wh;
    float w = (ws * g.x + wm * g.y + wh * g.z) * ss(-0.03, 0.1, l) * (1.0 - 0.55 * ss(0.85, 1.0, l));
    // En densidad: multiplica, no se suma, así los negros no se levantan
    float3 d = n * a.x * w * 0.34;
    return c * exp2(d * (1.35 - l * 0.55)) + d * 0.05 * (1.0 - l);
}
extern "C" float4 grano_pro(S s, S b, float2 sz, float t, float4 a, float4 g, float4 h, D d) {
    float2 uv = uvOf(d, sz); float k = 1080.0 / min(sz.x, sz.y); float2 px = uv * sz * k;
    // La imagen se construye con el grano: el detalle fino baila con él
    float f = fmod(floor(t * h.x + 0.001) * 7.13, 211.0);
    float2 j = float2(cristales(px / (a.y * 1.3), f + 90.0), cristales(px / (a.y * 1.3), f + 120.0)) * a.y * g.w * 0.75 / k / sz;
    float4 o = at(s, uv + j, sz); float al = max(o.a, 1e-4);
    float3 c = granular(o.rgb / al, px, t, float4(a.x * 1.5, a.y, a.z, a.w), g, h.x);
    return float4(clamp(c, 0.0, 1.0) * o.a, o.a);
}

/// Respuesta de color de cada tipo de película. 0 neutra, 1 luz día, 2 tungsteno, 3 diapositiva, 4 desvaída, 5 blanco y negro
static float3 pelicula(float3 c, float tipo) {
    float l = lum(c); float3 x;
    if (tipo < 0.5) return c;
    if (tipo < 1.5) { x = mix(float3(l), c, 0.93); x = x * float3(1.03, 1.0, 0.93) + float3(0.012, 0.004, 0.0); x = mix(x, x * x * (3.0 - 2.0 * x), 0.32); x += (1.0 - l) * (1.0 - l) * float3(0.012, 0.018, 0.026) + l * l * float3(0.012, 0.004, -0.028); }
    else if (tipo < 2.5) { x = mix(float3(l), c, 0.95); x = x * float3(0.94, 1.0, 1.05); x = mix(x, x * x * (3.0 - 2.0 * x), 0.42); x += (1.0 - l) * (1.0 - l) * float3(-0.012, 0.022, 0.05) + l * l * float3(0.055, 0.01, -0.055); }
    else if (tipo < 3.5) { x = mix(float3(l), c, 1.14); x = mix(x, x * x * (3.0 - 2.0 * x), 0.72); x *= float3(1.035, 0.985, 0.965); x += (1.0 - l) * (1.0 - l) * float3(0.01, 0.0, 0.012); }
    else if (tipo < 4.5) { x = mix(float3(l), c, 0.7); x = x * float3(0.86, 0.74, 0.7) + float3(0.13, 0.075, 0.088); x += l * l * float3(0.035, 0.05, -0.025); }
    else { x = float3(l); x = mix(x, x * x * (3.0 - 2.0 * x), 0.5); x = x * 0.97 + float3(0.02, 0.018, 0.014); }
    // Hombro: las luces se comprimen en vez de cortarse
    return x - max(x - 0.8, 0.0) * 0.42;
}
/// Vibración de la ventanilla: temblor por fotograma + deriva lenta
static float2 vaiven(float t, float k) {
    float f = floor(t * 18.0 + 0.001); float2 r = float2(h1(f * 0.37 + 1.0), h1(f * 0.53 + 9.0)) - 0.5;
    float2 l = float2(ns(float2(t * 0.9, 3.0)), ns(float2(7.0, t * 0.7))) - 0.5;
    float salto = step(0.985, h1(f * 0.71 + 4.0));
    return (r * float2(0.0032, 0.0065) + l * float2(0.007, 0.011) + float2(0, salto * 0.02)) * k;
}
/// a: intensidad, tipo de color, suavidad, halación · g: temblor, parpadeo, suciedad, rayas · h: viñeta, fuga de luz, desgaste de color, bloom
extern "C" float4 cine(S s, S b, float2 sz, float t, float4 a, float4 g, float4 h, D d) {
    float2 uv = uvOf(d, sz); float ar = sz.x / sz.y, f = floor(t * 18.0 + 0.001);
    float2 u = uv + vaiven(t, g.x); u = (u - 0.5) / (1.0 + 0.022 * g.x) + 0.5;
    // Definición de la óptica y del formato
    float2 e = float2(1.0 / ar, 1.0) * a.z * 0.0042; float3 c = at(s, u, sz).rgb;
    if (a.z > 0.01) { float3 r = c * 2.0; for (int i = 0; i < 12; i++) { float an = float(i) * 2.39996, q = sqrt((float(i) + 0.5) / 12.0); r += at(s, u + float2(cos(an), sin(an)) * e * q, sz).rgb; } c = r / 14.0; }
    float4 o = at(s, u, sz);
    // Halación: la luz rebota en el soporte y vuelve por la capa roja
    float3 bl = at(b, u, sz).rgb; float hl = ss(0.5, 1.0, lum(bl)), propio = ss(0.55, 0.95, lum(c));
    c = scr(c, clamp(float3(1.0, 0.27, 0.07) * hl * a.w * 0.62 * (1.0 - 0.72 * propio), 0.0, 1.0));
    c = scr(c, clamp((bl - 0.42) * h.w * 0.6, 0.0, 1.0));
    float3 x = pelicula(clamp(c, 0.0, 1.0), a.y);
    float l = lum(x); x = mix(x, mix(float3(l), x, 0.62) * float3(1.0, 0.9, 0.86) * 0.9 + float3(0.09, 0.055, 0.06), h.z);
    // Exposición que respira + parpadeo del obturador
    x *= 1.0 + g.y * ((h1(f + 2.0) - 0.5) * 0.2 + (ns(float2(t * 2.3, 5.0)) - 0.5) * 0.24);
    // Luz que entra por el borde de la película
    if (h.y > 0.01) { float lado = step(0.5, h1(floor(t * 0.31) + 3.0)); float q = mix(uv.x, 1.0 - uv.x, lado) + (fbm(float2(uv.y * 1.7 + t * 0.6, t * 0.25)) - 0.5) * 0.55; float m = ss(0.42, -0.12, q) * ss(0.35, 0.75, ns(float2(t * 0.8, 11.0)) + 0.18); x = scr(x, clamp(mix(float3(0.95, 0.2, 0.03), float3(1.0, 0.72, 0.3), m) * m * h.y * 1.5, 0.0, 1.0)); }
    float2 v = (uv - 0.5) * float2(mix(1.0, ar, 0.4), 1.0); x *= 1.0 - h.x * 0.85 * ss(0.22, 0.8, length(v));
    // Suciedad: motas y pelos que duran un fotograma
    if (g.z > 0.01) {
        float m = 0.0; float2 w = uv * float2(ar, 1);
        for (int i = 0; i < 10; i++) { float n = float(i) * 5.7 + f * 1.91; if (h1(n + 0.5) > g.z * 0.8) continue; float2 p = float2(h1(n) * ar, h1(n + 2.2)); float r = 0.0011 + 0.0042 * pow(h1(n + 3.1), 4.0); float2 q = w - p; q += (ns(w * 260.0 + float(i) * 9.0) - 0.5) * r * 1.6; float bl2 = ss(r, r * 0.35, length(q)); m += bl2 * (h1(n + 7.7) > 0.72 ? 0.8 : -1.0); }
        float n = floor(f / 2.0) * 3.3; if (h1(n + 0.2) < g.z * 0.35) { float2 p = float2(h1(n + 1.0) * ar, h1(n + 2.0)); float2 q = rot(w - p, h1(n + 3.0) * 6.28); float cu = q.y - (q.x * q.x * 9.0 * (h1(n + 4.0) - 0.5) + sin(q.x * 38.0) * 0.004); m -= ss(0.0014, 0.0004, abs(cu)) * ss(0.05, 0.042, abs(q.x)) * 0.8; }
        x = m > 0.0 ? mix(x, float3(0.95, 0.92, 0.86), clamp(m, 0.0, 1.0)) : x * (1.0 + clamp(m, -1.0, 0.0) * 0.85);
    }
    // Rayas verticales: viven unos segundos y se mueven despacio
    if (g.w > 0.01) for (int i = 0; i < 4; i++) { float n = floor(t * 0.6 + float(i) * 0.37) + float(i) * 17.0; if (h1(n * 1.3) > g.w * 0.75) continue; float cx = h1(n * 2.1) + (ns(float2(t * 1.6, n)) - 0.5) * 0.02; float w = ss(0.0011, 0.0002, abs(uv.x - cx)) * (0.35 + 0.65 * ns(float2(uv.y * 24.0 + t * 90.0, n))); x = h1(n * 3.7) > 0.45 ? mix(x, float3(0.93, 0.95, 0.86), w * 0.55) : x * (1.0 - w * 0.6); }
    o.rgb = mix(o.rgb / max(o.a, 1e-4), clamp(x, 0.0, 1.0), a.x) * o.a;
    return o;
}
/// Ventanilla de proyección: esquinas redondas, borde sucio y, si toca, la perforación. a.x: tipo (1 súper 8, 2 ocho, 3 dieciséis, 4 treinta y cinco) a.y: temblor
extern "C" float4 ventanilla(S s, S b, float2 sz, float t, float4 a, float4 g, float4 h, D d) {
    float2 uv = uvOf(d, sz); float ar = sz.x / sz.y; float2 v = vaiven(t, a.y) * 0.5;
    float corto = min(sz.x, sz.y) / sz.y;                 // lado corto en fracción de alto
    float2 p = (uv + v - 0.5) * float2(ar, 1), m = float2(0.030, 0.026) * corto;
    float izq = a.x > 0.5 && a.x < 3.5 ? (a.x < 2.5 ? 0.115 : 0.085) * corto : 0.0;
    float2 c = float2(izq * 0.5, 0.0), q = float2(ar * 0.5, 0.5) - m - float2(izq * 0.5, 0.0);
    float r = (a.x > 3.5 ? 0.02 : 0.055) * corto;
    float2 w = abs(p - c) - q + r; float dd = length(max(w, 0.0)) + min(max(w.x, w.y), 0.0) - r;
    dd += (ns(p * 90.0) - 0.5) * 0.0045 * corto + (ns(p * 23.0) - 0.5) * 0.0022 * corto;
    float in = ss(0.0035, -0.0035, dd / max(corto, 0.3)); float4 o = at(s, uv, sz);
    float3 borde = float3(0.012, 0.01, 0.009) + float3(0.10, 0.035, 0.012) * ss(0.02, 0.0, dd) * (0.6 + 0.4 * ns(p * 12.0));
    float3 x = mix(borde, o.rgb, in);
    if (izq > 0.0) {
        float2 z = a.x < 1.5 ? float2(0.030, 0.042) : a.x < 2.5 ? float2(0.034, 0.045) : float2(0.026, 0.038); z *= corto;
        float2 pc = float2(-ar * 0.5 + izq * 0.5 + m.x * 0.45, 0.0); float pd = 9.0;
        if (a.x < 1.5) { float2 k = abs(p - pc) - z + 0.010 * corto; pd = length(max(k, 0.0)) + min(max(k.x, k.y), 0.0) - 0.010 * corto; }
        else for (int i = -1; i <= 1; i += 2) { float2 k = abs(p - pc - float2(0, float(i) * 0.5)) - z + 0.010 * corto; pd = min(pd, length(max(k, 0.0)) + min(max(k.x, k.y), 0.0) - 0.010 * corto); }
        float pe = ss(0.002, -0.002, pd); x = mix(x, float3(1.0, 0.985, 0.94), pe); x += float3(1.0, 0.72, 0.4) * ss(0.045 * corto, 0.0, pd) * 0.16 * (1.0 - pe);
    }
    return float4(x * o.a, o.a);
}

// ---- Cinta
static float3 aYIQ(float3 c) { return float3(dot(c, float3(0.299, 0.587, 0.114)), dot(c, float3(0.596, -0.274, -0.322)), dot(c, float3(0.211, -0.523, 0.312))); }
static float3 deYIQ(float3 c) { return float3(c.x + 0.956 * c.y + 0.621 * c.z, c.x - 0.272 * c.y - 0.647 * c.z, c.x - 1.106 * c.y + 1.703 * c.z); }
/// Desplazamiento horizontal de una línea: base de tiempos, cabezal y mal seguimiento
static float linea(float ly, float t, float N, float wob, float cab, float seg, thread float &ruido) {
    float f = floor(t * 30.0 + 0.001); ruido = 0.0;
    float dx = (h1(ly * 0.731 + f * 1.37) - 0.5) * 0.0026 * wob + (ns(float2(ly * 0.045, t * 2.6)) - 0.5) * 0.009 * wob + (ns(float2(ly * 0.012, t * 0.8)) - 0.5) * 0.006 * wob;
    float y = ly / N;
    // Cambio de cabezal: las últimas líneas se rompen y se van de lado
    float hc = 0.012 + 0.022 * cab, z = (y - (1.0 - hc - 0.004 * h1(f))) / hc;
    if (z > 0.0 && cab > 0.01) { dx += (0.06 * z * z + 0.035 * z + (h1(ly + f * 3.0) - 0.5) * 0.02) * cab * 1.4; ruido = max(ruido, 0.55 * cab * z); }
    // Banda de mal seguimiento que recorre la imagen
    if (seg > 0.01) { float c = fract(t * 0.11 + 0.35 * ns(float2(t * 0.4, 2.0))) * 1.3 - 0.15; float q = ss(0.075, 0.0, abs(y - c)) * seg; dx += q * ((h1(ly * 1.9 + f) - 0.5) * 0.07 + 0.02 * sin(ly * 0.6 + f)); ruido = max(ruido, q * 0.75 * step(0.35, h1(ly * 0.37 + f * 0.7))); }
    return dx;
}
/// a: intensidad, definición, sangrado de color, halo · g: ruido, inestabilidad, seguimiento, cabezal · h: pérdidas, desgaste de color, líneas, entrelazado
extern "C" float4 cinta_vhs(S s, S b, float2 sz, float t, float4 a, float4 g, float4 h, D d) {
    float2 uv = uvOf(d, sz); float ar = sz.x / sz.y, f = floor(t * 30.0 + 0.001);
    float N = 480.0 * max(1.0, 1.0 / ar) * min(1.0, ar * 1.35); N = clamp(N, 420.0, 760.0);     // líneas de la tele repartidas en el alto
    float ly = floor(uv.y * N), campo = fmod(ly + f, 2.0), rd;
    float y0 = (ly + 0.5) / N + (campo - 0.5) * h.w * 0.8 / N;
    float dx = linea(ly, t, N, g.y, g.w, g.z, rd);
    // Luz: poco ancho de banda en horizontal y realce con halo
    float W = mix(0.0042, 0.0012, a.y) / max(ar, 0.56) * 0.75; float Y = 0.0, Yw = 0.0, Yl = 0.0;
    for (int i = -4; i <= 4; i++) { float x = float(i), w = exp(-x * x * 0.16); float q = aYIQ(at(s, float2(uv.x + dx + x * W * 0.5, y0), sz).rgb).x; Y += q * w; Yw += w; Yl += aYIQ(at(s, float2(uv.x + dx + x * W * 1.7 - W * 1.5, y0), sz).rgb).x / 9.0; }
    Y /= Yw; Y += (Y - Yl) * a.w * 1.5;
    // Color: aún menos ancho de banda, retrasado hacia la derecha y corrido hacia abajo
    float C = (0.004 + 0.021 * a.z) / max(ar, 0.56) * 0.62; float2 IQ = float2(0); float cw = 0.0; float yc = (floor(ly / 2.0) * 2.0 - 1.0 - 2.5 * a.z) / N;
    for (int i = 0; i < 12; i++) { float x = float(i) / 11.0, w = 1.0 - 0.75 * x; IQ += aYIQ(at(s, float2(uv.x + dx * 1.15 - C * (x * 1.5 - 0.25), yc), sz).rgb).yz * w; cw += w; }
    IQ /= cw;
    // Ruido de cinta: alargado en horizontal; el del color, en manchas grandes
    float2 np = float2(uv.x * 480.0 * max(ar, 0.6), ly);
    float n1 = ns(float2(np.x * 0.62 + h1(ly + f * 1.7) * 90.0, ly * 1.0 + f * 13.0)) - 0.5, n2 = ns(float2(np.x * 0.16 + h1(ly * 1.3 + f) * 60.0, f * 3.0 + ly)) - 0.5;
    Y += (n1 * 0.17 + n2 * 0.10) * g.x * (1.15 - 0.6 * Y);
    float cy = floor(ly / 3.0); IQ += float2(ns(float2(np.x * 0.055 + h1(cy + f) * 40.0, cy * 0.6 + f * 5.0)) - 0.5, ns(float2(np.x * 0.05 + h1(cy + f * 2.0) * 40.0 + 50.0, cy * 0.6 + f * 7.0)) - 0.5) * 0.17 * g.x;
    // Fase y saturación de una cinta copiada muchas veces
    IQ = rot(IQ, (ns(float2(ly * 0.02, t * 1.1)) - 0.5) * 0.35 * h.y - 0.10 * h.y) * (1.06 - 0.38 * h.y);
    // Pérdidas: rayitas blancas donde falta óxido
    if (h.x > 0.01) { float q = h1(ly * 3.17 + f * 0.913); if (q < 0.011 * h.x) { float x0 = h1(ly + f * 2.0), le = 0.03 + 0.22 * h1(ly * 2.0 + f); float w = step(x0, uv.x) * ss(x0 + le, x0, uv.x); Y = mix(Y, 0.92 * step(0.25, ns(float2(np.x * 0.8, ly))) + 0.1, w * 0.9); IQ *= 1.0 - w; } }
    if (rd > 0.01) { float q = step(1.0 - rd, ns(float2(np.x * 0.33 + f * 17.0, ly * 1.7 + f))); Y = mix(Y, 0.25 + 0.7 * h1(np.y + floor(np.x * 0.3) + f), q * 0.8); IQ *= 1.0 - rd * 0.8; }
    Y = Y * mix(1.0, 0.86, h.y * 0.8 + 0.2) + 0.045 + 0.025 * h.y; Y = Y - max(Y - 0.86, 0.0) * 0.55;
    float3 c = deYIQ(float3(Y, IQ)); c += float3(0.006, -0.004, 0.012) * (0.5 + h.y);
    c *= 1.0 - h.z * 0.28 * (0.5 + 0.5 * cos(uv.y * N * 6.28318));
    float4 o = at(s, uv, sz); o.rgb = mix(o.rgb, clamp(c, 0.0, 1.0) * o.a, a.x); return o;
}
/// Vídeo digital de los 2000: croma 4:1:1, bloques en las sombras y nitidez dura. a: intensidad, bloques, nitidez, desgaste
extern "C" float4 minidv(S s, S b, float2 sz, float t, float4 a, float4 g, float4 h, D d) {
    float2 uv = uvOf(d, sz); float ar = sz.x / sz.y; float N = clamp(576.0 / min(1.0, ar) * 0.72, 520.0, 800.0); float2 r = float2(N * ar, N), p = floor(uv * r), u = (p + 0.5) / r;
    float2 e = 1.0 / r; float Y = 0.0; float3 c = at(s, mix(uv, u, 0.75), sz).rgb; float3 y = aYIQ(c);
    float ve = (aYIQ(at(s, u + float2(e.x, 0), sz).rgb).x + aYIQ(at(s, u - float2(e.x, 0), sz).rgb).x + aYIQ(at(s, u + float2(0, e.y), sz).rgb).x + aYIQ(at(s, u - float2(0, e.y), sz).rgb).x) * 0.25;
    Y = y.x + (y.x - ve) * (0.6 + 1.6 * a.z);
    float2 cq = float2(0); for (int i = 0; i < 6; i++) cq += aYIQ(at(s, float2((floor(p.x / 4.0) * 4.0 + 0.7 * float(i) - 0.5) / r.x, u.y), sz).rgb).yz / 6.0;
    float2 bk = floor(p / 8.0); float oscuro = 1.0 - ss(0.05, 0.45, Y); float f = floor(t * 25.0);
    Y += (h2(bk + f * 0.7) - 0.5) * 0.045 * a.y * oscuro + (h2(p + f) - 0.5) * 0.06 * a.y * (0.4 + oscuro); cq += (float2(h2(bk + f), h2(bk + f + 3.0)) - 0.5) * 0.05 * a.y * oscuro;
    Y = clamp((Y - 0.5) * 1.1 + 0.5, 0.0, 1.0); float3 x = deYIQ(float3(Y, cq * (0.95 - 0.3 * a.w))); x = x * float3(0.985, 1.0, 1.02) + a.w * float3(0.02, 0.03, 0.03);
    float4 o = at(s, uv, sz); o.rgb = mix(o.rgb, clamp(x, 0.0, 1.0) * o.a, a.x); return o;
}

// ---- Transiciones de película y cinta
#define TR2(n) extern "C" float4 tr_##n(S a, S b, float2 sz, float p, D d)
/// La película se sale de la guía: los fotogramas corren en vertical hasta que el proyector los vuelve a coger
TR2(proyector) {
    float2 uv = uvOf(d, sz); float e = p * p * (3.0 - 2.0 * p), y = e * 3.0 + (ns(float2(p * 26.0, 1.0)) - 0.5) * 0.06 * sin(p * 3.14159), v = sin(p * 3.14159) * 0.055; float3 r = float3(0);
    for (int i = 0; i < 12; i++) { float q = uv.y + y + (float(i) / 11.0 - 0.5) * v, n = floor(q), f = q - n; float linea2 = ss(0.0, 0.004, f - 0.018) * ss(0.0, 0.004, 0.982 - f); float2 u = float2(uv.x, (f - 0.018) / 0.964); r += (n < 1.5 ? at(a, u, sz).rgb : at(b, u, sz).rgb) * linea2; }
    r /= 12.0; r *= 1.0 + 0.35 * sin(p * 3.14159) * (h1(floor(p * 12.0)) - 0.35); return float4(clamp(r, 0.0, 1.0), 1.0);
}
/// Final de bobina: la luz se come la imagen desde un lado, naranja y blanco, y entra el plano siguiente
TR2(bobina) {
    float2 uv = uvOf(d, sz); float q = sin(p * 3.14159); float n = fbm(float2(uv.x * 1.6 + p * 1.5, uv.y * 1.1 - p * 2.2)); float m = ss(0.15, 1.15, n * 0.8 + q * 0.85 - 0.5 + (p < 0.5 ? (1.0 - uv.x) : uv.x) * 0.3 * q);
    float3 c = p < 0.5 ? at(a, uv, sz).rgb : at(b, uv, sz).rgb; c *= 1.0 + 0.35 * q; float3 l = mix(float3(0.75, 0.10, 0.0), mix(float3(1.0, 0.5, 0.1), float3(1.0, 0.96, 0.82), ss(0.45, 0.95, m)), ss(0.05, 0.5, m));
    c = scr(clamp(c, 0.0, 1.0), l * ss(0.0, 0.5, m)); return float4(clamp(c + ss(0.86, 1.0, q) * m * 0.45, 0.0, 1.0), 1.0);
}
/// Corte de cinta: se pierde la señal un instante
TR2(cinta) {
    float2 uv = uvOf(d, sz); float q = sin(p * 3.14159), N = 520.0, ly = floor(uv.y * N), f = floor(p * 18.0); float z = h1(floor(ly / 22.0) + f * 3.0); float dx = (h1(ly * 0.7 + f) - 0.5) * 0.10 * q * q + (z - 0.5) * 0.35 * q * q * step(0.55, z) + sin(uv.y * 9.0 + p * 20.0) * 0.03 * q;
    float yy = fract(uv.y + q * q * 0.22 * step(0.3, p)); float2 u = float2(uv.x + dx, yy); float en = p + (h1(floor(ly / 40.0) + f) - 0.5) * 0.5 * q; float3 c = en < 0.5 ? at(a, u, sz).rgb : at(b, u, sz).rgb; float3 c2 = en < 0.5 ? at(a, u - float2(0.02 * q, 0), sz).rgb : at(b, u - float2(0.02 * q, 0), sz).rgb;
    float3 y1 = aYIQ(c), y2 = aYIQ(c2); c = deYIQ(float3(y1.x, y2.yz * (1.0 - 0.6 * q))); float n = ns(float2(uv.x * 190.0 + h1(ly + f) * 80.0, ly + f * 9.0)); c = mix(c, float3(n), step(1.0 - 0.55 * q * q, h1(floor(ly / 5.0) * 1.7 + f)) * 0.85 * q); return float4(clamp(c, 0.0, 1.0), 1.0);
}
