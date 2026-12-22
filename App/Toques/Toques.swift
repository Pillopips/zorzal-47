import XCTest

/// Usa la app con los dedos: cortar, recortar, reordenar, aplicar película, escribir… y guarda una foto de cada paso.
final class Toques: XCTestCase {
    let app = XCUIApplication()
    func foto(_ n: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func p(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    func toca(_ n: String) { let b = app.buttons[n].firstMatch; XCTAssert(b.waitForExistence(timeout: 12), "no está \(n)"); if b.exists { if !b.isHittable { app.scrollViews.firstMatch.swipeLeft() }; b.tap() } }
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
        toca("Volver"); sleep(1); toca("Cinta"); sleep(5); toca("VHS"); sleep(4); foto("b5-vhs"); toca("Grano"); sleep(4); foto("b6-grano")
        toca("Hecho"); sleep(1); foto("b7-listo"); XCTAssertEqual(app.state, .runningForeground)
    }
    func testTexto() {
        toca("Texto"); sleep(3); let t = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        if t.waitForExistence(timeout: 5) { t.tap(); t.typeText(" hola") }; sleep(1); foto("c1-teclado")
        toca("Hecho"); sleep(1); foto("c2-texto")
        // moverlo en el vídeo
        p(0.5, 0.32).press(forDuration: 0.1, thenDragTo: p(0.6, 0.2)); sleep(1); foto("c3-movido")
        if app.buttons["Hecho"].exists { app.buttons["Hecho"].firstMatch.tap() }; sleep(1)
        toca("Fotograma clave"); sleep(1); foto("c4-clave")
        toca("Exportar"); sleep(4); foto("c5-exportar"); toca("Cerrar"); sleep(1); toca("Cerrar"); sleep(3); foto("c6-casa")
        toca("Ideas"); sleep(1); toca("Idea nueva"); sleep(2); foto("c7-idea"); XCTAssertEqual(app.state, .runningForeground)
    }
}
