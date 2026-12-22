// Revelado traído de Editor 2: grano medido, color por tonos, tono de piel, tono dividido y marcos.
#include "Comun.h"

// ---- Grano medido
/// n: losa de ruido ya filtrado (512 × 512, periódica, 128 ± 32 por sigma). Cada fotograma la mueve y la voltea entera al azar (voltear trozos sueltos dejaba costuras simétricas).
static float3 losa(S n, float2 p, float s) {
    float2 v = float2(step(0.5, h1(s * 0.271 + 2.0)), step(0.5, h1(s * 0.533 + 7.0))), q = floor(mix(p, -p, v) + float2(h1(s * 0.713 + 1.0), h1(s * 0.391 + 5.0)) * 512.0), f = q - floor(q / 512.0) * 512.0;
    return (at(n, (f + 0.5) / 512.0, float2(512.0)).rgb * 255.0 - 128.0) / 32.0;
}
/// a: cantidad, color, fotogramas/s, ganancia por resolución · g: sombras, medios, luces, integración
/// Integración: quita el realce digital de la cámara (el filo duro con halo) para que la imagen quede hecha de grano y no debajo de él
extern "C" float4 grano_med(S s, S n, float2 sz, float t, float4 a, float4 g, D d) {
    float2 uv = uvOf(d, sz); float4 o = at(s, uv, sz); float al = max(o.a, 1e-4); float3 c = o.rgb / al; float f = fmod(floor(t * a.z + 0.001), 997.0);
    if (g.w > 0.01) {
        float2 e = 1.15 * max(min(sz.x, sz.y) / 1080.0, 0.5) / sz; float3 m = o.rgb * 0.25;
        for (int i = 0; i < 8; i++) { float2 q = float2(i < 3 ? -1.0 : i < 5 ? 0.0 : 1.0, i == 0 || i == 3 || i == 5 ? -1.0 : i == 1 || i == 6 ? 0.0 : 1.0); m += at(s, uv + q * e, sz).rgb * (q.x * q.y == 0.0 ? 0.125 : 0.0625); }
        c = mix(c, m / al, g.w);
    }
    float3 r = losa(n, floor(uv * sz), f + 1.0); float m = (r.x + r.y + r.z) / 3.0;
    float3 q = m * 1.7320508 * sqrt(max(0.0, 1.0 - a.y * 0.6667)) + (r - m) * sqrt(a.y);
    // Cuánto grano lleva cada brillo: curva medida (cero en negro, máximo en medios altos)
    float l = clamp(dot(c, float3(0.2126, 0.7152, 0.0722)), 0.0, 1.0); float3 x = mix(float3(l), clamp(c, 0.0, 1.0), 0.85);
    float3 k = max(x * (2.3247 + x * (1.3021 + x * (1.3635 * x - 4.8432))), 0.0);
    float ws = 1.0 - ss(0.0, 0.5, l), wh = ss(0.5, 1.0, l); float w = ws * g.x + (1.0 - ws - wh) * g.y + wh * g.z;
    c += q * k * a.x * a.w * w * 0.15;
    return float4(clamp(c, 0.0, 1.0) * o.a, o.a);
}

// ---- Color
static float pielColor(float3 c, float rango) {
    c = clamp(c, 0.0, 1.0); float y = lum(c); float2 q = (float2((c.b - y) * 0.564, (c.r - y) * 0.713) - float2(-0.095, 0.095)) / (float2(0.060, 0.056) * (0.6 + rango));
    float mx = max(c.r, max(c.g, c.b)), mn = min(c.r, min(c.g, c.b)), sa = (mx - mn) / max(mx, 0.001), hr = (c.g - c.b) / max(c.r - c.b, 0.001);
    return (1.0 - ss(0.75, 1.25, length(q))) * ss(0.14, 0.26, sa) * (1.0 - ss(0.52, 0.70, sa)) * ss(0.10, 0.20, hr) * (1.0 - ss(0.52, 0.66, hr)) * ss(-0.01, 0.03, c.r - c.g) * ss(-0.01, 0.04, c.g - c.b);
}
static float3 banda(float h, float cen, float a, float b, float c) {
    float q = fract((h * 360.0 - cen) / 360.0 + 0.5) * 360.0 - 180.0, w = max(1.0 - abs(q) / 40.0, 0.0); return w * w * (3.0 - 2.0 * w) * float3(a, b, c);
}
/// b: la imagen algo desenfocada (la piel se busca por zonas, no por píxeles) · h, s, l: rojo, naranja, amarillo, verde / aguamarina, azul, morado, magenta
/// sp: tono e intensidad en sombras y en luces · md: tono e intensidad en medios, tono de piel, alcance de la piel
extern "C" float4 color_tonos(S s, S b, float2 sz, float4 ha, float4 hb, float4 sa, float4 sb, float4 la, float4 lb, float4 sp, float4 md, D d) {
    float2 uv = uvOf(d, sz); float4 o = at(s, uv, sz); float al = max(o.a, 1e-4); float3 c = o.rgb / al;
    if (abs(md.z) > 0.001) {
        float y = lum(c), k = pielColor(c, md.w) * ss(0.07, 0.20, y) * (1.0 - ss(0.93, 1.0, y)) * ss(0.03, 0.40, pielColor(at(b, uv, sz).rgb / al, md.w));
        float I = dot(c, float3(0.596, -0.274, -0.322)), Q = dot(c, float3(0.211, -0.523, 0.312)); float2 r = rot(float2(I, Q), -md.z * 0.32 * k);
        c = max(float3(y + 0.956 * r.x + 0.621 * r.y, y - 0.272 * r.x - 0.647 * r.y, y - 1.106 * r.x + 1.703 * r.y), 0.0);
    }
    // El color del vídeo viene comprimido en bloques: se decide a qué tono pertenece cada zona con el color suavizado, y la luz se respeta píxel a píxel
    float3 suave = at(b, uv, sz).rgb / al, v = rgb2hsv(clamp(c, 0.0, 1.0)), z = rgb2hsv(clamp(mix(c, suave - lum(suave) + lum(c), 0.85), 0.0, 1.0)); float w = ss(0.04, 0.24, z.y);
    float3 q = banda(z.x, 0.0, ha.x, sa.x, la.x) + banda(z.x, 30.0, ha.y, sa.y, la.y) + banda(z.x, 60.0, ha.z, sa.z, la.z) + banda(z.x, 120.0, ha.w, sa.w, la.w)
             + banda(z.x, 180.0, hb.x, sb.x, lb.x) + banda(z.x, 240.0, hb.y, sb.y, lb.y) + banda(z.x, 280.0, hb.z, sb.z, lb.z) + banda(z.x, 320.0, hb.w, sb.w, lb.w);
    if (abs(q.x) + abs(q.y) + abs(q.z) > 0.0001) c = hsv(fract(v.x + q.x * w * 0.083333 + 1.0), clamp(v.y * (1.0 + q.y * w), 0.0, 1.0), clamp(v.z * (1.0 + q.z * w * 0.5), 0.0, 1.0));
    if (sp.y + sp.w + md.y > 0.001) {
        float3 L = float3(0.2126, 0.7152, 0.0722); float l = clamp(dot(c, L), 0.0, 1.0), m = 1.0 - abs(2.0 * l - 1.0); m = m * m * (3.0 - 2.0 * m);
        float3 x = c * (1.0 + (hsv(sp.x, 1.0, 1.0) - 1.0) * min(sp.y * 0.9 * pow(1.0 - l, 1.4), 1.0)) * (1.0 + (hsv(sp.z, 1.0, 1.0) - 1.0) * min(sp.w * 0.4 * pow(l, 1.4), 1.0)) * (1.0 + (hsv(md.x, 1.0, 1.0) - 1.0) * min(md.y * 0.7 * m, 1.0));
        c = x * min(l / max(dot(x, L), 0.001), 3.0);
    }
    return float4(clamp(c, 0.0, 1.0) * o.a, o.a);
}

// ---- Marcos. Distancias en píxeles desde el centro, con Y hacia arriba
static float caja(float2 p, float2 h, float r) { float2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
static float azar(float s, float k) { return h2(float2(s * 0.731 + k * 7.13, k + 1.7)); }
static float cubre(float d2) { return 1.0 - ss(-0.8, 0.8, d2); }
/// Texto del borde: x a lo largo desde el principio, y sobre la línea base, h: alto de las mayúsculas. Dos filas de 64 en una tira de 2048 × 128
static float rotulo(S n, float fila, float2 q, float h) {
    float k = 40.0 / max(h, 1.0), e = max(k * 0.25, 0.25), r = 0.0; float2 p = q * k; if (p.y < -13.0 || p.y > 49.0 || q.x < 0.0) return 0.0;
    p.x = p.x - floor(p.x / 2048.0) * 2048.0; float y = (1.0 - fila) * 64.0 + 14.0 + p.y;
    for (int i = 0; i < 4; i++) { float2 u = float2(p.x + (i == 0 || i == 2 ? -e : e), y + (i < 2 ? -e : e)); r += at(n, float2(u.x / 2048.0, 1.0 - u.y / 128.0), float2(2048.0, 128.0)).r; }
    return r * 0.25;
}
/// a: estilo, grosor, esquinas, sombra · g: irregularidad, semilla, fotogramas/s del borde vivo · col: color · tx: color del texto
/// estilos: 1 liso, 2 polaroid, 4 instax, 6 tinta, 7 escáner, 8 película 35, 9 tira de 35 mm
extern "C" float4 marco(S s, S n, float2 sz, float t, float4 a, float4 g, float4 col, float4 tx, D d) {
    float2 uv = uvOf(d, sz), dO = float2(uv.x - 0.5, 0.5 - uv.y) * sz; float st = a.x, T = min(sz.x, sz.y) * (0.012 + 0.2 * a.y); bool pt = sz.y > sz.x;
    float3 m = float3(1.0);                       // márgenes: lados, arriba, abajo
    if (st == 2.0) m = float3(0.85, 0.85, 2.89); else if (st == 4.0) m = float3(1.1, 1.1, 3.6); else if (st == 6.0) m = float3(1.25); else if (st == 7.0) m = float3(1.0, 1.0, 1.9);
    else if (st == 9.0) m = pt ? float3(1.9, 0.35, 0.35) : float3(0.35, 1.9, 1.9);
    m *= T; float2 hp = max(0.5 * (sz - float2(2.0 * m.x, m.y + m.z)), 2.0), p = dO - float2(0.0, (m.z - m.y) * 0.5);
    // El vídeo llena la ventana entera, sin deformarse
    float k = max(2.0 * hp.x / sz.x, 2.0 * hp.y / sz.y) * 1.004; float2 u = p / (sz * k); float4 o = at(s, float2(0.5 + u.x, 0.5 - u.y), sz);
    float sd0 = g.y * 13.17, sv = sd0 + (g.z > 0.0 ? fmod(floor(t * g.z + 0.001) * 3.71, 89.0) : 0.0);      // el dibujo no cambia; con «vivo» el filo se rehace cada fotograma
    float mh = min(hp.x, hp.y), rr = a.z * 0.35 * mh, ro = g.x, sd = caja(p, hp, rr), cov = cubre(sd), dA = 0.0; float3 fc = col.rgb, dC = float3(0.0);
    float sh = a.w * 0.6 * exp(-max(caja(p + float2(0.0, T * 0.10), hp, rr), 0.0) / max(T * 0.28, 1.0));
    if (st == 2.0) { fc *= (1.0 - 0.22 * exp(-max(sd, 0.0) / max(T * 0.0153, 1.0))) * (1.0 - sh); fc *= 1.0 - 0.02 * ns(dO / max(T * 0.03, 1.0)); }
    else if (st == 4.0) {
        float r4 = 0.018 * mh + a.z * 0.3 * mh; sd = caja(p, hp, r4); cov = cubre(sd); fc *= (1.0 - 0.20 * exp(-max(sd, 0.0) / max(T * 0.02, 1.0))) * (1.0 - sh);
    } else if (st == 6.0) {
        float v0 = azar(sd0, 1.0), v1 = azar(sd0, 2.0), v2 = azar(sd0, 3.0), v3 = azar(sd0, 4.0), v4 = azar(sd0, 5.0);
        float bk = T * mix(0.45, 0.95, v0), rP = (0.004 + 0.03 * v3) * mh + a.z * 0.3 * mh, nP = fbm(p / (T * 0.7) + sv) * 0.65 + ns(p / (T * 0.1) + sv) * 0.35;
        float sP = caja(p, hp, rP) + nP * T * 0.05 * (0.4 + ro * 1.5); cov = cubre(sP);
        float wv = (fbm(p / (T * mix(1.2, 3.0, v1)) + sv * 1.1 + 3.0) - 0.5) * bk * mix(0.5, 1.3, v2) * (0.5 + ro);
        float sB = caja(p, hp + bk, bk * mix(0.8, 2.4, v4) + rP) - wv + (ns(p / (T * 0.06) + sv + 9.0) - 0.5) * T * 0.05 * (0.3 + ro), blk = cubre(sB);
        float cel = max(T * 0.07, 1.5); float2 cp = floor(dO / cel), cf = fract(dO / cel) - 0.5; float gota = ss(0.82 - 0.2 * ro, 0.97, h2(cp + sv * 0.37)) * exp(-max(sB, 0.0) / (T * 0.22)) * step(0.0, sB);
        blk = max(blk, gota * (1.0 - ss(0.25, 0.5, length(cf) / (0.5 + 0.4 * h2(cp + 7.0)))));
        fc = mix(col.rgb * (1.0 - sh * 0.6), float3(0.03, 0.028, 0.026), blk); dA = 0.45 * exp(-max(-sP, 0.0) / max(T * 0.05, 1.0)); dC = float3(0.02);
    } else if (st == 7.0) {
        float v0 = azar(sd0, 1.0), v1 = azar(sd0, 2.0), v3 = azar(sd0, 4.0), v4 = azar(sd0, 5.0);
        float bk = T * mix(0.45, 0.85, v0), bB = bk + T * mix(0.62, 0.95, v1), rP = (0.006 + 0.02 * v3) * mh + a.z * 0.3 * mh, nP = fbm(p / (T * 0.5) + sv) * 0.7 + ns(p / (T * 0.08) + sv) * 0.3;
        float sP = caja(p, hp, rP) + nP * T * 0.07 * (0.3 + ro * 1.4); cov = cubre(sP);
        float sB = caja(p - float2(0.0, (bk - bB) * 0.5), hp + float2(bk, (bk + bB) * 0.5), bk * mix(0.5, 1.8, v3)) + (fbm(p / (T * 0.9) + sv * 1.3 + 5.0) - 0.5) * T * 0.22 * (0.3 + ro) + (ns(p / (T * 0.12) + sv + 11.0) - 0.5) * T * 0.05;
        float blk = cubre(sB) * (1.0 - ss(mix(0.95, 0.72, v4), 0.94, ns(p / (T * 0.3) + sv * 2.0)) * ss(-T * 0.25, 0.0, sB));
        fc = mix(col.rgb * (1.0 - sh * 0.5), float3(0.025, 0.022, 0.02), blk);
        fc = mix(fc, tx.rgb, rotulo(n, 0.0, float2(p.x + hp.x * 0.94, p.y + hp.y + bB * 0.62), bB * 0.24) * blk * step(abs(p.x), hp.x * 0.97) * 0.9);
        dA = 0.55 * exp(-max(-sP, 0.0) / max(T * 0.05, 1.0)); dC = float3(0.02);
    } else if (st == 8.0) {
        float r0 = azar(sd0, 1.0), r1 = azar(sd0, 2.0), r2 = azar(sd0, 3.0), r3 = azar(sd0, 4.0), r4 = azar(sd0, 5.0); float3 gc = r1 < 0.35 ? float3(1.0, 0.30, 0.05) : r1 < 0.6 ? float3(1.0, 0.12, 0.06) : r1 < 0.85 ? float3(1.0, 0.62, 0.10) : float3(0.95, 0.20, 0.50);
        float bk = T * mix(0.3, 0.75, r2), rP = (0.02 + 0.05 * r3) * mh + a.z * 0.3 * mh, sP = caja(p, hp, rP) + fbm(p / (T * 0.5) + sv) * T * 0.03 * (0.3 + ro); cov = cubre(sP);
        float blk = cubre(caja(p, hp + bk, rP + bk) + (fbm(p / (T * 0.8) + sv * 1.3) - 0.5) * T * 0.18 * (0.3 + ro)); fc = mix(col.rgb * (1.0 - sh * 0.5), float3(0.03, 0.025, 0.02), blk);
        float per = mh * mix(0.3, 0.6, r4), fu = 0.0, de = 0.0;
        for (int i = 0; i < 2; i++) {
            if ((i == 0 && r0 > 0.8) || (i == 1 && r0 < 0.45)) continue;
            float xo = i == 0 ? -(p.x + hp.x) : p.x - hp.x, ph = fract((p.y + hp.y) / per + float(i) * 0.37 + r4), z = exp(-abs(xo + bk * 0.15) / (bk * 0.9 + 1.0)) * ss(0.08, 0.2, ph) * (1.0 - ss(0.55, 0.7, ph)) * (0.65 + 0.35 * ns(p / max(T * 0.15, 1.0) + sv + float(i) * 3.0)), out2 = ss(-0.8, 0.8, xo);
            fu = max(fu, z * out2); de = max(de, z * (1.0 - out2) * 0.5);
        }
        fc = mix(fc, gc, clamp(fu * 0.95, 0.0, 1.0) * blk); float a1 = 0.4 * exp(-max(-sP, 0.0) / max(T * 0.04, 1.0)); dA = a1 + de - a1 * de; dC = (float3(0.02) * a1 * (1.0 - de) + gc * de) / max(dA, 0.0001);
    } else if (st == 9.0) {
        float2 q = pt ? float2(p.y, -p.x) : p, hq = pt ? hp.yx : hp; float C = (pt ? sz.x : sz.y) * 0.5; float s1 = azar(sd0, 2.0), s2 = azar(sd0, 3.0), s3 = azar(sd0, 4.0);
        sd = caja(p, hp, (0.004 + 0.03 * azar(sd0, 1.0)) * mh + a.z * 0.3 * mh); cov = cubre(sd); float bd = min(C - hq.y, T * 1.9), paso = bd * mix(0.85, 1.05, s1), en = step(hq.y, abs(q.y));
        float2 z = float2(q.x - floor(q.x / paso + 0.5) * paso, abs(q.y) - (hq.y + bd * 0.42)); float ag = caja(z, float2(paso * mix(0.24, 0.30, s2), bd * mix(0.17, 0.22, s2)), bd * mix(0.03, 0.12, s3));
        fc = mix(fc, float3(0.883, 0.865, 0.828), cubre(ag) * en); float dentro = step(abs(q.x), hq.x * 0.96), x0 = q.x + hq.x * 0.9, y0 = q.y > 0.0 ? q.y - (hq.y + bd * 0.78) : q.y + (hq.y + bd * 0.95);
        fc = mix(fc, tx.rgb, rotulo(n, q.y > 0.0 ? 0.0 : 1.0, float2(x0, y0), bd * 0.14) * en * dentro * 0.92); dA = 0.35 * exp(-max(-sd, 0.0) / max(T * 0.03, 1.0)); dC = float3(0.03, 0.02, 0.01);
    } else fc *= 1.0 - sh;
    float3 r = mix(o.rgb, dC * o.a, clamp(dA, 0.0, 1.0)); return float4(mix(fc, r, cov), mix(1.0, o.a, cov));
}
