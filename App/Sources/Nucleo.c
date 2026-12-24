#include "Nucleo.h"
#include <string.h>

// MARK: Suma de control
static uint32_t T[8][256];
static void tabla(void) {
    for (uint32_t i = 0; i < 256; i++) { uint32_t c = i; for (int k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320u ^ (c >> 1) : c >> 1; T[0][i] = c; }
    for (int i = 0; i < 256; i++) for (int k = 1; k < 8; k++) T[k][i] = (T[k - 1][i] >> 8) ^ T[0][T[k - 1][i] & 255];
}
uint32_t pv_crc32(uint32_t crc, const uint8_t *p, size_t n) {
    if (!T[0][1]) tabla();
    crc = ~crc;
    while (n >= 8) {
        uint32_t a, b; memcpy(&a, p, 4); memcpy(&b, p + 4, 4); a ^= crc;
        crc = T[7][a & 255] ^ T[6][(a >> 8) & 255] ^ T[5][(a >> 16) & 255] ^ T[4][a >> 24] ^ T[3][b & 255] ^ T[2][(b >> 8) & 255] ^ T[1][(b >> 16) & 255] ^ T[0][b >> 24];
        p += 8; n -= 8;
    }
    while (n--) crc = T[0][(crc ^ *p++) & 255] ^ (crc >> 8);
    return ~crc;
}

// MARK: Estabilizar
#include <stdlib.h>
#include <math.h>
#define NIV 4
typedef struct { int w, h; float *p; } Img;

static void reduce(const Img *a, Img *b) {      // mitad de tamaño con un filtro 1-3-3-1
    b->w = a->w / 2; b->h = a->h / 2; b->p = malloc(sizeof(float) * b->w * b->h);
    static const float k[4] = {0.125f, 0.375f, 0.375f, 0.125f};
    float *t = malloc(sizeof(float) * b->w * a->h);
    for (int y = 0; y < a->h; y++) for (int x = 0; x < b->w; x++) {
        float s = 0; for (int i = 0; i < 4; i++) { int q = 2 * x - 1 + i; q = q < 0 ? 0 : q >= a->w ? a->w - 1 : q; s += k[i] * a->p[y * a->w + q]; } t[y * b->w + x] = s; }
    for (int y = 0; y < b->h; y++) for (int x = 0; x < b->w; x++) {
        float s = 0; for (int i = 0; i < 4; i++) { int q = 2 * y - 1 + i; q = q < 0 ? 0 : q >= a->h ? a->h - 1 : q; s += k[i] * t[q * b->w + x]; } b->p[y * b->w + x] = s; }
    free(t);
}
static inline float lee(const Img *a, float x, float y) {
    x = x < 0 ? 0 : x > a->w - 1.001f ? a->w - 1.001f : x; y = y < 0 ? 0 : y > a->h - 1.001f ? a->h - 1.001f : y;
    int i = (int)x, j = (int)y; float u = x - i, v = y - j; const float *p = a->p + j * a->w + i;
    return (p[0] * (1 - u) + p[1] * u) * (1 - v) + (p[a->w] * (1 - u) + p[a->w + 1] * u) * v;
}
/// Sigue un punto de A a B por niveles (Lucas-Kanade). Devuelve 0 si se pierde
static int sigue(const Img *A, const Img *B, float x, float y, float *ox, float *oy) {
    enum { R = 5, N = (2 * R + 1) * (2 * R + 1) };
    float dx = 0, dy = 0;
    for (int l = NIV - 1; l >= 0; l--) {
        const Img *a = A + l, *b = B + l; float s = 1.0f / (1 << l), px = (x + 0.5f) * s - 0.5f, py = (y + 0.5f) * s - 0.5f;
        float I[N], gx[N], gy[N], xx = 0, xy = 0, yy = 0; int n = 0;
        for (int j = -R; j <= R; j++) for (int i = -R; i <= R; i++, n++) {
            float q = px + i, r = py + j; I[n] = lee(a, q, r); gx[n] = (lee(a, q + 1, r) - lee(a, q - 1, r)) * 0.5f; gy[n] = (lee(a, q, r + 1) - lee(a, q, r - 1)) * 0.5f;
            xx += gx[n] * gx[n]; xy += gx[n] * gy[n]; yy += gy[n] * gy[n];
        }
        float det = xx * yy - xy * xy; if (det < 1.0f) { if (l) { dx *= 2; dy *= 2; continue; } return 0; }
        for (int it = 0; it < 12; it++) {
            float bx = 0, by = 0; n = 0;
            for (int j = -R; j <= R; j++) for (int i = -R; i <= R; i++, n++) { float d = I[n] - lee(b, px + i + dx, py + j + dy); bx += d * gx[n]; by += d * gy[n]; }
            float ux = (yy * bx - xy * by) / det, uy = (xx * by - xy * bx) / det; dx += ux; dy += uy;
            if (ux * ux + uy * uy < 1e-4f) break;
        }
        if (l) { dx *= 2; dy *= 2; } else {
            float e = 0; n = 0; for (int j = -R; j <= R; j++) for (int i = -R; i <= R; i++, n++) e += fabsf(I[n] - lee(b, px + i + dx, py + j + dy));
            if (e / N > 14 || px + dx < 1 || py + dy < 1 || px + dx > b->w - 2 || py + dy > b->h - 2) return 0;
        }
    }
    *ox = x + dx; *oy = y + dy; return 1;
}
/// Semejanza x' = a·x − b·y + c, y' = b·x + a·y + d por mínimos cuadrados con pesos. fr: freno a girar o ampliar sin motivo
static int ajusta(const float *P, const float *Q, const float *w, int n, double fr, double m[4]) {
    double s = 0, x = 0, y = 0, u = 0, v = 0; for (int i = 0; i < n; i++) { double k = w ? w[i] : 1; s += k; x += k * P[2 * i]; y += k * P[2 * i + 1]; u += k * Q[2 * i]; v += k * Q[2 * i + 1]; }
    if (s < 1e-6) return 0;
    x /= s; y /= s; u /= s; v /= s; double a = 0, b = 0, c = 0;
    for (int i = 0; i < n; i++) { double k = w ? w[i] : 1, p = P[2 * i] - x, q = P[2 * i + 1] - y, r = Q[2 * i] - u, t = Q[2 * i + 1] - v; a += k * (p * r + q * t); b += k * (p * t - q * r); c += k * (p * p + q * q); }
    a += fr; c += fr;
    if (c < 1e-6) return 0;
    m[0] = a / c; m[1] = b / c; m[2] = u - m[0] * x + m[1] * y; m[3] = v - m[1] * x - m[0] * y; return 1;
}
int pv_mueve(const uint8_t *a, const uint8_t *b, int w, int h, const float *ant, float out[4]) {
    out[0] = out[1] = out[2] = out[3] = 0;
    Img A[NIV], B[NIV]; A[0].w = B[0].w = w; A[0].h = B[0].h = h; A[0].p = malloc(sizeof(float) * w * h); B[0].p = malloc(sizeof(float) * w * h);
    for (int i = 0; i < w * h; i++) { A[0].p[i] = a[i]; B[0].p[i] = b[i]; }
    for (int l = 1; l < NIV; l++) { reduce(A + l - 1, A + l); reduce(B + l - 1, B + l); }
    // El mejor punto de cada casilla: así el fondo cuenta en todo el cuadro y no solo donde hay más detalle
    enum { MAXP = 400 }; float P[MAXP * 2], Q[MAXP * 2]; int n = 0; const int c = w > h ? w / 20 : h / 20, bor = 7;
    for (int cy = bor; cy + c <= h - bor; cy += c) for (int cx = bor; cx + c <= w - bor && n < MAXP; cx += c) {
        float mejor = 0; int mx = 0, my = 0;
        for (int y = cy; y < cy + c; y += 2) for (int x = cx; x < cx + c; x += 2) {
            float xx = 0, xy = 0, yy = 0; const float *p = A[0].p;
            for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) { int o = (y + j) * w + x + i; float gx = p[o + 1] - p[o - 1], gy = p[o + w] - p[o - w]; xx += gx * gx; xy += gx * gy; yy += gy * gy; }
            float e = (xx + yy) * 0.5f - sqrtf((xx - yy) * (xx - yy) * 0.25f + xy * xy); if (e > mejor) { mejor = e; mx = x; my = y; }
        }
        if (mejor < 260) continue;
        float ox, oy, vx, vy;       // ida y vuelta: si no regresa al mismo sitio, no vale
        if (sigue(A, B, mx, my, &ox, &oy) && sigue(B, A, ox, oy, &vx, &vy) && fabsf(vx - mx) + fabsf(vy - my) < 0.6f) { P[2 * n] = mx - w * 0.5f; P[2 * n + 1] = my - h * 0.5f; Q[2 * n] = ox - w * 0.5f; Q[2 * n + 1] = oy - h * 0.5f; n++; }
    }
    int buenos = 0; double M[4] = {1, 0, 0, 0};
    if (n >= 8) {
        uint32_t s = 12345; const float tol = 0.9f * w / 320.0f + 0.3f;
        const double freno = 0.06 * n * (double)w * w / 12; double mejor = 0;
        for (int it = 0; it < 420; it++) {      // por votación: gana el movimiento con el que está de acuerdo más imagen
            double m[4], extra = 0; s = s * 1664525u + 1013904223u; int i = (s >> 8) % n;
            if (it == 0) { if (!ant) continue; double e = exp(ant[3]); m[0] = e * cos(ant[2]); m[1] = e * sin(ant[2]); m[2] = ant[0] * w; m[3] = ant[1] * w; }      // seguir igual que antes
            else if (it < 120) { m[0] = 1; m[1] = 0; m[2] = Q[2 * i] - P[2 * i]; m[3] = Q[2 * i + 1] - P[2 * i + 1]; }                                              // solo desplazarse
            else {
                s = s * 1664525u + 1013904223u; int j = (s >> 8) % n; if (i == j) continue;
                float p[4] = {P[2 * i], P[2 * i + 1], P[2 * j], P[2 * j + 1]}, q[4] = {Q[2 * i], Q[2 * i + 1], Q[2 * j], Q[2 * j + 1]};
                if (hypotf(p[0] - p[2], p[1] - p[3]) < w * 0.25f || !ajusta(p, q, 0, 2, 0, m) || fabs(m[1]) > 0.35 || m[0] < 0.75 || m[0] > 1.33) continue;
            }
            // Los bordes del cuadro cuentan más: en medio suele estar quien patina, y lo que hay que sujetar es el fondo
            int k = 0; double v = 0; for (int r = 0; r < n; r++) {
                double x = m[0] * P[2 * r] - m[1] * P[2 * r + 1] + m[2] - Q[2 * r], y = m[1] * P[2 * r] + m[0] * P[2 * r + 1] + m[3] - Q[2 * r + 1], e = (x * x + y * y) / (tol * tol * 4);
                if (e < 1) { double px = P[2 * r] / w, py = P[2 * r + 1] / h; k++; v += (1 - 0.5 * e) * (0.7 + 2.2 * (px * px + py * py)); }
            }
            if (ant) { double dx = m[2] / w - ant[0], dy = m[3] / w - ant[1]; extra = 0.12 * n / (1 + (dx * dx + dy * dy) * 4000); }
            v += extra - n * (fabs(m[1]) + fabs(m[0] - 1)) * 1.5;
            if (v > mejor && k >= 6) { mejor = v; buenos = k; memcpy(M, m, sizeof M); }
        }
        float W[MAXP];
        for (int it = 0; it < 6 && buenos >= 6; it++) {
            for (int r = 0; r < n; r++) { double x = M[0] * P[2 * r] - M[1] * P[2 * r + 1] + M[2] - Q[2 * r], y = M[1] * P[2 * r] + M[0] * P[2 * r + 1] + M[3] - Q[2 * r + 1], e = (x * x + y * y) / (tol * tol * 4); W[r] = e < 1 ? (float)((1 - e) * (1 - e)) : 0; }
            double m[4]; if (ajusta(P, Q, W, n, freno, m)) memcpy(M, m, sizeof M);
        }
    }
    for (int l = 0; l < NIV; l++) { free(A[l].p); free(B[l].p); }
    if (buenos < 10 || buenos * 4 < n) return 0;
    out[0] = (float)(M[2] / w); out[1] = (float)(M[3] / w); out[2] = (float)atan2(M[1], M[0]); out[3] = (float)(0.5 * log(M[0] * M[0] + M[1] * M[1]));
    return buenos;
}

/// Camino más suave posible sin apartarse más de b[i] del de verdad: minimiza saltos, cambios de velocidad y tirones (ADMM con matriz en banda)
static void camino(const double *c, const double *b, int n, double w1, double w2, double w3, double l, double *p) {
    enum { B = 3 }; if (n < 5) { memcpy(p, c, sizeof(double) * n); return; }
    double *A = calloc((size_t)n * (B + 1), sizeof(double)), *z = malloc(sizeof(double) * n * 3), *u = z + n, *r = z + 2 * n;   // A[i][k]: fila i, columna i − k
    #define SUMA(K, w, ...) { const double d[] = __VA_ARGS__; for (int i = 0; i + K < n; i++) for (int s = 0; s <= K; s++) for (int t = 0; t <= s; t++) A[(i + s) * (B + 1) + (s - t)] += w * d[s] * d[t]; }
    SUMA(1, w1, {-1, 1}) SUMA(2, w2, {1, -2, 1}) SUMA(3, w3, {-1, 3, -3, 1})
    double ro = 0.02 * (w1 + w2 * 0.05) + l; for (int i = 0; i < n; i++) A[i * (B + 1)] += l + ro;
    for (int i = 0; i < n; i++) for (int k = i < B ? i : B; k >= 0; k--) {        // Cholesky
        double s = A[i * (B + 1) + k]; for (int q = k + 1; q <= B && i - q >= 0; q++) s -= A[i * (B + 1) + q] * A[(i - k) * (B + 1) + q - k];
        A[i * (B + 1) + k] = k ? s / A[(i - k) * (B + 1)] : sqrt(s > 1e-12 ? s : 1e-12);
    }
    memcpy(z, c, sizeof(double) * n); memset(u, 0, sizeof(double) * n);
    for (int it = 0; it < 400; it++) {
        double cambio = 0;
        for (int i = 0; i < n; i++) { double s = l * c[i] + ro * (z[i] - u[i]); for (int k = 1; k <= B && k <= i; k++) s -= A[i * (B + 1) + k] * r[i - k]; r[i] = s / A[i * (B + 1)]; }
        for (int i = n - 1; i >= 0; i--) { double s = r[i]; for (int k = 1; k <= B && i + k < n; k++) s -= A[(i + k) * (B + 1) + k] * r[i + k]; r[i] = s / A[i * (B + 1)]; }
        for (int i = 0; i < n; i++) { double v = r[i] + u[i], q = v < c[i] - b[i] ? c[i] - b[i] : v > c[i] + b[i] ? c[i] + b[i] : v; cambio = fmax(cambio, fabs(q - z[i]) / (b[i] + 1e-9)); z[i] = q; u[i] += r[i] - q; }
        if (it > 30 && cambio < 1e-4) break;
    }
    memcpy(p, r, sizeof(double) * n); for (int i = 0; i < n; i++) p[i] = p[i] < c[i] - b[i] ? c[i] - b[i] : p[i] > c[i] + b[i] ? c[i] + b[i] : p[i];
    free(A); free(z);
}
float pv_suaviza(const float *mov, const uint8_t *corte, int n, float asp, float fps, float k, float *corr) {
    if (n < 1) return 1;
    double H = 1.0 / asp, zoom = 1; k = k < 0 ? 0 : k > 1 ? 1 : k;
    double m = 0.018 + 0.115 * k, T = fps * (0.35 + 1.5 * k) / 3.14159;      // margen por lado y duración de lo que se considera temblor
    double *V = malloc(sizeof(double) * n * 12);
    for (int a = 0; a < n;) {
        int b = a + 1; while (b < n && !corte[b]) b++;
        int N = b - a; double *X = V, *S = V + 4 * n, *bo = V + 8 * n;
        // Dónde está el centro de la cámara en un mundo quieto: cada fotograma se encadena con el anterior
        double x = 0, y = 0, g = 0, e = 0;
        for (int i = 0; i < N; i++) {
            if (i) {
                const float *q = mov + 4 * (a + i); g -= q[2]; e -= q[3];
                double c = cos(g) * exp(e), s = sin(g) * exp(e); x -= c * q[0] - s * q[1]; y -= s * q[0] + c * q[1];
            }
            X[i] = x; X[n + i] = y; X[2 * n + i] = g; X[3 * n + i] = e;
        }
        double w2 = T * T * T * T, w1 = T * T * 0.35, w3 = 0;
        for (int d = 0; d < 4; d++) {
            for (int i = 0; i < N; i++) bo[i] = d == 0 ? m * 0.80 * exp(X[3 * n + i]) : d == 1 ? m * 0.80 * H * exp(X[3 * n + i]) : d == 2 ? m * 0.55 : m * 0.25;
            camino(X + d * n, bo, N, w1, w2, w3, 1, S + d * n);
        }
        for (int i = 0; i < N; i++) {
            // De lo que se ve a donde debería verse, en coordenadas del fotograma
            double dg = X[2 * n + i] - S[2 * n + i], de = X[3 * n + i] - S[3 * n + i], c = cos(-S[2 * n + i]) * exp(-S[3 * n + i]), s = sin(-S[2 * n + i]) * exp(-S[3 * n + i]), px = X[i] - S[i], py = X[n + i] - S[n + i];
            double tx = c * px - s * py, ty = s * px + c * py; float *o = corr + 4 * (a + i); o[0] = (float)tx; o[1] = (float)ty; o[2] = (float)dg; o[3] = (float)de;
            // Ampliación justa para que las cuatro esquinas del cuadro caigan dentro de la imagen
            double ci = cos(-dg) * exp(-de), si = sin(-dg) * exp(-de);
            for (int q = 0; q < 4; q++) {
                double ex = q & 1 ? 0.5 : -0.5, ey = q & 2 ? 0.5 * H : -0.5 * H, z0 = 1, z1 = 3;
                for (int t = 0; t < 18; t++) { double z = (z0 + z1) / 2, u = ex / z - tx / 1, v = ey / z - ty / 1, fx = ci * u - si * v, fy = si * u + ci * v; if (fabs(fx) <= 0.5 && fabs(fy) <= 0.5 * H) z1 = z; else z0 = z; }
                if (z1 > zoom && z1 < 2.99) zoom = z1;
            }
        }
        a = b;
    }
    free(V); return (float)zoom;
}

// MARK: Sonido VX1000
typedef struct { double b0, b1, b2, a1, a2, x1, x2, y1, y2; } Biq;
/// 0 quita agudos, 1 quita graves, 2 realza una zona, 3 escalón de graves, 4 escalón de agudos
static Biq biq(int t, double f, double q, double db, double fs) {
    if (f > fs * 0.49) f = fs * 0.49;
    double w = 2 * M_PI * f / fs, c = cos(w), al = sin(w) / (2 * q), A = pow(10, db / 40), a0 = 1, sq = 2 * sqrt(A) * al; Biq r = {0};
    switch (t) {
        case 0: a0 = 1 + al; r.b0 = r.b2 = (1 - c) / 2; r.b1 = 1 - c; r.a1 = -2 * c; r.a2 = 1 - al; break;
        case 1: a0 = 1 + al; r.b0 = r.b2 = (1 + c) / 2; r.b1 = -(1 + c); r.a1 = -2 * c; r.a2 = 1 - al; break;
        case 2: a0 = 1 + al / A; r.b0 = 1 + al * A; r.b1 = -2 * c; r.b2 = 1 - al * A; r.a1 = -2 * c; r.a2 = 1 - al / A; break;
        case 3: a0 = (A + 1) + (A - 1) * c + sq; r.b0 = A * ((A + 1) - (A - 1) * c + sq); r.b1 = 2 * A * ((A - 1) - (A + 1) * c); r.b2 = A * ((A + 1) - (A - 1) * c - sq); r.a1 = -2 * ((A - 1) + (A + 1) * c); r.a2 = (A + 1) + (A - 1) * c - sq; break;
        default: a0 = (A + 1) - (A - 1) * c + sq; r.b0 = A * ((A + 1) + (A - 1) * c + sq); r.b1 = -2 * A * ((A - 1) + (A + 1) * c); r.b2 = A * ((A + 1) + (A - 1) * c - sq); r.a1 = 2 * ((A - 1) - (A + 1) * c); r.a2 = (A + 1) - (A - 1) * c - sq; break;
    }
    r.b0 /= a0; r.b1 /= a0; r.b2 /= a0; r.a1 /= a0; r.a2 /= a0; return r;
}
static inline double pasa(Biq *q, double x) { double y = q->b0 * x + q->b1 * q->x1 + q->b2 * q->x2 - q->a1 * q->y1 - q->a2 * q->y2; q->x2 = q->x1; q->x1 = x; q->y2 = q->y1; q->y1 = y; return y; }

/// Volumen que se oye (graves descontados y presencia realzada), sin contar silencios
static double volumen(const float *x, int n, float fs) {
    Biq a = biq(1, 90, 0.7, 0, fs), b = biq(4, 1700, 0.7, 4, fs); int W = (int)(fs * 0.1), m = 0; double *e = malloc(sizeof(double) * (n / W + 1)), s = 0, mx = 0;
    for (int i = 0; i < n; i++) { double v = pasa(&b, pasa(&a, x[i])); s += v * v; if ((i + 1) % W == 0) { e[m++] = s / W; mx += s / W; s = 0; } }
    double r = 0; int c = 0; if (m) mx /= m; for (int i = 0; i < m; i++) if (e[i] > mx * 0.02) { r += e[i]; c++; }
    free(e); return c ? sqrt(r / c) : 0;
}
void pv_sonido_vx(float *x, int n, float fs, float k, float ruido, float golpe) {
    if (n < 8 || k <= 0.001f) return;
    const double k1 = k > 1 ? 1 : k, antes = volumen(x, n, fs);
    // Nivel del rodar: lo normal del clip, sin contar silencios ni golpes. Todo lo demás se mide contra él, así responde igual en un clip flojo que en uno fuerte
    int W = (int)(fs * 0.05), nb = n / W; double ref = 0.02;
    if (nb > 0) {
        enum { C = 120 }; int h[C] = {0}; for (int i = 0; i < nb; i++) { double e = 1e-12; for (int j = 0; j < W; j++) e += (double)x[i * W + j] * x[i * W + j]; int d = (int)(-10 * log10(e / W)); h[d < 0 ? 0 : d >= C ? C - 1 : d]++; }
        int tot = 0, ac = 0, m = 40; for (int d = 0; d < 75; d++) tot += h[d]; for (int d = 0; d < 75; d++) { ac += h[d]; if (ac * 2 >= tot && tot) { m = d; break; } } ref = pow(10, -m / 20.0);
    }
    const double g0 = pow(0.02 / (ref < 1e-4 ? 1e-4 : ref), k1);
    // 1. El micro de la cámara: poco cuerpo y mucha presencia
    Biq f[] = { biq(1, 30 + 140 * k, 0.70, 0, fs), biq(3, 390, 0.75, -5.5 * k, fs), biq(2, 620, 1.3, 2.0 * k, fs), biq(2, 4600, 1.1, 5.5 * k, fs) };
    const int NF = sizeof f / sizeof *f;
    Biq gra = biq(0, 360, 0.6, 0, fs), agu = biq(1, 5400, 0.6, 0, fs);
    double tope = 20000 - 4900 * (k1 < 0.35 ? k1 / 0.35 : 1); static const double Q[4] = {0.5098, 0.6013, 0.9000, 2.5629}; Biq c1[4], c2[4];
    for (int i = 0; i < 4; i++) { c1[i] = biq(0, tope, Q[i], 0, fs); c2[i] = c1[i]; }
    // El rebote del suelo y del cuerpo de la cámara: ecos muy cortos que alargan cada golpe
    static const double RT[6] = {0.0047, 0.0071, 0.0103, 0.0139, 0.0177, 0.0223}; double *eco[6]; int en[6], ep[6] = {0}; double elp[6] = {0};
    for (int j = 0; j < 6; j++) { en[j] = (int)(RT[j] * fs) + 1; eco[j] = calloc(en[j], sizeof(double)); }
    Biq re1 = biq(1, 480, 0.7, 0, fs), re2 = biq(0, 4200, 0.7, 0, fs);
    // 2. Se mira un poco por delante para que el golpe entre entero
    const int L = (int)(fs * 0.0015) + 1; double *ret = calloc(L, sizeof(double)); int rp = 0;
    #define COEF(seg) (1 - exp(-1 / (fs * (seg))))
    const double ra = COEF(0.0004), rb = COEF(0.014), la = COEF(0.05), lb = COEF(0.16), aa = COEF(0.003), ab = COEF(0.50), sa = COEF(0.004);
    double rap = 0, len = 0, agc = 0, hs = 0, gs = 1, r1 = 0, r2 = 0, fase = 0; uint32_t s = 22222;
    float *y = malloc(sizeof(float) * n); const int cola = L;
    for (int i = 0; i < n + cola; i++) {
        double v = i < n ? x[i] * g0 : 0; for (int j = 0; j < NF; j++) v = pasa(f + j, v);
        double a = fabs(v); rap += (a - rap) * (a > rap ? ra : rb); len += (a - len) * (a > len ? la : lb);
        // Cuánto de golpe hay ahora: lo rápido contra lo que venía sonando
        double h = (20 * log10((rap + 1e-6) / (len + 1e-3)) - 5) / 11; h = h < 0 ? 0 : h > 1 ? 1 : h; hs += (h - hs) * (h > hs ? 0.2 : sa);
        // Los golpes sueltan los graves y se llenan de presencia; el rodar queda más oscuro y seco
        double g = pasa(&gra, v), t = pasa(&agu, v), m = v - g - t; v = m * pow(10, 1.5 * k * hs * golpe / 10) + g * pow(10, -k * (1.0 + 15.0 * hs) / 20) + t * pow(10, k * (-10.5 + 11.0 * hs * (0.6 + 0.8 * golpe)) / 20);
        // Rebote
        double q = pasa(&re2, pasa(&re1, v)), w = 0; for (int j = 0; j < 6; j++) { double o = eco[j][ep[j]]; elp[j] += (o - elp[j]) * 0.55; eco[j][ep[j]] = q + elp[j] * 0.60 * (j & 1 ? -1 : 1); if (++ep[j] == en[j]) ep[j] = 0; w += j & 2 ? -o : o; }
        v += w * 0.12 * k;
        // 3. Limitador de la entrada: baja el golpe entero sin comerse el chasquido y suelta enseguida, por eso se oye tanto lo que viene detrás
        double u = 0.055, gl = rap > u ? pow(rap / u, -0.52 * k1) : 1; gs += (gl - gs) * (gl < gs ? 0.12 : COEF(0.022));
        // Control automático de volumen: tras un golpe fuerte todo se agacha y tarda medio segundo en volver
        agc += (a * gl - agc) * (a * gl > agc ? aa : ab); double ga = agc > 0.05 ? pow(agc / 0.05, -0.34 * k1) : 1;
        double z = ret[rp]; ret[rp] = v; if (++rp == L) rp = 0; v = z * gs * ga;
        // 4. Saturación de la entrada, solo en lo más alto, y soplido y motor de la cinta
        v += 0.05 * k1 * v * v / (0.12 + fabs(v)); double al = 0.30; v = fabs(v) < al ? v : copysign(al + 0.16 * tanh((fabs(v) - al) / 0.16), v);
        s = s * 1664525u + 1013904223u; double wn = (double)(int32_t)s / 2147483648.0; r1 += (wn - r1) * 0.45; r2 += (r1 - r2) * 0.02; fase += 2 * M_PI * 150 / fs; if (fase > 2 * M_PI) fase -= 2 * M_PI;
        v += ruido * k1 * (0.0034 * (r1 - r2) + 0.0005 * sin(fase) + 0.0003 * sin(fase * 7.98)) * ga;
        // 5. Cinta a 32 kHz y 12 bits: corte seco y escalones más gordos cuanto más fuerte suena
        for (int j = 0; j < 4; j++) v = pasa(c1 + j, v);
        double am = fabs(v) * 65536; if (k1 > 0.2 && am >= 512) { int e; frexp(am, &e); double p = ldexp(1, e - 9); v = copysign(floor(am / p + 0.5) * p / 65536, v); }
        for (int j = 0; j < 4; j++) v = pasa(c2 + j, v);
        if (i >= cola) y[i - cola] = (float)v;
    }
    // Mismo volumen que tenía el clip: el cambio es de carácter, no de fuerza
    double ahora = volumen(y, n, fs), g = ahora > 1e-7 && antes > 1e-7 ? antes / ahora : 1; g = g > 8 ? 8 : g < 0.1 ? 0.1 : g;
    for (int i = 0; i < n; i++) { double v = y[i] * g; x[i] = (float)(fabs(v) < 0.8 ? v : copysign(0.8 + 0.18 * tanh((fabs(v) - 0.8) / 0.18), v)); }
    for (int j = 0; j < 6; j++) free(eco[j]);
    free(ret); free(y);
}
