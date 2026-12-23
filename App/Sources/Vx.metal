// VX1000: la cámara MiniDV de los vídeos de skate (tres CCD de 1/3", 1995). Solo la cámara, sin ojo de pez.
// Medido en cintas en bruto: medios y luces cálidos, sombras granates, blancos reventados, color con 4 veces menos detalle en horizontal y realce más fuerte en vertical.
#include "Comun.h"

static float3 vxYIQ(float3 c) { return float3(dot(c, float3(0.299, 0.587, 0.114)), dot(c, float3(0.596, -0.274, -0.322)), dot(c, float3(0.211, -0.523, 0.312))); }
static float3 vxRGB(float3 c) { return float3(c.x + 0.956 * c.y + 0.621 * c.z, c.x - 0.272 * c.y - 0.647 * c.z, c.x - 1.106 * c.y + 1.703 * c.z); }
/// De la luz al sensor, en luz lineal y en el orden de la cámara. b: la escena muy desenfocada
/// a: exposición, calidez, color, sol duro · neg: negros lavados · que: quemado (0 guarda las luces, 1 las revienta como el sensor) · pas: un tercio de punto de cinta, en píxeles
extern "C" float4 vx_ccd(S s, S b, float2 sz, float4 a, float neg, float que, float pas, D d) {
    // Filtro óptico delante del sensor: promedia el tamaño de un punto de cinta. Sin él, la hierba o una valla salen a rayas
    float2 uv = uvOf(d, sz), pp = pas / sz; float4 o = float4(0.0);
    for (int i = 0; i < 9; i++) o += at(s, uv + float2(float(i % 3) - 1.0, float(i / 3) - 1.0) * pp, sz);
    o /= 9.0; float3 x = pow(clamp(o.rgb, 0.0, 1.0), float3(2.2)), w = pow(clamp(at(b, uv, sz).rgb, 0.0, 1.0), float3(2.2));
    // 0. Balance de blancos de la escena, como al hacerlo contra el suelo: si el suelo sale azulado, se corrige para todo el cuadro
    float3 su = float3(0.0); float sw = 0.0;
    for (int i = 0; i < 8; i++) {
        float3 k = pow(clamp(at(b, float2(0.20 + 0.20 * float(i % 4), i < 4 ? 0.66 : 0.86), sz).rgb, 0.0, 1.0), float3(2.2)) + 0.002;
        float kw = ss(0.015, 0.08, lum(k)) * (1.0 - ss(0.05, 0.35, (k.g - max(k.r, k.b)) / k.g)) * (1.0 - ss(0.84, 0.95, (k.b - k.r) / k.b)) + 0.001; su += k / lum(k) * kw; sw += kw;
    }
    // Agua, piscina o pista pintada: tan azules que no son sombra. No cuentan como suelo ni se tocan
    su /= sw; float az0 = ss(0.02, 0.30, (su.b - su.r) / su.b) * ss(0.15, 1.2, sw), arr = ss(0.62, 0.38, uv.y);
    float3 gan = clamp(float3(0.97, 1.0, 1.03) / su, 0.45, 2.0); gan /= lum(gan * su);
    // Arriba, lo azul y claro es cielo: conserva parte de su azul
    float fr = (x.b - x.r) / max(max(x.b, x.r), 0.004), ci = arr * ss(0.06, 0.66, fr) * ss(0.02, 0.16, lum(x)), pin = ss(0.86, 0.96, fr) * ss(0.010, 0.05, lum(x)), so = az0 * ss(0.0, 0.30, fr) * (1.0 - ci) * (1.0 - pin);
    x *= mix(float3(1.0), gan, az0 * (1.0 - 0.72 * ci) * mix(0.10, 1.0, ss(-0.45, 0.20, fr)) * (1.0 - 0.8 * pin));
    // Bajo farolas o sol bajo solo se templa un poco, y en arena nada: ahí el tono cálido es lo que se busca
    x *= mix(float3(1.0), gan, 0.42 * ss(0.10, 0.50, (su.r - su.b) / su.r) * (1.0 - ss(0.7, 1.05, a.y)) * (1.0 - ci) * ss(0.30, -0.10, fr));
    // Al anochecer el móvil ilumina el cielo; este sensor, expuesto para la farola, lo dejaba oscuro y grisáceo
    float noc = ss(0.42, 0.18, lum(x)) * ss(0.10, 0.26, (su.r - su.b) / su.r) * arr * ss(0.10, 0.70, fr); x = mix(x, mix(float3(lum(x)) * float3(0.92, 0.95, 1.45), x, 0.42) * 0.36, noc);
    // La camiseta blanca a la sombra no puede quedar lila
    float mg = max(min(x.r, x.b) - x.g, 0.0); x.g += mg * 0.85 * (1.0 - ss(0.25, 0.55, mg / max(max(x.r, x.b), 0.004)));
    // 1. Deshacer el revelado del móvil: abre las luces que tenía comprimidas y separa sol y sombra por zonas
    // El cielo azul no se empuja: con el sol detrás, esta cámara lo daba azul cobalto
    float l = lum(x), z = pow(mix(lum(w), l, 0.45), 0.4545), bz = (x.b - x.r) / max(x.b, 0.004), cz = mix(max(ss(0.28, 0.62, bz), ss(0.12, 0.46, bz) * ss(0.08, 0.26, l)), ci, az0), em = a.w * 3.5 * (min(z, 0.88) - 0.49); em = min(em, 0.0) + max(em, 0.0) * mix(0.15, 1.0, que);
    x *= (1.0 + 1.6 * a.w * que * l * l * (1.0 - cz)) * exp2(mix(em, min(em, 0.0) - 0.45 * a.w * ss(0.3, 0.6, z), cz));
    // 2. Lente de los noventa: un poco de luz perdida que levanta las sombras cuando hay mucho cielo
    x += w * 0.012 + 0.0015;
    // 3. Prisma y tres CCD: rojos hacia naranja, verdes hacia oliva
    float3 m = float3(dot(x, float3(1.30, -0.24, -0.06)), dot(x, float3(-0.02, 1.06, -0.04)), dot(x, float3(-0.03, -0.20, 1.23))); x = max(mix(float3(lum(x)), m, a.z), 0.0);
    float ve = max(x.g - max(x.r, x.b), 0.0), am = max(min(x.r, x.g) - x.b, 0.0), az = max(x.b - max(x.r, x.g), 0.0);
    x += (float3(0.95, -0.10, 0.36) * ve + float3(-0.03, -0.04, 0.20) * am + float3(0.10, 0.03, -0.10) * az) * min(a.z, 1.0);
    // Un azul profundo (cielo, agua) sigue azul, nunca violeta: proporciones medidas en cintas. La ropa morada no entra
    float hon = ss(0.68, 0.90, fr); x = mix(x, float3(min(x.r, max(x.g, 0.36 * x.b) * 0.66), max(x.g, 0.36 * x.b), x.b), hon);
    // 4. Balance fijo, sin el equilibrado del móvil: el gris de la sombra queda gris y el sol va de casi blanco (0) a arena (1). El azul de verdad no se toca
    // Sombra azulada y cielo pálido se parecen en tono; los separa el brillo
    float bl = clamp((x.b - x.r) / max(x.b, 0.004), 0.0, 1.0), cl = ss(0.10, 0.24, lum(x)), az1 = mix(max(ss(0.42, 0.66, bl), cl * ss(0.14, 0.44, bl)), max(ci, pin), az0), gz = bl * (1.0 - az1) * (1.0 + 2.0 * az0); x = mix(x, float3(lum(x)) * float3(0.99, 0.985, 1.03), clamp(max(gz * 2.4, so * 0.80), 0.0, 0.88));
    x *= mix(float3(1.0), float3(1.05, 0.875, 1.06), az1 * ss(0.15, 0.75, fr) * cl * min(a.z, 1.0));
    float sol = ss(0.05, 0.30, lum(x)); float3 luz = mix(float3(1.25, 0.925, 0.47), float3(1.10, 0.960, 0.72), ss(0.60, 1.20, lum(x)));
    x *= mix(float3(1.0), mix(float3(1.01, 1.0, 0.94), luz, sol), a.y * (1.0 - mix(0.9, 0.45, ss(0.7, 1.15, a.y)) * az1) * (1.0 - 0.85 * so)); x = max(x, 0.0);
    // 5. Exposición, codo y recorte de cada CCD por su cuenta: primero se llenan rojo y verde, el azul llega tarde, y por eso los blancos pasan por crema
    x *= exp2(a.x * 2.0); float3 pre = x; float co = mix(0.30, 0.62, que); x = min(x, co) + (1.0 - co) * (1.0 - exp(-max(x - co, 0.0) * mix(1.05, 2.1, que))); x = mix(x * 1.03, float3(1.0), que * ss(1.05, 1.60, lum(pre)));
    // 6. Gamma de vídeo y pedestal
    x = pow(clamp(x, 0.0, 1.0), float3(0.4545)); x = mix(x, x * x * (3.0 - 2.0 * x), 0.22); x = x * (0.955 - 0.05 * neg) + 0.035 + 0.05 * neg;
    return float4(x * o.a, o.a);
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
    // Detalle de Sony con corte: lo flojo (asfalto, piel, tela) se queda liso y solo pasan los bordes de verdad
    float Yl = y0 * 0.12 + yh * 0.11 + yw * 0.09 + yv * 0.11 + yf * 0.06 + yg * 0.07, dt = Y - Yl; Y = Yl + dt * mix(1.0, ss(0.012, 0.085, abs(dt)), h.x);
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
    Y += (cos(en.x * 6.2832 * floor(2.0 + pa * 3.0)) * cos(en.y * 6.2832 * floor(1.0 + fract(pa * 7.0) * 3.0)) * 0.016 * filo + (pa - 0.5) * 0.012 * osc) * h.x;
    C += (float2(h2(bk + 3.0 + f * 0.11), h2(bk + 9.0 + f * 0.13)) - 0.5) * 0.012 * h.x * (0.3 + 0.7 * osc) * ss(-0.02, 0.16, Y);
    #undef V
    
    float3 x = clamp(vxRGB(float3(Y, C)), 0.0, 1.0); x += float3(0.80, 0.74, 1.0) * est * 1.1 * (1.0 - x);
    float4 o = at(c, uv, sz); o.rgb = mix(o.rgb, x * o.a, h.w); return o;
}
