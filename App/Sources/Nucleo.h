// Cálculo puro en C, sin nada de Apple: el mismo código servirá en Android y en el navegador, y se prueba en cualquier ordenador.
#ifndef NUCLEO_H
#define NUCLEO_H
#include <stdint.h>
#include <stddef.h>

/// Suma de control de los .zip. Se empieza con 0 y se va pasando el resultado anterior
uint32_t pv_crc32(uint32_t crc, const uint8_t *p, size_t n);

#endif
