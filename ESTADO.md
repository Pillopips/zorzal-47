# zorzal-47 — estado para el siguiente chat

App nativa de iPhone para editar vídeo. En el iPhone se llama **PipsVids**; en GitHub solo el nombre clave.
Dirección: parecida a Edits (interfaz) con herramientas de CapCut, pero **seria**: película 35/16/8 mm, VHS, grano avanzado. Nada infantil (corazones, neones, pegotes); lo llamativo que tenga gracia va en «Extra».
Después: Android y navegador.

- IPA (enlace fijo): https://github.com/Pillopips/zorzal-47/releases/download/ultima/zorzal.ipa
- Se instala con Sideloadly. iOS 17 o posterior.

## Cómo se trabaja
- Español, corto, sin jerga. Nunca soluciones de pago. Dar siempre los enlaces.
- Rama `dev`: GitHub compila y prueba (workflow «Prueba»: láminas, exportación y capturas de pantalla en la rama `capturas`). Luego `main`: compila y publica el IPA.
- Cada versión sube `MARKETING_VERSION` en `App/project.yml`.
- Probar aspectos sin iPhone: `tools/a_glsl.py` pasa los efectos de Metal a GLSL (sirve también para Android/web).
- Imágenes de prueba propias, nunca las del usuario.

## Dónde está cada cosa (`App/Sources`)
- `Model.swift`: proyecto en JSON sin nada de iOS (formato para Android/web), curvas de velocidad, fotogramas clave, animaciones.
- `Catalog.swift`: efectos, transiciones, filtros, textos y sonidos, con sus valores.
- `Comun.h`, `Analogico.metal` (película, grano, cinta), `Kernels.metal` (resto). uv con Y hacia abajo.
- `Renderer.swift` pinta un fotograma; `TextRender.swift` los textos; `Engine.swift` monta, reproduce y exporta; `Media.swift` importa, quita fondo, invierte, voces, ritmo, subtítulos.
- `EditorModel.swift` (acciones y deshacer), `TimelineView.swift`, `EditorView.swift`, `Panels.swift`, `Home.swift`, `Camera.swift`.
- `Prueba.swift` y `Toques/`: pruebas automáticas; no van en el IPA.

## Versión 0.2 (primera para instalar)
Comprobado en máquina: montaje, 98 efectos y transiciones, exportar 1080p, invertir, quitar fondo en foto y vídeo (también vídeo girado), voces, silencios, ritmo, texto a voz, y en el simulador dividir, recortar, reordenar, deshacer, texto, fotogramas clave y paneles.

Por comprobar en el iPhone (aquí no se puede): cámara, subtítulos automáticos, grabar voz, importar desde Fotos, vídeos HDR del iPhone, fluidez en 4K y con varios efectos, guardar en Fotos.

Ideas siguientes: cámara lenta fluida, estabilizar, plantillas, filtros de Editor 2, aprender del uso real.

Workflows: `ipa.yml` (main y dev), `mac.yml` (quitar fondo, exportar; resultados en `capturas-mac`), `prueba.yml` (pantallas; se lanza a mano con `gh workflow run prueba.yml --ref dev`). Si un trabajo sale «cancelled» sin pasos, GitHub no tenía Macs libres: relanzarlo.
