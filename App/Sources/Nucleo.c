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

// «El sonido 2» del prototipo (tools/vx1000/compacto.py): tres bandas comprimidas, el golpe por delante y algo de saturación en paralelo.
// Todo va por trozos sobre el mismo sitio: un clip de diez minutos no gasta más memoria que uno de diez segundos.
#define DB2(x) exp((x) * 0.11512925464970228)      /* de decibelios a veces */
static int menor(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); }
/// La de en medio de las que pasan de corte
static double mediana(const double *v, int n, double corte, double si_no) {
    double *o = malloc(sizeof(double) * (n + 1)); int m = 0; for (int i = 0; i < n; i++) if (v[i] > corte) o[m++] = v[i];
    qsort(o, m, sizeof(double), menor); double r = m ? (m & 1 ? o[m / 2] : (o[m / 2 - 1] + o[m / 2]) / 2) : si_no; free(o); return r;
}
/// Deja pasar de f1 a f2. orden 1 usa un filtro; orden 2, dos
static void banda(Biq *q, int orden, double f1, double f2, double fs) {
    if (f2 > fs * 0.49) f2 = fs * 0.49;
    double K = 2 * fs, w1 = K * tan(M_PI * f1 / fs), w2 = K * tan(M_PI * f2 / fs), bw = w2 - w1, w0 = w1 * w2;
    for (int i = 0; i < orden; i++) {
        double a1 = bw, a0 = w0;       // s² + a1·s + a0
        if (orden == 2) {
            // polos de s² − p·bw·s + w0 = 0, con p = e^(j·3π/4)
            double pr = -M_SQRT1_2 * bw, pi = M_SQRT1_2 * bw, dr = pr * pr - pi * pi - 4 * w0, di = 2 * pr * pi, md = sqrt(dr * dr + di * di), sr = sqrt((md + dr) / 2 > 0 ? (md + dr) / 2 : 0), si = copysign(sqrt((md - dr) / 2 > 0 ? (md - dr) / 2 : 0), di);
            double x = (pr + (i ? -sr : sr)) / 2, y = (pi + (i ? -si : si)) / 2; a1 = -2 * x; a0 = x * x + y * y;
        }
        double d = K * K + a1 * K + a0; Biq r = {0}; r.b0 = bw * K / d; r.b2 = -r.b0; r.a1 = (2 * a0 - 2 * K * K) / d; r.a2 = (K * K - a1 * K + a0) / d; q[i] = r;
    }
}
/// Compresor: ref es lo que suena normalmente en esa banda
typedef struct { double pend, at, rl, um, sube, ms, ref, pot, g; } Comp;
static Comp comp(double ratio, double at, double rl, double um, double sube, double fs) { Comp c = {1 - 1 / ratio, 1 - exp(-1 / (fs * at)), 1 - exp(-1 / (fs * rl)), um, sube, 1 - exp(-1 / (fs * 0.006)), 0, 0, 0}; return c; }
static inline double nivel(Comp *c, double m) { c->pot += (m * m - c->pot) * c->ms; return 4.342944819032518 * log(c->pot + 1e-11); }
static inline double gana(Comp *c, double m) {
    double n = nivel(c, m) - c->ref, o = n - c->um, q = o < -3 ? 0 : o > 3 ? o : (o + 3) * (o + 3) / 12, g = -q * c->pend; if (g < -5) g = -5;
    if (c->sube > 0 && n < -3 && n > -26) g += (n < -15 ? 12 : -n - 3) * c->sube;
    c->g += (g - c->g) * (g < c->g ? c->at : c->rl); return DB2(c->g);
}

/// Transformada de Fourier de 1024 puntos
static void fft(double *re, double *im, const double *c, const double *s) {
    enum { N = 1024 };
    for (int i = 1, j = 0; i < N; i++) { int b = N >> 1; for (; j & b; b >>= 1) j ^= b; j ^= b; if (i < j) { double x = re[i]; re[i] = re[j]; re[j] = x; x = im[i]; im[i] = im[j]; im[j] = x; } }
    for (int l = 2; l <= N; l <<= 1) for (int i = 0; i < N; i += l) for (int k = 0; k < l / 2; k++) {
        int a = i + k, b = a + l / 2, w = k * (N / l); double x = re[b] * c[w] - im[b] * s[w], y = re[b] * s[w] + im[b] * c[w]; re[b] = re[a] - x; im[b] = im[a] - y; re[a] += x; im[a] += y;
    }
}
/// Dónde hay golpes (la tabla contra el suelo): un salto de 9 dB entre 800 Hz y 9 kHz. Devuelve la muestra en la que empieza cada uno
static int *golpes(const float *x, int n, int ch, double fs, int *cuantos) {
    enum { N = 1024 }; const double H = fs * 0.005; int T = n > N ? (int)((n - N) / H) : 0, ne = 0; int *ev = malloc(sizeof(int) * (T / 20 + 2)); *cuantos = 0;
    if (T < 20) return ev;
    double *hf = malloc(sizeof(double) * T * 2), *tot = hf + T, w[N], cs[N], sn[N], re[N], im[N]; const int a = (int)lrint(200 * N / fs), b = (int)lrint(793.7 * N / fs), z = (int)lrint(8944.3 * N / fs);
    for (int i = 0; i < N; i++) { cs[i] = cos(2 * M_PI * i / N); sn[i] = -sin(2 * M_PI * i / N); w[i] = 0.5 - 0.5 * cs[i]; }
    for (int t = 0; t < T; t += 2) {        // dos trozos de una vez: uno en la parte real y otro en la imaginaria
        int o0 = (int)(t * H), o1 = (int)((t + 1) * H); if (o1 + N > n) o1 = o0;
        for (int i = 0; i < N; i++) { int p = (o0 + i) * ch, q = (o1 + i) * ch; re[i] = w[i] * (ch == 2 ? (x[p] + x[p + 1]) * 0.5 : x[p]); im[i] = w[i] * (ch == 2 ? (x[q] + x[q + 1]) * 0.5 : x[q]); }
        fft(re, im, cs, sn); double s0 = 0, s1 = 0, g0 = 0, g1 = 0;
        for (int k = a; k < z; k++) {
            double r = re[k], i = im[k], u = re[N - k], v = im[N - k], p0 = ((r + u) * (r + u) + (i - v) * (i - v)) / 4, p1 = ((i + v) * (i + v) + (r - u) * (r - u)) / 4;
            s0 += p0; s1 += p1; if (k >= b) { g0 += p0; g1 += p1; }
        }
        const double e = 1.0 / N / N; tot[t] = 10 * log10(s0 * e + 1e-13); hf[t] = g0 * e + 1e-13; if (t + 1 < T) { tot[t + 1] = 10 * log10(s1 * e + 1e-13); hf[t + 1] = g1 * e + 1e-13; }
    }
    double m0 = pow(10, mediana(tot, T, -90, 200) / 10); int ult = -1000;
    for (int t = 12; t < T - 6; t++) {
        if (t - ult < 24) continue;
        int p = t > 27 ? t - 27 : 0; double pre = 0; for (int i = p; i < t - 3; i++) pre += hf[i]; pre /= t - 3 - p;
        if (hf[t] > pre * 7.943282 && hf[t] > m0) { int m = t; for (int i = t + 1; i < t + 4; i++) if (hf[i] > hf[m]) m = i; ult = m; ev[ne++] = (int)(m * H) + N / 2 - (int)(0.006 * fs); }
    }
    free(hf); *cuantos = ne; return ev;
}

/// Reparte el sonido en tres bandas que suman exactamente el original, sin mover nada en el tiempo (ida y vuelta, mirando un poco por delante)
enum { TROZO = 8192, MIRA = 4096 };
typedef struct { const float *x; int n, ch, leido, hay; double ancho; Biq hp[2], ms, l1[2][2], l2[2][2]; double y[2][TROZO + MIRA], a[2][TROZO + MIRA], b[2][TROZO + MIRA], lo[2][TROZO], me[2][TROZO], hi[2][TROZO]; } Bandas;
static Bandas *bandas(const float *x, int n, int ch, double fs, double k) {
    Bandas *s = calloc(1, sizeof(Bandas)); s->x = x; s->n = n; s->ch = ch; s->ancho = 1 - 0.38 * k > 0 ? 1 - 0.38 * k : 0;
    double w = tan(M_PI * 260 / fs); s->ms.b0 = 1 / (1 + w); s->ms.b1 = -s->ms.b0; s->ms.a1 = (w - 1) / (1 + w);
    for (int c = 0; c < 2; c++) { s->hp[c] = biq(1, 48, M_SQRT1_2, 0, fs); for (int j = 0; j < 2; j++) { s->l1[c][j] = biq(0, 210, M_SQRT1_2, 0, fs); s->l2[c][j] = biq(0, 2600, M_SQRT1_2, 0, fs); } }
    return s;
}
/// Prepara las siguientes TROZO muestras. Lo que lee ya no lo vuelve a mirar: se puede escribir encima
static void sigueBandas(Bandas *s) {
    int ini = s->hay; if (ini) { for (int c = 0; c < s->ch; c++) { memmove(s->y[c], s->y[c] + TROZO, sizeof(double) * MIRA); memmove(s->a[c], s->a[c] + TROZO, sizeof(double) * MIRA); memmove(s->b[c], s->b[c] + TROZO, sizeof(double) * MIRA); } ini = MIRA; }
    for (int i = ini; i < TROZO + MIRA; i++, s->leido++) {
        double v[2] = {0}; if (s->leido < s->n) for (int c = 0; c < s->ch; c++) v[c] = s->x[s->leido * s->ch + c];
        for (int c = 0; c < s->ch; c++) v[c] = pasa(&s->hp[c], v[c]);
        if (s->ch == 2) { double M = (v[0] + v[1]) / 2, S = pasa(&s->ms, (v[0] - v[1]) / 2) * s->ancho; v[0] = M + S; v[1] = M - S; }     // el centro firme: los lados bajan y no llevan graves
        for (int c = 0; c < s->ch; c++) { s->y[c][i] = v[c]; s->a[c][i] = pasa(&s->l1[c][0], v[c]); s->b[c][i] = pasa(&s->l2[c][0], v[c]); }
    }
    s->hay = 1;
    for (int c = 0; c < s->ch; c++) {
        Biq p = s->l1[c][1], q = s->l2[c][1];
        for (int i = TROZO + MIRA - 1; i >= 0; i--) { double l = pasa(&p, s->a[c][i]), m = pasa(&q, s->b[c][i]); if (i < TROZO) { s->lo[c][i] = l; s->hi[c][i] = s->y[c][i] - m; s->me[c][i] = m - l; } }
    }
}
/// Volumen como lo percibe el oído (sonios): ni manda solo el golpe ni solo el rodar
typedef struct { Biq q[2][2]; double s, ac; int i, W, m, ch; } Oido;
static Oido oido(int ch, double fs) { Oido o = {0}; o.ch = ch; o.W = (int)(fs * 0.05); for (int c = 0; c < 2; c++) banda(o.q[c], 2, 180, 9000, fs); return o; }
static inline void oye(Oido *o, const double *v) { double m = 0; for (int c = 0; c < o->ch; c++) m += pasa(&o->q[c][1], pasa(&o->q[c][0], v[c])); m /= o->ch; o->s += m * m; if (++o->i == o->W) { o->ac += pow(o->s / o->W, 0.3); o->m++; o->i = 0; o->s = 0; } }
static double sonoro(const Oido *o) { return 10 / 0.3 * log10((o->m ? o->ac / o->m : o->i ? pow(o->s / o->i, 0.3) : 0) + 1e-9); }
/// Limitador que ve venir el pico y baja entero, sin aplastarlo. Si `escribe`, deja el resultado en x; si no, solo dice cómo de fuerte sonaría
static double limita(float *x, int n, int ch, double fs, double z, double t, int escribe) {
    int la = (int)(fs * 0.002), ini = 0, fin = 0; double *m = malloc(sizeof(double) * la * 2), rl = 1 - exp(-1 / (fs * 0.05)), g = 1, suma = 0; int *d = malloc(sizeof(int) * (la + 1)); double *dv = m + la; Oido o = oido(ch, fs);
    #define TOPE(I) ({ double p_ = 0; for (int c = 0; c < ch; c++) { double v_ = fabs(x[(I) * ch + c]) * z; if (v_ > p_) p_ = v_; } p_ > t ? t / p_ : 1.0; })
    #define METE(I) { double e_ = TOPE(I); while (fin > ini && dv[(fin - 1) % la] >= e_) fin--; dv[fin % la] = e_; d[fin % la] = (I); fin++; }
    for (int i = 0; i < la - 1 && i < n; i++) METE(i)
    for (int i = 0; i < n; i++) {
        if (i + la - 1 < n) METE(i + la - 1)
        while (d[ini % la] < i) ini++;
        double p = dv[ini % la]; g = p < g ? p : g + (p - g) * rl;
        if (i == 0) { for (int j = 0; j < la; j++) m[j] = g; suma = g * la; } else { suma += g - m[i % la]; m[i % la] = g; }
        double k = suma / la * z, v[2]; for (int c = 0; c < ch; c++) { v[c] = x[i * ch + c] * k; v[c] = v[c] > t ? t : v[c] < -t ? -t : v[c]; }
        if (escribe) for (int c = 0; c < ch; c++) x[i * ch + c] = (float)v[c]; else oye(&o, v);
    }
    #undef METE
    #undef TOPE
    free(m); free(d); return escribe ? 0 : sonoro(&o);
}
/// x: n muestras de cada canal, intercaladas. k: cuánto se nota (1 es lo elegido); golpe: cuánto se adelanta el golpe (0,5 es lo elegido)
void pv_sonido_vx(float *x, int n, int ch, float fs0, float k0, float golpe) {
    if (n < 8 || k0 <= 0.001f || ch < 1 || ch > 2) return;
    const double fs = fs0, k = k0, cuerpo = 2.1 * k, frente = 1.5 * k, denso = k, gk = 2 * golpe; double v[2] = {0};
    Oido o = oido(ch, fs); double pico = 0; for (int i = 0; i < n; i++) { for (int c = 0; c < ch; c++) { v[c] = x[i * ch + c]; if (fabs(v[c]) > pico) pico = fabs(v[c]); } oye(&o, v); }
    if (pico < 1e-5) return;       // silencio
    const double antes = sonoro(&o); int ne; int *ev = golpes(x, n, ch, fs, &ne);
    // Qué es lo normal en cada banda
    Comp C[3] = {comp(1 + 3 * denso, 0.006, 0.11, 3, 0, fs), comp(1 + 2 * denso, 0.004, 0.16, 6, 0.12 * denso, fs), comp(1 + 1.6 * denso, 0.003, 0.09, 7, 0.12 * denso, fs)};
    const int P = (int)(fs * 0.005), P2 = (int)(fs * 0.01); double *R = malloc(sizeof(double) * (n / P + 2) * 3); int nr = 0; const double mc = 1.0 / ch;
    Bandas *B = bandas(x, n, ch, fs, k); Comp D[3]; memcpy(D, C, sizeof C);
    for (int i = 0; i < n; i++) {
        int j = i % TROZO; if (j == 0) sigueBandas(B);
        double s[3] = {0}; for (int c = 0; c < ch; c++) { s[0] += B->lo[c][j]; s[1] += B->me[c][j]; s[2] += B->hi[c][j]; }
        for (int b = 0; b < 3; b++) { double m = s[b] * mc; D[b].pot += (m * m - D[b].pot) * D[b].ms; }
        if (i % P == 0) { for (int b = 0; b < 3; b++) R[b * (n / P + 2) + nr] = 10 * log10(D[b].pot + 1e-11); nr++; }
    }
    for (int b = 0; b < 3; b++) C[b].ref = mediana(R + b * (n / P + 2), nr, -80, -50);
    free(B); B = bandas(x, n, ch, fs, k);
    // Cada banda a lo suyo, el golpe por delante y el tono
    enum { NF = 6 }; Biq f[2][NF], sb[2]; for (int c = 0; c < 2; c++) {
        f[c][0] = biq(2, 560, 0.8, -2.4 * k, fs); f[c][1] = biq(2, 125, 0.9, 2.2 * cuerpo, fs); f[c][2] = biq(2, 3300, 0.7, 2.6 * frente, fs); f[c][3] = biq(4, 10500, M_SQRT1_2, -2.5 * k, fs);
        f[c][4] = biq(0, 15200, 0.541196, 0, fs); f[c][5] = biq(0, 15200, 1.306563, 0, fs); banda(&sb[c], 1, 130, 5200, fs);
    }
    const int sub = (int)(60 * fs / 48000), dura = (int)(0.2 * fs); const double cae = 1 / (0.028 * fs), L0 = DB2(1.5 * cuerpo), H0 = DB2(2.2 * frente); int e0 = 0; double sq = 0; nr = 0;
    for (int i = 0; i < n; i++) {
        int j = i % TROZO; if (j == 0) sigueBandas(B);
        while (e0 < ne && i >= ev[e0] + dura) e0++;
        double G = 0; for (int q = e0; q < ne && ev[q] - sub <= i; q++) { int a = i - ev[q]; double w = a < 0 ? (double)(a + sub) / (sub - 1) : a < dura ? exp(-a * cae) : 0; if (w > 1) w = 1; if (w > G) G = w; }
        G *= gk; double s[3] = {0}; for (int c = 0; c < ch; c++) { s[0] += B->lo[c][j]; s[1] += B->me[c][j]; s[2] += B->hi[c][j]; }
        double gl = gana(&C[0], s[0] * mc) * L0, gm = gana(&C[1], s[1] * mc), gh = gana(&C[2], s[2] * mc) * H0, m = 0; if (G > 1e-4) { gl *= DB2(3.5 * cuerpo * G); gm *= DB2(1.5 * cuerpo * G); gh *= DB2(3 * frente * G); }
        for (int c = 0; c < ch; c++) { double y = B->lo[c][j] * gl + B->me[c][j] * gm + B->hi[c][j] * gh; for (int q = 0; q < NF; q++) y = pasa(&f[c][q], y); x[i * ch + c] = (float)y; m += pasa(&sb[c], y); }
        m *= mc; sq += m * m; if (i % P2 == 0) { R[nr++] = sq / P2; sq = 0; }
    }
    free(B); free(ev);
    // Saturación suave en paralelo: arma el sonido sin romper el golpe
    const double r = sqrt(mediana(R, nr, -1, 0) + 1e-12) * 3.2, t0 = tanh(0.15); double med[2] = {0}; for (int c = 0; c < 2; c++) banda(&sb[c], 1, 130, 5200, fs);
    for (int i = 0; i < n; i++) for (int c = 0; c < ch; c++) { double y = x[i * ch + c]; y += (tanh(pasa(&sb[c], y) / r + 0.15) - t0) * r * 0.45 * denso; x[i * ch + c] = (float)y; med[c] += y; }
    Comp F = comp(1 + 0.5 * denso, 0.012, 0.22, 8, 0, fs), Q = F; nr = 0;
    for (int i = 0; i < n; i++) { double m = 0; for (int c = 0; c < ch; c++) m += x[i * ch + c] - med[c] / n; m *= mc; Q.pot += (m * m - Q.pot) * Q.ms; if (i % P == 0) R[nr++] = 10 * log10(Q.pot + 1e-11); }
    F.ref = mediana(R, nr, -80, -50); free(R);
    // De paso, cuántas muestras hay de cada fuerza (pasos de 0,02 dB), para saber dónde poner el tope
    enum { NH = 8000 }; int *h = calloc(NH, sizeof(int));
    for (int i = 0; i < n; i++) {
        double m = 0, p = 0; for (int c = 0; c < ch; c++) { v[c] = x[i * ch + c] - med[c] / n; m += v[c]; } double g = gana(&F, m * mc);
        for (int c = 0; c < ch; c++) { v[c] *= g; x[i * ch + c] = (float)v[c]; if (fabs(v[c]) > p) p = fabs(v[c]); }
        int q = (int)((40 - 8.685889638 * log(p + 1e-9)) * 50); h[q < 0 ? 0 : q >= NH ? NH - 1 : q]++;
    }
    int q = 0; for (int s = 0, tope = (int)(n * 0.002); q < NH; q++) { s += h[q]; if (s > tope) break; }
    const double pc = DB2(40 - q / 50.0) * 1.5; free(h);
    // Mismo volumen al oído que tenía el clip, contando lo que quita el limitador
    double z = 1; for (int i = 0; i < 4; i++) { z *= DB2(antes - limita(x, n, ch, fs, z, fmin(0.89, pc * z), 0)); if (z > 60) z = 60; }
    limita(x, n, ch, fs, z, fmin(0.89, pc * z), 1);
}
