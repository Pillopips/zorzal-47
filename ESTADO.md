# zorzal-47 — estado para el siguiente chat

App nativa de iPhone para editar vídeo. En el iPhone se llama **PipsVids**; en GitHub solo el nombre clave.
Dirección: parecida a Edits (interfaz) con herramientas de CapCut, pero **seria**: película 35/16/8 mm, VHS, grano avanzado. Nada infantil (corazones, neones, pegotes); lo llamativo que tenga gracia va en «Extra».
Después: Android y navegador.

- IPA (enlace fijo): https://github.com/Pillopips/zorzal-47/releases/download/ultima/zorzal.ipa
- Se instala con Sideloadly. iOS 17 o posterior.

No hacer sin que lo pida: más efectos, más stickers ni plantillas.
Sigue sin confirmar en su iPhone: subtítulos automáticos, grabar voz, cámara de la app, fluidez con varios efectos, cuánto tarda la cámara lenta fluida, y guardar y recuperar una copia en iCloud Drive. Va a montar un vídeo entero y apuntar lo que le frene.

## Versión 0.9.3: imagen VX1000 nueva y «el sonido 2»
Falta que lo juzgue él en su iPhone con sus vídeos: del filtro dijo «supongo que mejor».
- **Imagen**: `Vx.metal` es `tools/vx1000/vx.py` paso a paso, en once pasadas pequeñas a unas 540 líneas y una final que amplía. Los pasos con logaritmos necesitan más de 8 bits: la vista previa de un proyecto con VX1000 se pinta con `ctx` y no con `ligero` (`Renderer.vista`). En iOS no basta con `outputPixelFormat`: la prueba del simulador daba otra imagen en la vista previa y en el Mac no.
- **Luz normal del clip** (`Escena.swift`): la mediana de cinco momentos del archivo original. Una por archivo, para que no cambie al mover la cámara ni al dividir el clip.
- **Mandos**: de serie es lo medido. `no` es la noche (0 a 1), sin detección automática. Las claves son nuevas (`lz no qm dr ca co ne de ru re fi en sg`) porque la escala es otra: de los proyectos viejos se conservan `ojo`, `esq`, `cuatro` y `est`. La estela de luces viene apagada: el prototipo elegido no la lleva.
- **Sonido**: `pv_sonido_vx(x, n, ch, fs, k, golpe)` es `compacto(x, 2.1, 1.5, 1.0)` + `igual`. Va por trozos: no gasta más memoria en clips largos. A 48 kHz da lo mismo que el prototipo; por eso `Media.treat` trabaja a 48 kHz cuando no hay arreglos de voz. Sin suavizar el rodar y sin tonos añadidos. Ya no hay Cinta ni Micro.
- `SonidoVX.actual` = 3: los clips con otra versión se rehacen al abrir el proyecto (`rehaceSonido`).
- Comprobar otra vez el parecido: `tools/a_glsl.py` + los `proto-….png` y `truco-vx.caf` que deja la prueba en la rama `capturas`.

## Cómo se trabaja
- Español, corto, sin jerga. Nunca soluciones de pago. Dar siempre los enlaces.
- Rama `dev`: GitHub compila y prueba (workflow «Prueba»: láminas, exportación y capturas de pantalla en la rama `capturas`). Luego `main`: compila y publica el IPA.
- Cada versión sube `MARKETING_VERSION` en `App/project.yml`.
- Probar aspectos sin iPhone: `tools/a_glsl.py` pasa los efectos de Metal a GLSL (sirve también para Android/web).
- Imágenes de prueba propias, nunca las del usuario.

## Dónde está cada cosa (`App/Sources`)
- `Copia.swift`: copias de seguridad (zip propio) y su pantalla. `Novedades.swift` + `Resources/novedades.json`: versión, novedades y aviso. `Looks.swift`: looks completos. `Fluido.swift`/`.metal` + `Resources/ModeloFluido.mlpackage`: cámara lenta fluida. `Estable.swift`: estabilizar.
- `Nucleo.c`/`.h`: cálculo puro en C, sin nada de Apple (servirá en Android y en el navegador); se prueba aquí con gcc.
- `Model.swift`: proyecto en JSON sin nada de iOS (formato para Android/web), curvas de velocidad, fotogramas clave, animaciones.
- `Catalog.swift`: efectos, transiciones, filtros, textos y sonidos, con sus valores.
- `Comun.h`, `Analogico.metal` (película, grano, cinta), `Kernels.metal` (resto). uv con Y hacia abajo.
- `Revelado.metal` (grano medido, color por tonos, piel, tono dividido, marcos), `Fugas.metal` (fugas de luz, solo como transición), `Filtros.swift` (tablas de filtros, losa de grano, texto de los marcos).
- `Resources/filtros.bin` y `.json` salen de `python3 tools/filtros.py <app-2-nativa>/nativa/Resources`; ahí se cambia la selección.
- `Renderer.swift` pinta un fotograma; `TextRender.swift` los textos; `Engine.swift` monta, reproduce y exporta; `Media.swift` importa, quita fondo, invierte, voces, ritmo, subtítulos.
- `EditorModel.swift` (acciones y deshacer), `TimelineView.swift`, `EditorView.swift`, `Panels.swift`, `Home.swift`, `Camera.swift`.
- `Prueba.swift` y `Toques/`: pruebas automáticas; no van en el IPA.

## Versión 0.9.2: sonido VX1000 rehecho (sustituido en la 0.9.3)
- El de la 0.9 sonaba «horrible» en su clip. Medido etapa a etapa: ensuciaban los **rebotes cortos** (sonaban a lata) y el **limitador brusco**, y salía en mono. **No volver a poner ecos, saturación ni reducción de bits.** Ahora solo hay curvas anchas, un volumen automático suave, soplido leve y el corte seco a 15 kHz, en estéreo.
- De tres muestras (natural, cinta, micro) eligió **cinta y micro**: están los dos (`SonidoVX.tipo`, nada es cinta y 1 es micro). Dijo «aún no simula 100 %» y pidió un último retoque: Micro sigue la curva de las cintas medidas a unos 2 dB entre 80 Hz y 5 kHz; Cinta es más oscura a propósito.
- Los proyectos con el sonido viejo (`ver` sin valor) se rehacen al abrirlos (`rehaceSonido`).
- archive.org está bloqueado en su navegador por permisos: no se pudo medir más. Si pasa un vídeo de VX1000 original, afinar con él.

## Versión 0.9.1 (pedida por el usuario tras probar la 0.9)
- **Paneles con confirmación** (`Panel.conBorrador`, `EditorModel.borrador`): lo que se toca se ve, pero no entra en el historial ni se guarda hasta el ✓; la ✕ (`descarta`) lo deja todo como al abrir. Al aceptar queda un solo paso. Tocar fuera no cierra. **Ajustar no**: quiere cada cambio en el historial.
- **«En todos» es un interruptor** (`enTodos`, `paraTodos`, `reparte`): parecía una casilla pero solo copiaba una vez, y con la película y el sonido no hacía lo que esperaba. Apagarlo devuelve a los demás lo suyo.
- **El sonido VX1000 va con el look, encendido por defecto** (`sonidoConLook`), y se apaga o ajusta en Controles → Sonido. Antes iba suelto y se quedaba puesto en clips sin look: en el vídeo que mandó, su clip «normal» también lo llevaba y por eso no notaba diferencia. En una capa de película no hay sonido: solo en clips.
- Papelera al mover cualquier elemento, Duplicar en la fila principal, y «+» solo enseña vídeos (las fotos entran por Capa).
- **Cámara lenta fluida**: la rechazó en la 0.9 («se ablanda mucho», «solo quítala si no se puede mejorar»). Lo blando venía de mezclar los dos fotogramas: ahora manda casi siempre uno y se le devuelve la nitidez (0,87 → 1,07 de la real). Vio la comparación en movimiento: «está algo mejor, quizá puedo darle algún uso». La tabla se sigue deformando cuando gira muy rápido. Enseñarle estas cosas siempre en movimiento.

## Versión 0.9
- **Botones de un clip**: delante Dividir, Ajustar, Película, Filtros y Volumen (los que dijo que más usa), luego Duplicar («no me lo escondas»), Velocidad, Eliminar, Looks, Recortar y Copiar ajustes; el resto en cuatro grupos: Aspecto, Sonido, Encuadre y Más (`Toolbar.clip` y `delGrupo` en `EditorView.swift`).
- **Estabilizar** (Encuadre): `pv_mueve` sigue unos 200 puntos entre fotogramas a 480 de lado y saca el movimiento del fondo por votación (los bordes cuentan más que el centro, donde está quien patina); `pv_suaviza` busca el camino más suave sin salirse del recorte. Lo medido se guarda en `estab-….json` y el camino se calcula al momento, así que la intensidad se mueve sin esperar. Se aplica a la imagen original antes que nada (`Renderer.quieto`): el ojo de pez va después. Hay que mover justo el fotograma que se ve: con el de al lado, tiembla. Prueba automática con un temblor conocido: de 66 a 0,1 milésimas del ancho.
- **Sonido VX1000** (Sonido, o los controles del look; desde la 0.9.1 entra con él): (lo de esta sección es de la primera versión; ver la 0.9.2) `pv_sonido_vx` en `Nucleo.c`, dentro de `audioFile` como los efectos de voz.
  - Medido en archive.org: `318100` es la misma maniobra grabada con el «VX Mic» y con una VX1000 de verdad; `Eastcrust-Video-720p` de 1:55 a 2:45 es sonido natural de cinta. Comparado con 180 clips de skate de iPhone XR (repo LightningDrop/SkateboardML). En archive.org se puede leer el audio desde el navegador con `https://archive.org/cors/<id>/<archivo>`.
  - Primera versión: el usuario dijo «me parece solo ganancia». Tenía razón: sonaba 9 dB más fuerte y la saturación aplastaba el chasquido del golpe. **Los ejemplos de sonido, siempre al mismo volumen.** De la segunda, eligió sin dudar la medida (intensidad 100), no la marcada (160). Clavar el espectro medio no basta: hay que mirar golpe, cola y rodar por separado.
  - Lo que da el carácter: golpes sin retumbe (en el móvil los graves mandan), chasquido entero (cresta 8 dB), cola más larga tras el golpe, rodar oscuro por encima de 6 kHz, volumen que se agacha y vuelve en medio segundo, y nada por encima de 15 kHz.

## Versión 0.8
- **Copia de seguridad**: un `.zip` normal sin comprimir (`copia.json`, `Proyectos/<id>/…`, `LUT/`, y en la de todo `looks.json`, `ajustes.json`, `ideas.json`). Icono de la caja en Proyectos (todo / recuperar) y «Guardar copia» en los tres puntos de cada proyecto. Al recuperar nunca se pisa nada: si es igual se salta, si es distinto entra como «(copia)». Vale también si lo han vuelto a comprimir en un ordenador. Probado con archivos de más de 4 GB. **Si un clip gana un archivo nuevo, añadirlo a `Store.usados`**: de ahí salen la limpieza y las copias.
- **Versión**: número junto a «Proyectos»; novedades de `novedades.json` (escribir ahí las de cada versión: también son las notas del release, que es lo que enseña el aviso). Se mira el release como mucho cada tres horas.
- **Looks completos**: filtro, película/cinta/grano, efectos, ajustes y marco. Botón «Looks» del clip.
- **Cámara lenta fluida**: modelo RIFE 4.17 (licencia MIT, `tools/fluido.py` lo convierte) a 640 × 384, que dice de dónde viene cada punto; la mezcla se hace a tamaño completo (hasta 1080p). Sale un vídeo con los mismos tiempos que el original y más fotogramas solo donde hacen falta, así que velocidad, curvas y sonido no cambian. Se comprobó contra fotogramas reales: kickflips de iPhone a 240 (repo LightningDrop/SkateboardML) usando uno de cada ocho; la tabla sale bien y solo se ablanda un instante cuando queda de canto. En los cortes dentro del clip no inventa nada. Interruptor en Velocidad. Comprobado en Mac con la app de verdad: 26 fotogramas de origen dan 99, sin parpadeo de brillo ni de nitidez, y el movimiento avanza parejo (antes: tres parados y un salto). La respuesta del modelo viene con relleno distinto en cada chip (`Fluido.mapa`).
- Comprobar Swift sin Mac: el compilador de `swiftwasm/swift` (releases de GitHub) hace `swiftc -frontend -parse` de todo y compila la lógica que no usa nada de Apple.

## Versión 0.6: look VX1000 (`Vx.metal`, en Película → Cinta; sustituido en la 0.9.3, solo queda la lente `century`)
La Sony DCR-VX1000 de los vídeos de skate. **Solo la cámara: el usuario no quiere ojo de pez.** Referencia principal que pasó: https://www.youtube.com/watch?v=qxgdjzeaDmI (cinta en bruto); también medidas riwKMH2zbV8 y dYCtsA22Q7U.
- Neutros medidos en la cinta (brillo: R,G,B): 24: 23,23,28 · 120: 123,117,116 · 152: 166,149,140 · 200: 217,196,177 · 232: 244,229,211. Un 5-8 % de la imagen reventada, negro en 14-21. Color con ~4 veces menos detalle en horizontal (4:1:1); luz con ~1,5 veces más filo en vertical.
- Verdes a dorado, azules a lavanda, negros granate. Tres ajustes (día, atardecer, noche) y 11 controles.
- Las subidas ampliadas con IA sirven para el color, no para la textura: borran ruido y entrelazado.

- **0.7, rehecho entero.** El usuario probó el de la 0.6: «no noto el rollito de la VX1000, solo un efecto más encima bastante suave». Clavar los neutros medidos no bastaba. Lo que da el parecido, por orden: deshacer el procesado del móvil por zonas (control «Sol duro»: lo que da el sol se quema, la sombra se cierra), blancos reventados que pasan por melocotón, verdes a oro solo donde da el sol, quitar el azulado del asfalto, poca resolución (340-620 líneas) con realce gordo y diagonales en escalera, y el cuadro 4:3.
- Son dos pasadas: `vx_ccd` (sensor y color) y `vx` (cinta). Cinco preajustes: normal, ojo de pez, 4:3, atardecer y noche.
- **Cómo juzgarlo:** siempre cara a cara con fotogramas reales al mismo tamaño, nunca en miniatura ni solo con números, y con fotos de verdad (Wikimedia Commons: skate a pleno sol, contraluz y noche).
- **Tercera versión, la que lleva la 0.7.** Simula el recorrido de la luz en luz lineal: deshacer el revelado del móvil, lente, prisma y tres CCD, balance fijo, codo y recorte por canal, gamma, detalle con corte (lo flojo se alisa, solo los bordes tienen filo) y cinta DV.
  - Respuestas del usuario al estudio: no está al 100 % convencido pero «no está mal»; menos quemado y con control para quitarlo (`quem`, «Quemado», 0 guarda las luces); arena como look aparte.
  - El tono crema/arena es balance de blancos del filmer, no de la cámara (lo dijo el usuario y se ve al comparar crews). De serie `cal` 0,42; arena 1,15 (con 1,5 se va a mostaza).
  - Medido en: GX1000 (cgiFHll1tBk, QL-vzHC-CoQ), TRY HARD (3KoUcq-Hx-4), Nueva York (Iyqf8v2-B70), Vigo en bruto (dYCtsA22Q7U). Sol neutro 247/234/201, sombra 119/117/118, cielo 143/167/215, árbol al sol 151/137/83.
  - Core Image no recorta la salida de un núcleo a su `extent` al componer: en el 4:3 salían los bordes estirados en vez de negro. Las franjas se pintan encima; lo vigila `Prueba` («franja 4:3»).
  - **0.7.1, corregido con capturas de sus clips** (skatepark de noche y con el suelo en sombra): el cielo se iba a morado, el suelo azulado a violeta y la camiseta blanca a lila. Ahora hay un balance de blancos de escena sacado del suelo (8 muestras de `b` en la mitad de abajo): si sale azulado se corrige todo el cuadro y el cielo (arriba, azul y claro) conserva parte de su azul. Una sola decisión gradual de «cielo» (`ci`); con tres umbrales bruscos salían parches.
  - **Cielos**, medidos en cintas: al anochecer 35/41/72 a 78/77/104 (oscuro y grisáceo; el móvil lo ilumina y salía azul eléctrico: `noc`), de día 154/177/220 (tono 219-228, azul lavanda, no celeste). `noc` mira cada punto, no la zona: con la zona quedaba un resplandor azul junto a los árboles iluminados.
  - Agua, piscina o pista pintada (azul casi puro, `pin`) no cuentan como suelo en sombra: un lago turquesa salía gris. Y cualquier azul profundo tiene tope de rojo y suelo de verde (`hon`) para no virar a violeta.
  - Filtro óptico delante del sensor (9 muestras, un punto de cinta): sin él la hierba y las vallas salían a rayas.
  - Él graba tanto a 30 como a 60 y exporta a 30.
  - **Probar siempre en movimiento**, no solo en fotos: el cielo azul pálido se volvía beige al girar la cámara porque se confundía con la sombra azulada (los separa el brillo). Clip de prueba: `examples/03_skateboarder.mp4` de facebookresearch/EdgeTAM.
- **Textura** medida en un original casi sin comprimir (archive.org, `Eastcrust-Video-720p`, 480p a 8,3 Mbps, etiquetado VX1000): el realce es suave (rebote 0,03-0,13) y el ruido bajo de día. En YouTube parecen el doble: no usarlo para textura. Más originales a 2K en archive.org: `end-of-the-world_2020`, `own-little-world-remaster`, `curved-universe`.
- **Estela de luces** (`vx_luz` + media por columnas): raya fina lavanda solo bajo focos sueltos; un cielo quemado no deja raya.
- **Ojo de pez** (`century`, controles «Ojo de pez» y «Esquinas negras», preajuste «VX1000 ojo de pez»): reproyecta el gran angular del móvil a radio = ángulo. El usuario lo quiere sin la exageración de la Century: 0,6 de curvatura y esquinas suaves (0,4). Comprobado con fotos reales de 13 mm de iPhone (Wikimedia Commons: skatepark, calle, vertical). No añade campo de visión, el centro crece un poco: hay que grabar en 0,5×.
- La luz que deja raya tiene que estar reventada del todo (umbral 0,985 de día): con menos, un claro entre nubes dejaba una raya falsa.

## Versión 0.5 (fallos y peticiones tras probar la 0.4)
- **Recortar clips**: el borde se enseña con filtros y efectos (`Player.showEdge`), las miniaturas van clavadas al original, el cabezal ya no salta al soltar y un clip con curva se corta sin cambiar la velocidad del resto (`SpeedMap.trim`). `rebuild` vuelve siempre a `player.time`.
- **Lo que va encima de un clip** (textos, capas, subtítulos) sigue pegado al mismo momento del vídeo al recortar o cambiar la velocidad (`EditorModel.anchored`).
- **Transiciones**: el montaje espera a que pare el dedo (`rebuild(delay:)`) y luego se enseña sola (`EditorModel.show`).
- **Velocidad** y **Ajustar** calcados a capturas de Edits del usuario: curva grande con línea que se arrastra, añadir/quitar punto, imán en 1×, plantillas solo al pedirlas; pestañas con automático, blancos, tonos, piel, estilo, ruedas, curvas (`Color.metal`) y ajustes guardados (`ajustes.json`).
- **Archivos**: `Archivos.elegir` (selector del sistema con copia). No usar `.fileImporter`: con dos en la misma pantalla solo funciona uno.
- **Fluidez**: dos fotogramas en marcha a la vez, pasos de 8 bits y tamaño que baja solo mientras se reproduce si la gráfica no llega (`Ritmo`); en pausa y al exportar, completo. En el simulador, todo puesto: de 41 a 27 ms por fotograma; en Mac, de 33 a 18.
- Pantalla completa, copiar ajustes entre clips, VHS limpio, 8 mm sin perforación (Super 8 la conserva).
- Solo se exporta en SDR: el usuario dijo que el HDR le da igual.

Por comprobar en el iPhone: que ya no haya tirones con VHS + grano + efecto + color; música desde iCloud Drive.
Sin hacer, por si lo pide: tiradores en las esquinas del recuadro del vídeo, como en Edits.

## Versión 0.3 (traído de Editor 2, que no se ha tocado)
Decidido por el usuario: selección corta de filtros, sin doble exposición en vídeo, fugas de luz solo como transiciones animadas, marcos sí. Curvas, polvo, Dream e Impreso 70: no se han traído.
- 37 filtros medidos (de 216: fuera los casi iguales entre sí y los que ensucian el vídeo comprimido) y 8 recetas (de 24), que traen su halación y su grano. Carácter en 14 y Calidez en 12. Los filtros de la 0.2 no salen, pero sus proyectos se ven igual (`Catalog.viejos`).
- Grano medido («Foto fino/medio/fuerte/B/N», ajuste Grano y recetas). Probado en vídeos reales exportados: al tamaño de foto (0,5) la compresión de redes deja el 41 %; a 1,1 el 58 % y a 2 el 70 %. Por eso en vídeo va entre 1 y 1,9. Voltear trozos de la losa dejaba costuras: se voltea entera en cada fotograma.
- Color por tonos: a qué tono pertenece cada zona se decide con el color suavizado; con el color crudo salían los bloques de la compresión.
- Marcos en un clip o en todo el vídeo (los textos y subtítulos van por encima).

Por comprobar en el iPhone: fluidez con receta + marco + grano a la vez.

## Versión 0.4 (segunda pasada al aspecto)
- «Cuidar luces» en los filtros medidos (0,5 al elegirlos): devuelve a las luces parte del brillo original, que los filtros de foto aplastaban. En KP4 el detalle en las luces pasa del 20 % al 43 % aprox. Comprimir las luces ANTES del filtro no sirve: pierde aún más.
- «Integración» en el grano medido: quita el realce digital de la cámara antes de poner el grano.
- Recetas con más carácter y distintas entre sí (factores en `tools/filtros.py`, dict `F` y `EX`); ya no son iguales a las de Editor 2.
- Fugas: cada color se satura por su cuenta; así lo blanco no se vuelve rosa.

**Aparcado:** una sola app con Foto (Editor 2) y Vídeo (PipsVids). El usuario dijo que ya lo hablaremos; no empezar sin que lo pida. Estudio: PipsVids iría como módulo aparte con sus propios sombreadores (los de Core Image se compilan distinto), Editor 2 sin modificar y con su identificador `com.pillopips.editor2` para conservar la galería; chocan solo los nombres `EditorModel` y `ShareSheet`; habría que sustituir su `UpdateChecker`.

## Versión 0.2 (primera para instalar)
Comprobado en máquina: montaje, 98 efectos y transiciones, exportar 1080p, invertir, quitar fondo en foto y vídeo (también vídeo girado), voces, silencios, ritmo, texto a voz, y en el simulador dividir, recortar, reordenar, deshacer, texto, fotogramas clave y paneles.

Por comprobar en el iPhone (aquí no se puede): cámara, subtítulos automáticos, grabar voz, importar desde Fotos, vídeos HDR del iPhone, fluidez en 4K y con varios efectos, guardar en Fotos.

Workflows: `ipa.yml` (main y dev), `mac.yml` (quitar fondo, exportar; resultados en `capturas-mac`), `prueba.yml` (pantallas; se lanza a mano con `gh workflow run prueba.yml --ref dev`). Si un trabajo sale «cancelled» sin pasos, GitHub no tenía Macs libres: relanzarlo (`tools/vigila.sh dev` lo hace solo).
