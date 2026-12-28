# VX1000 nuevo: la referencia de lo que lleva la app
Prototipo en Python que vio el usuario el 28-12-2026. Desde la 0.9.3 está en la app (`Vx.metal` y `pv_sonido_vx` en `Nucleo.c`); esto queda como referencia. `python3 prueba.py entrada.mp4 salida.mp4` lo aplica entero.

- `vx.py`: la imagen. `escena(f)` se calcula una vez por clip; `vx(f, E, noche, quem, cal, res, fil, esc)` pinta.
- `compacto.py`: el sonido. **El elegido es «el sonido 2»: `igual(x, compacto(x, 2.1, 1.5, 1.0))`.** `cinta.py` trae la detección de golpes que usa.
- `img.js`: medidas de imagen (bordes, luz, neutros, textura), iguales para la cinta en el navegador y para lo nuestro en node.

## Imagen, por orden
1. Deshacer el revelado del móvil por zonas (filtro guiado sobre el logaritmo de la luz).
2. Balance cálido, piel sujeta, azulado del asfalto fuera, cielo a lavanda, verdes a oliva, rojos hondos, grises cálidos.
3. Codo y recorte por canal. **Sin halo ni reflejo.** Negros algo levantados de día.
4. `fil`: rojo y azul corridos menos de una línea respecto al verde: filos rojos y verdes finos.
5. `esc`: de cada dos líneas, una sale casi copiada de la vecina: diagonales en escalera. Es lo que más parecido da.
6. Cinta: filo fino, color con 4 veces menos detalle, grano; unas 540 líneas en el lado corto.

`noche` va de 0 a 1. La detección automática fallaba en 2 de 13 clips: en la app, mejor con los preajustes.

## Medido en cinta
YouTube: qxgdjzeaDmI (referencia del usuario), AmTpCId8syE, uB7dG26ZC1o, vbxgMFQfJ5Q, GrcbCkfrPIU, cgiFHll1tBk, 3KoUcq-Hx-4.
Ancho de borde en líneas de 480 (percentiles 10/25/50): horizontal 1,03/1,57/2,6; vertical 0,94/1,31/2,13. Luz 45/56/88/131/203/254/255. Saturación ~0,32. Neutros respecto a la luz: R +2..7, G −1..−2,5, B −2..−8.

## Sonido: lo que no vale (dicho por el usuario)
- Copiar la curva de la cinta: «plano», «micro malo», «hueco».
- Añadir a cada golpe un tono con la resonancia de la tabla: «como si abriese una botella». Nada de sonidos sintéticos.
- Suavizar el rodar de quien graba: se lleva también el patín de quien sale en imagen. Son las mismas frecuencias en una sola grabación. **Descartado.**
- Muestras a distinto volumen: engañan. Siempre a volumen igual.
