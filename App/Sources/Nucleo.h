// Cálculo puro en C, sin nada de Apple: el mismo código servirá en Android y en el navegador, y se prueba en cualquier ordenador.
#ifndef NUCLEO_H
#define NUCLEO_H
#include <stdint.h>
#include <stddef.h>

/// Suma de control de los .zip. Se empieza con 0 y se va pasando el resultado anterior
uint32_t pv_crc32(uint32_t crc, const uint8_t *p, size_t n);

// Estabilizar. Medidas en fracción del ancho de la imagen, ángulos en radianes, escala en logaritmo; el giro y la escala son alrededor del centro.
/// Cómo se ha movido la imagen de a a b (grises de w × h): x, y, giro, escala. Devuelve cuántos puntos están de acuerdo (0: no se sabe)
/// ant: lo que se movió el fotograma anterior (o 0): sirve para desempatar cuando el fondo tiene poco detalle
int pv_mueve(const uint8_t *a, const uint8_t *b, int w, int h, const float *ant, float out[4]);
/// Camino suave. mov: n × 4, lo que se movió cada fotograma respecto al anterior (el primero, ceros) · corte[i] ≠ 0: ahí empieza otro plano
/// asp: ancho / alto · k: intensidad de 0 a 1 · corr: n × 4, cómo hay que mover cada fotograma · devuelve cuánto hay que ampliar para que no se vean los bordes
float pv_suaviza(const float *mov, const uint8_t *corte, int n, float asp, float fps, float k, float *corr);

/// Sonido de la Sony DCR-VX1000 sobre n muestras en mono a fs. k: intensidad (1 es lo medido; hasta 1,6 más marcado) · ruido: soplido de la cinta (0 a 1) · golpe: cuánto saltan los golpes (0 a 1)
/// Medido en cintas de verdad y en la misma maniobra grabada con la cámara (ver ESTADO.md). Sale al mismo volumen que entra
void pv_sonido_vx(float *x, int n, float fs, float k, float ruido, float golpe);

#endif
