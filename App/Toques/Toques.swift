import XCTest

/// Usa la app con los dedos: cortar, recortar, reordenar, aplicar película, escribir… y guarda una foto de cada paso.
final class Toques: XCTestCase {
    let app = XCUIApplication()
    func foto(_ n: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func p(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    func toca(_ n: String) {
        let q = app.buttons.matching(identifier: n); _ = q.firstMatch.waitForExistence(timeout: 12)
        let b = (0..<q.count).reversed().map { q.element(boundBy: $0) }.first { $0.isHittable } ?? q.firstMatch      // si hay dos pantallas, el de encima
         XCTAssert(b.waitForExistence(timeout: 12), "no está \(n)"); if b.exists { if !b.isHittable { app.scrollViews.firstMatch.swipeLeft() }; b.tap() }
    }
    override func setUp() { continueAfterFailure = true; app.launchEnvironment = ["PRUEBA": "ui", "T": "1.6"]; app.launch(); XCTAssert(app.buttons["Exportar"].waitForExistence(timeout: 60)); sleep(6) }

    func testMontaje() {
        let main = 0.845
        p(0.42, main).tap(); sleep(1); foto("a1-elegido")
        toca("Dividir"); sleep(2); foto("a2-dividido")
        p(0.62, main).tap(); sleep(1); foto("a3-segundo")
        // tirador derecho hacia la izquierda
        p(0.838, main).press(forDuration: 0.1, thenDragTo: p(0.7, main)); sleep(2); foto("a4-recortado")
        toca("Deshacer"); sleep(2); foto("a5-deshecho")
        // reordenar
        p(0.42, main).press(forDuration: 0.7, thenDragTo: p(0.75, main)); sleep(2); foto("a6-reordenado")
        // mover línea de tiempo y pellizcar
        p(0.8, 0.70).press(forDuration: 0.05, thenDragTo: p(0.3, 0.70)); sleep(2); foto("a7-desplazado")
        toca("Reproducir"); sleep(4); foto("a8-reproduciendo"); if app.buttons["Pausa"].exists { app.buttons["Pausa"].tap() }
        XCTAssertEqual(app.state, .runningForeground)
    }
    func testPelicula() {
        p(0.42, 0.845).tap(); sleep(1)
        let pel = app.buttons["Película"].firstMatch
        for _ in 0..<4 where pel.frame.maxX > app.frame.maxX - 10 { p(0.85, 0.925).press(forDuration: 0.02, thenDragTo: p(0.35, 0.925)); sleep(1) }
        foto("b0-barra"); pel.tap(); sleep(16); foto("b1-panel")
        toca("Super 8"); sleep(4); foto("b2-super8")
        toca("Controles"); sleep(2); foto("b3-controles")
        p(0.5, 0.88).press(forDuration: 0.05, thenDragTo: p(0.5, 0.62)); sleep(1); foto("b4-controles2")
        toca("Volver"); sleep(1); toca("Cinta"); sleep(5); toca("VX1000"); sleep(3); foto("b5-vx1000"); toca("Controles"); sleep(2); foto("b5-vx1000-controles"); toca("Volver"); sleep(1); toca("VHS"); sleep(4); foto("b5-vhs"); toca("Grano"); sleep(4); foto("b6-grano")
        toca("Hecho"); sleep(1); foto("b7-listo"); XCTAssertEqual(app.state, .runningForeground)
    }
    /// Busca un botón de la barra de abajo deslizándola
    func barra(_ n: String) {
        let b = app.buttons[n].firstMatch
        for _ in 0..<9 where !b.exists || b.frame.maxX > app.frame.maxX - 6 { p(0.85, 0.925).press(forDuration: 0.02, thenDragTo: p(0.35, 0.925)); sleep(1) }
        XCTAssert(b.exists, "no está \(n)"); b.tap(); sleep(1)
    }
    func mueve(_ n: String, _ v: CGFloat) { let d = app.sliders[n].firstMatch; XCTAssert(d.waitForExistence(timeout: 6), "no está el control \(n)"); if d.exists { d.adjust(toNormalizedSliderPosition: v) }; sleep(1) }
    func testAjustes() {
        p(0.42, 0.845).tap(); sleep(1); barra("Ajustar"); sleep(1); foto("d1-ajustar"); toca("Selección automática"); sleep(2); foto("d2-auto"); mueve("Exposición", 0.7)
        toca("Equilibrio de blancos"); mueve("Temperatura", 0.8); foto("d3-blancos"); toca("Tono, saturación y luminosidad"); sleep(1); toca("Aguamarina"); mueve("Tono", 0.9); foto("d4-tonos")
        toca("Estilo"); mueve("Reducción del ruido", 0.6); foto("d5-estilo"); toca("Ruedas"); sleep(1); p(0.75, 0.72).press(forDuration: 0.1, thenDragTo: p(0.82, 0.74)); sleep(1); foto("d6-ruedas")
        toca("Curvas"); sleep(1); p(0.42, 0.78).press(forDuration: 0.1, thenDragTo: p(0.42, 0.83)); sleep(1); foto("d7-curvas"); toca("Curva Azul"); sleep(1); p(0.26, 0.84).press(forDuration: 0.1, thenDragTo: p(0.26, 0.79)); sleep(1); foto("d8-azul")
        toca("Guardar ajuste"); sleep(2); if app.buttons["Continue"].exists { p(0.5, 0.949).tap(); sleep(2) }; foto("d9-guardar"); app.alerts.buttons["Guardar"].firstMatch.tap(); sleep(1); for _ in 0..<3 { p(0.25, 0.577).press(forDuration: 0.02, thenDragTo: p(0.9, 0.577)); sleep(1) }; toca("Guardados"); sleep(1); foto("d10-guardados"); toca("Hecho"); sleep(1)
        barra("Eliminar"); sleep(1); XCTAssertEqual(app.state, .runningForeground)
    }
    func testVelocidad() {
        p(0.42, 0.845).tap(); sleep(1); barra("Velocidad"); sleep(1); foto("e1-normal"); toca("0.3×"); sleep(3); foto("e1-lento"); toca("1×"); sleep(3); app.buttons["Curva"].firstMatch.tap(); sleep(1); foto("e2-plantillas")
        toca("Héroe"); sleep(3); foto("e3-curva"); p(0.2, 0.75).press(forDuration: 0.1, thenDragTo: p(0.37, 0.75)); sleep(2); foto("e4-linea")
        toca("Añadir punto"); sleep(2); foto("e5-punto"); toca("Quitar punto"); sleep(2); foto("e6-quitado"); toca("Reproducir"); sleep(3); foto("e7-reproduce"); toca("Hecho"); sleep(1); foto("e8-linea"); XCTAssertEqual(app.state, .runningForeground)
    }
    func testNuevo() {
        // recortar por la izquierda y por la derecha
        p(0.42, 0.845).tap(); sleep(1); p(0.243, 0.845).press(forDuration: 0.1, thenDragTo: p(0.4, 0.845)); sleep(2); foto("f1-recorte-izq")
        barra("Copiar ajustes"); sleep(1); foto("f2-copiar"); p(0.95, 0.7).tap(); sleep(2); foto("f3-otro"); toca("Pegar en este clip"); sleep(2); foto("f4-pegado"); toca("Hecho"); sleep(1)
        p(0.5, 0.3).tap(); sleep(1); p(0.03, 0.5).tap(); sleep(1)
        toca("Pantalla completa"); sleep(2); foto("f5-completa"); sleep(3); foto("f6-completa-limpia"); p(0.5, 0.5).tap(); sleep(1); foto("f7-mandos"); toca("Salir de pantalla completa"); sleep(2); foto("f8-vuelta")
        toca("Audio"); sleep(1); toca("Archivos"); sleep(5); foto("g1-archivos")
        for n in ["Explorar", "Browse"] where app.buttons[n].exists { app.buttons[n].firstMatch.tap(); sleep(2) }
        for n in ["En mi iPhone", "On My iPhone", "PipsVids", "prueba", "musica", "musica.m4a"] { let c = app.cells.containing(NSPredicate(format: "label CONTAINS[c] %@", n)).firstMatch, s = app.staticTexts[n].firstMatch; if c.exists { c.tap(); sleep(2) } else if s.exists { s.tap(); sleep(2) } }
        sleep(3); foto("g2-musica"); XCTAssertEqual(app.state, .runningForeground)
    }
    func testTransicion() {
        toca("Transición"); sleep(4); toca("Fugas"); sleep(3); toca("Haz"); sleep(1); foto("i1-haz"); sleep(3); mueve("Duración", 0.8); foto("i2-moviendo"); sleep(1); foto("i3-suena"); sleep(4); foto("i4-parada"); mueve("Duración", 0.3); sleep(5); foto("i5-corta"); toca("Hecho"); sleep(1); XCTAssertEqual(app.state, .runningForeground)
    }
    /// Descartar y aceptar, «En todos», el sonido en los controles, la galería y la papelera
    func testConfirmar() {
        let des = app.buttons["Deshacer"]
        p(0.42, 0.845).tap(); sleep(1); XCTAssert(app.buttons["Duplicar"].exists && app.buttons["Duplicar"].frame.maxX < app.frame.maxX, "Duplicar no está a la vista"); foto("m0-barra")
        barra("Película"); sleep(6); toca("Cinta"); sleep(3); toca("VX1000"); sleep(6); foto("m1-vx"); toca("Controles"); sleep(1); foto("m2-sonido"); XCTAssertEqual(app.switches["Sonido VX1000"].firstMatch.value as? String, "1"); app.switches["Sonido VX1000"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(2); foto("m2b-sin-sonido"); XCTAssertEqual(app.switches["Sonido VX1000"].firstMatch.value as? String, "0")
        p(0.5, 0.3).tap(); sleep(1); foto("m3-aviso"); XCTAssert(app.buttons["Descartar"].exists, "tocar fuera ha cerrado el panel")
        toca("Descartar"); sleep(2); foto("m4-descartado"); XCTAssertFalse(des.isEnabled)
        barra("Película"); sleep(6); toca("Cinta"); sleep(3); toca("En todos"); sleep(1); toca("VX1000"); sleep(12); foto("m5-todos"); toca("Hecho"); sleep(1); foto("m6-hecho"); XCTAssert(des.isEnabled); toca("Deshacer"); sleep(2); XCTAssertFalse(des.isEnabled)
        // Papelera
        p(0.42, 0.845).press(forDuration: 0.7, thenDragTo: p(0.5, 0.93), withVelocity: .slow, thenHoldForDuration: 1); sleep(2); foto("m7-eliminado"); XCTAssert(des.isEnabled, "la papelera no ha quitado nada"); toca("Deshacer"); sleep(2)
        if app.buttons["Volver"].exists { p(0.03, 0.5).tap(); sleep(1) }
        toca("Añadir clips"); sleep(6); foto("m8-galeria"); XCTAssertEqual(app.state, .runningForeground)
    }
    func testFiltros() {
        p(0.42, 0.845).tap(); sleep(1); barra("Filtros"); sleep(8); foto("h1-filtros"); toca("Recetas"); sleep(4); toca("Gold 200"); sleep(2); foto("h2-receta"); toca("Hecho"); sleep(1)
        barra("Aspecto"); foto("h3-grupo"); barra("Marco"); sleep(6); toca("Polaroid"); sleep(2); foto("h3-marco"); toca("Hecho"); sleep(1); XCTAssertEqual(app.state, .runningForeground)
    }
    func testSonidoEstable() {
        p(0.42, 0.845).tap(); sleep(1); foto("k0-barra"); barra("Encuadre"); foto("k1-encuadre"); toca("Estabilizar"); sleep(1); foto("k2-estabilizar"); toca("Estabilizar este clip"); sleep(12); foto("k3-estabilizado"); mueve("Intensidad", 0.9); foto("k4-intensidad"); toca("Hecho"); sleep(1); toca("Volver"); sleep(1)
        barra("Sonido"); foto("k5-sonido"); toca("Sonido VX1000"); sleep(1); foto("k6-vx"); toca("Poner el sonido VX1000"); sleep(8); foto("k7-vx-puesto"); toca("Hecho"); sleep(1); toca("Volver"); sleep(1); barra("Más"); foto("k8-mas"); XCTAssertEqual(app.state, .runningForeground)
    }
    func testCopiasLooks() {
        p(0.42, 0.845).tap(); sleep(1); barra("Looks"); sleep(2); foto("g1-looks"); toca("Guardar el look de este clip"); sleep(2); if app.buttons["Continue"].exists { p(0.5, 0.949).tap(); sleep(2) }; foto("g2-nombre")
        app.alerts.buttons["Guardar"].firstMatch.tap(); sleep(3); foto("g3-guardado"); toca("Ninguno"); sleep(2); foto("g4-quitado"); toca("Look 1"); sleep(2); foto("g5-puesto"); toca("En todos"); sleep(2); foto("g6-todos"); toca("Hecho"); sleep(1)
        p(0.072, 0.098).tap(); sleep(3); foto("g7-casa"); app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Versión'")).firstMatch.tap(); sleep(3); foto("g8-novedades"); toca("Cerrar"); sleep(1)
        toca("Copia de seguridad"); sleep(3); foto("g9-copia"); let b = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Guardar todos'")).firstMatch; XCTAssert(b.exists); b.tap(); sleep(12); foto("g10-archivos"); XCTAssertEqual(app.state, .runningForeground)
    }
    func testTexto() {
        toca("Texto"); sleep(3); let t = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        if t.waitForExistence(timeout: 5) { t.tap(); t.typeText(" hola") }; sleep(1); foto("c1-teclado")
        toca("Hecho"); sleep(1); foto("c2-texto")
        // moverlo en el vídeo
        p(0.5, 0.32).press(forDuration: 0.1, thenDragTo: p(0.6, 0.2)); sleep(1); foto("c3-movido")
        if app.buttons["Hecho"].exists { app.buttons["Hecho"].firstMatch.tap() }; sleep(1)
        toca("Fotograma clave"); sleep(1); foto("c4-clave")
        toca("Exportar"); sleep(4); foto("c5-exportar"); toca("Cerrar"); sleep(2); p(0.072, 0.098).tap(); sleep(3); foto("c6-casa")
        toca("Ideas"); sleep(1); toca("Idea nueva"); sleep(2); foto("c7-idea"); XCTAssertEqual(app.state, .runningForeground)
    }
}
