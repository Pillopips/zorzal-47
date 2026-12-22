import Foundation

struct FXDef: Identifiable { let id: String; let name: String; let cat: String; var blur = false }

enum Catalog {
    static let fx: [FXDef] = [
        .init(id: "latido", name: "Latido", cat: "Movimiento"), .init(id: "temblor", name: "Temblor", cat: "Movimiento"),
        .init(id: "camara", name: "Cámara en mano", cat: "Movimiento"), .init(id: "zoomlento", name: "Zoom lento", cat: "Movimiento"),
        .init(id: "golpe", name: "Golpe de zoom", cat: "Movimiento"), .init(id: "estrobo", name: "Estrobo", cat: "Movimiento"),
        .init(id: "parpadeo", name: "Parpadeo", cat: "Movimiento"), .init(id: "cinta", name: "Cinta", cat: "Movimiento"),
        .init(id: "rgb", name: "RGB", cat: "Glitch"), .init(id: "glitch", name: "Glitch", cat: "Glitch"), .init(id: "bloques", name: "Datos rotos", cat: "Glitch"),
        .init(id: "nieve", name: "Sin señal", cat: "Glitch"), .init(id: "entrelazado", name: "Entrelazado", cat: "Glitch"), .init(id: "crt", name: "Tele antigua", cat: "Glitch", blur: true),
        .init(id: "vhs", name: "VHS", cat: "Retro"), .init(id: "pelicula", name: "Super 8", cat: "Retro", blur: true), .init(id: "cineviejo", name: "Cine mudo", cat: "Retro"),
        .init(id: "grano", name: "Grano", cat: "Retro"), .init(id: "polvo", name: "Polvo", cat: "Retro"), .init(id: "fuga", name: "Fuga de luz", cat: "Retro"),
        .init(id: "halacion", name: "Halación", cat: "Retro", blur: true), .init(id: "vineta", name: "Viñeta", cat: "Retro"),
        .init(id: "sueno", name: "Sueño", cat: "Luz", blur: true), .init(id: "neon", name: "Bordes neón", cat: "Luz"), .init(id: "arcoiris", name: "Arcoíris", cat: "Luz"),
        .init(id: "destello", name: "Destello", cat: "Luz", blur: true), .init(id: "disco", name: "Disco", cat: "Luz"), .init(id: "rayos", name: "Rayos", cat: "Luz", blur: true),
        .init(id: "desenfoque", name: "Desenfoque", cat: "Lente", blur: true), .init(id: "desenfpulso", name: "Enfoque vivo", cat: "Lente", blur: true),
        .init(id: "movimiento", name: "Movimiento", cat: "Lente"), .init(id: "radial", name: "Zoom radial", cat: "Lente"), .init(id: "girozoom", name: "Giro radial", cat: "Lente"),
        .init(id: "tilt", name: "Miniatura", cat: "Lente", blur: true), .init(id: "ojopez", name: "Ojo de pez", cat: "Lente"), .init(id: "cromatica", name: "Aberración", cat: "Lente"),
        .init(id: "espejo", name: "Espejo", cat: "Deformar"), .init(id: "espejo4", name: "Espejo ×4", cat: "Deformar"), .init(id: "caleido", name: "Caleidoscopio", cat: "Deformar"),
        .init(id: "ondas", name: "Ondas", cat: "Deformar"), .init(id: "gota", name: "Gota", cat: "Deformar"), .init(id: "remolino", name: "Remolino", cat: "Deformar"),
        .init(id: "cristal", name: "Cristal", cat: "Deformar"), .init(id: "calor", name: "Calor", cat: "Deformar"),
        .init(id: "clones", name: "Clones", cat: "Partida"), .init(id: "eco", name: "Eco", cat: "Partida"), .init(id: "rejilla", name: "Collage", cat: "Partida"),
        .init(id: "dos", name: "Doble", cat: "Partida"), .init(id: "tres", name: "Triple", cat: "Partida"), .init(id: "cuatro", name: "Pop ×4", cat: "Partida"),
        .init(id: "pixel", name: "Píxel", cat: "Estilo"), .init(id: "semitono", name: "Semitono", cat: "Estilo"), .init(id: "poster", name: "Póster", cat: "Estilo"),
        .init(id: "boceto", name: "Boceto", cat: "Estilo", blur: true), .init(id: "comic", name: "Cómic", cat: "Estilo", blur: true), .init(id: "duotono", name: "Duotono", cat: "Estilo"),
        .init(id: "termica", name: "Térmica", cat: "Estilo"), .init(id: "nocturna", name: "Visión nocturna", cat: "Estilo"), .init(id: "negativo", name: "Negativo", cat: "Estilo"),
        .init(id: "selectivo", name: "Solo rojo", cat: "Estilo"), .init(id: "ciclo", name: "Colores vivos", cat: "Estilo"),
    ]
    static let fxCats = ["Movimiento", "Glitch", "Retro", "Luz", "Lente", "Deformar", "Partida", "Estilo"]
    static func fxDef(_ id: String) -> FXDef? { fx.first { $0.id == id } }

    static let trans: [FXDef] = [
        .init(id: "fundido", name: "Fundido", cat: "Básicas"), .init(id: "negro", name: "A negro", cat: "Básicas"), .init(id: "blanco", name: "A blanco", cat: "Básicas"),
        .init(id: "desenfoque", name: "Desenfoque", cat: "Básicas"), .init(id: "brillo", name: "Por brillo", cat: "Básicas"),
        .init(id: "acercar", name: "Acercar", cat: "Cámara"), .init(id: "alejar", name: "Alejar", cat: "Cámara"), .init(id: "giro", name: "Giro", cat: "Cámara"),
        .init(id: "latigoizq", name: "Barrido izq.", cat: "Cámara"), .init(id: "latigoder", name: "Barrido der.", cat: "Cámara"), .init(id: "latigoarriba", name: "Barrido arriba", cat: "Cámara"),
        .init(id: "temblor", name: "Temblor", cat: "Cámara"), .init(id: "estirar", name: "Estirar", cat: "Cámara"),
        .init(id: "empujarizq", name: "Empujar izq.", cat: "Mover"), .init(id: "empujarder", name: "Empujar der.", cat: "Mover"), .init(id: "empujararriba", name: "Empujar arriba", cat: "Mover"),
        .init(id: "empujarabajo", name: "Empujar abajo", cat: "Mover"), .init(id: "cubrir", name: "Cubrir", cat: "Mover"), .init(id: "puertas", name: "Puertas", cat: "Mover"), .init(id: "cubo", name: "Cubo", cat: "Mover"),
        .init(id: "flash", name: "Flash", cat: "Luz"), .init(id: "fuga", name: "Fuga de luz", cat: "Luz"), .init(id: "quemado", name: "Quemado", cat: "Luz"), .init(id: "tinta", name: "Tinta", cat: "Luz"),
        .init(id: "glitch", name: "Glitch", cat: "Glitch"), .init(id: "rgb", name: "RGB", cat: "Glitch"), .init(id: "pixel", name: "Píxel", cat: "Glitch"), .init(id: "mosaico", name: "Mosaico", cat: "Glitch"),
        .init(id: "ondas", name: "Ondas", cat: "Glitch"), .init(id: "caleido", name: "Caleidoscopio", cat: "Glitch"),
        .init(id: "circulo", name: "Círculo", cat: "Formas"), .init(id: "cierre", name: "Cierre", cat: "Formas"), .init(id: "corazon", name: "Corazón", cat: "Formas"), .init(id: "reloj", name: "Reloj", cat: "Formas"),
        .init(id: "barrido", name: "Cortina", cat: "Formas"), .init(id: "diagonal", name: "Diagonal", cat: "Formas"), .init(id: "persianas", name: "Persianas", cat: "Formas"),
    ]
    static let transCats = ["Básicas", "Cámara", "Mover", "Luz", "Glitch", "Formas"]

    /// Claves de los ajustes: nombre, icono y si va de −1 a 1 (o de 0 a 1)
    static let adjust: [(id: String, name: String, icon: String, bi: Bool)] = [
        ("expo", "Exposición", "sun.max", true), ("contraste", "Contraste", "circle.lefthalf.filled", true), ("luces", "Luces", "circle.bottomhalf.filled", true),
        ("sombras", "Sombras", "circle.tophalf.filled", true), ("blancos", "Blancos", "circle", true), ("negros", "Negros", "circle.fill", true),
        ("sat", "Saturación", "drop.halffull", true), ("viveza", "Viveza", "paintpalette", true), ("temp", "Calidez", "thermometer.medium", true), ("tinte", "Tinte", "eyedropper.halffull", true),
        ("nitidez", "Nitidez", "triangle", false), ("claridad", "Claridad", "aqi.medium", true), ("fade", "Desvanecer", "cloud.fog", false), ("vineta", "Viñeta", "circle.dashed", true), ("grano", "Grano", "circle.dotted", false),
    ]

    static let blends: [(String, String, String)] = [
        ("normal", "Normal", "CISourceOverCompositing"), ("pantalla", "Trama", "CIScreenBlendMode"), ("multiplicar", "Multiplicar", "CIMultiplyBlendMode"),
        ("superponer", "Superponer", "CIOverlayBlendMode"), ("luzsuave", "Luz suave", "CISoftLightBlendMode"), ("luzfuerte", "Luz fuerte", "CIHardLightBlendMode"),
        ("aclarar", "Aclarar", "CILightenBlendMode"), ("oscurecer", "Oscurecer", "CIDarkenBlendMode"), ("sumar", "Sumar", "CIAdditionCompositing"),
        ("diferencia", "Diferencia", "CIDifferenceBlendMode"), ("exclusion", "Exclusión", "CIExclusionBlendMode"), ("subexponer", "Subexponer", "CIColorBurnBlendMode"),
        ("sobreexponer", "Sobreexponer", "CIColorDodgeBlendMode"), ("color", "Color", "CIColorBlendMode"), ("luminosidad", "Luminosidad", "CILuminosityBlendMode")]

    static let masks: [(String, String, String, Double)] = [
        ("linea", "Línea", "line.diagonal", 0), ("espejo", "Espejo", "equal", 1), ("circulo", "Círculo", "circle", 2),
        ("rect", "Rectángulo", "rectangle", 3), ("corazon", "Corazón", "heart", 4), ("estrella", "Estrella", "star", 5)]

    // MARK: Filtros (receta → tabla 3D). Fáciles de portar: solo números.
    struct Recipe {
        var con = 0.0, sat = 1.0, temp = 0.0, tint = 0.0, fade = 0.0, exp = 0.0
        var sh = (0.0, 0.0, 0.0), hi = (0.0, 0.0, 0.0)    // color que se suma en sombras y luces
        var bw = 0.0, soft = 0.0                          // blanco y negro, hombro suave en luces
        var skin = 0.0, green = 0.0, blue = 0.0           // calidez de naranjas, verdes hacia oliva, azules hacia petróleo
    }
    struct FilterDef: Identifiable { let id: String; let name: String; let cat: String; let r: Recipe }
    static let filterCats = ["Natural", "Película", "Cine", "Vibrante", "Suave", "B y N"]
    static let filters: [FilterDef] = [
        .init(id: "limpio", name: "Limpio", cat: "Natural", r: .init(con: 0.08, sat: 1.08, exp: 0.06, soft: 0.2)),
        .init(id: "sol", name: "Sol", cat: "Natural", r: .init(con: 0.06, sat: 1.05, temp: 0.12, exp: 0.05, hi: (0.03, 0.015, -0.02), skin: 0.2)),
        .init(id: "brisa", name: "Brisa", cat: "Natural", r: .init(con: -0.04, sat: 0.95, temp: -0.08, exp: 0.08, sh: (0, 0.01, 0.03), blue: 0.3)),
        .init(id: "piel", name: "Piel", cat: "Natural", r: .init(con: 0.02, sat: 0.96, temp: 0.04, exp: 0.07, soft: 0.4, skin: 0.35)),
        .init(id: "campo", name: "Campo", cat: "Natural", r: .init(con: 0.07, sat: 1.0, temp: 0.05, green: 0.5)),
        .init(id: "oro", name: "Oro 200", cat: "Película", r: .init(con: 0.1, sat: 1.05, temp: 0.14, fade: 0.05, sh: (0.02, 0, -0.02), hi: (0.05, 0.03, -0.05), soft: 0.3, green: 0.4)),
        .init(id: "porto", name: "Porto 400", cat: "Película", r: .init(con: -0.02, sat: 0.92, temp: 0.06, tint: 0.03, fade: 0.07, exp: 0.08, sh: (0, 0.015, 0.02), hi: (0.03, 0.01, 0), soft: 0.5, skin: 0.25, green: 0.35, blue: 0.3)),
        .init(id: "fuji", name: "Verde 400", cat: "Película", r: .init(con: 0.05, sat: 0.96, temp: -0.03, tint: -0.06, fade: 0.06, sh: (-0.01, 0.025, 0.015), hi: (0.01, 0.02, 0), soft: 0.3, green: -0.2)),
        .init(id: "diapo", name: "Diapositiva", cat: "Película", r: .init(con: 0.22, sat: 1.22, temp: 0.02, sh: (0, 0, 0.02), blue: -0.1)),
        .init(id: "tungsteno", name: "Tungsteno", cat: "Película", r: .init(con: 0.1, sat: 1.02, temp: -0.12, fade: 0.05, sh: (-0.02, 0.01, 0.06), hi: (0.06, 0.02, -0.03), soft: 0.4, blue: 0.4)),
        .init(id: "caducado", name: "Caducado", cat: "Película", r: .init(con: -0.05, sat: 0.85, temp: 0.08, fade: 0.16, sh: (0.05, 0.01, 0.06), hi: (0.03, 0.03, -0.04), soft: 0.3)),
        .init(id: "polaroid", name: "Instantánea", cat: "Película", r: .init(con: -0.02, sat: 0.88, temp: 0.05, fade: 0.13, exp: 0.06, sh: (0.0, 0.03, 0.05), hi: (0.05, 0.04, -0.02), soft: 0.5)),
        .init(id: "petroleo", name: "Petróleo", cat: "Cine", r: .init(con: 0.14, sat: 1.02, sh: (-0.05, 0.02, 0.05), hi: (0.06, 0.015, -0.05), skin: 0.3, green: 0.2, blue: 0.6)),
        .init(id: "noche", name: "Noche", cat: "Cine", r: .init(con: 0.16, sat: 0.9, temp: -0.14, exp: -0.08, sh: (-0.03, 0, 0.06), hi: (-0.01, 0.01, 0.03), blue: 0.3)),
        .init(id: "desierto", name: "Desierto", cat: "Cine", r: .init(con: 0.14, sat: 0.9, temp: 0.2, sh: (0.03, 0, -0.03), hi: (0.06, 0.03, -0.06), green: 0.7, blue: 0.4)),
        .init(id: "matriz", name: "Código", cat: "Cine", r: .init(con: 0.14, sat: 0.75, tint: -0.16, sh: (-0.03, 0.04, 0), hi: (-0.01, 0.03, -0.02))),
        .init(id: "drama", name: "Drama", cat: "Cine", r: .init(con: 0.28, sat: 0.72, sh: (-0.01, 0, 0.02))),
        .init(id: "blockbuster", name: "Taquilla", cat: "Cine", r: .init(con: 0.2, sat: 1.12, sh: (-0.06, 0, 0.07), hi: (0.07, 0.02, -0.06), skin: 0.4, blue: 0.5)),
        .init(id: "vivo", name: "Vivo", cat: "Vibrante", r: .init(con: 0.14, sat: 1.3, exp: 0.03)),
        .init(id: "tropico", name: "Trópico", cat: "Vibrante", r: .init(con: 0.1, sat: 1.25, temp: 0.08, exp: 0.05, hi: (0.03, 0.01, 0), blue: 0.5)),
        .init(id: "chicle", name: "Chicle", cat: "Vibrante", r: .init(con: 0.04, sat: 1.15, tint: 0.14, fade: 0.04, exp: 0.05, sh: (0.04, -0.01, 0.06))),
        .init(id: "neon", name: "Neón", cat: "Vibrante", r: .init(con: 0.2, sat: 1.35, temp: -0.05, tint: 0.1, sh: (0.02, -0.02, 0.08), hi: (0.03, -0.01, 0.03))),
        .init(id: "atardecer", name: "Atardecer", cat: "Vibrante", r: .init(con: 0.1, sat: 1.18, temp: 0.16, tint: 0.06, sh: (0.05, 0, 0.04), hi: (0.06, 0.01, -0.05))),
        .init(id: "nube", name: "Nube", cat: "Suave", r: .init(con: -0.14, sat: 0.86, fade: 0.1, exp: 0.12, soft: 0.6)),
        .init(id: "melocoton", name: "Melocotón", cat: "Suave", r: .init(con: -0.08, sat: 0.95, temp: 0.08, tint: 0.05, fade: 0.08, exp: 0.09, hi: (0.04, 0.01, 0), soft: 0.5, skin: 0.3)),
        .init(id: "lavanda", name: "Lavanda", cat: "Suave", r: .init(con: -0.06, sat: 0.88, temp: -0.05, tint: 0.09, fade: 0.1, exp: 0.07, sh: (0.02, 0, 0.05), soft: 0.4)),
        .init(id: "menta", name: "Menta", cat: "Suave", r: .init(con: -0.05, sat: 0.88, temp: -0.04, tint: -0.08, fade: 0.09, exp: 0.07, sh: (0, 0.03, 0.03), soft: 0.4)),
        .init(id: "cafe", name: "Café", cat: "Suave", r: .init(con: 0.02, sat: 0.7, temp: 0.12, fade: 0.08, sh: (0.03, 0.01, -0.01), hi: (0.03, 0.02, -0.02), green: 0.5)),
        .init(id: "plata", name: "Plata", cat: "B y N", r: .init(con: 0.08, bw: 1)),
        .init(id: "carbon", name: "Carbón", cat: "B y N", r: .init(con: 0.34, exp: -0.03, bw: 1)),
        .init(id: "sepia", name: "Sepia", cat: "B y N", r: .init(con: 0.04, fade: 0.08, sh: (0.06, 0.02, -0.03), hi: (0.05, 0.02, -0.05), bw: 1)),
        .init(id: "humo", name: "Humo", cat: "B y N", r: .init(con: -0.08, fade: 0.16, exp: 0.06, bw: 1, soft: 0.5)),
        .init(id: "selenio", name: "Selenio", cat: "B y N", r: .init(con: 0.14, fade: 0.04, sh: (0.03, 0, 0.05), bw: 1)),
    ]

    static let voices: [(String, String, String)] = [
        ("helio", "Helio", "balloon"), ("grave", "Grave", "speaker.wave.1"), ("monstruo", "Monstruo", "flame"), ("robot", "Robot", "cpu"), ("alien", "Alien", "antenna.radiowaves.left.and.right"),
        ("eco", "Eco", "dot.radiowaves.right"), ("catedral", "Catedral", "building.columns"), ("sala", "Sala", "house"), ("telefono", "Teléfono", "phone"), ("megafono", "Megáfono", "megaphone"), ("agua", "Bajo el agua", "drop")]

    static let sfx: [(String, String, String)] = [
        ("whoosh", "Whoosh", "Movimiento"), ("whoosh2", "Whoosh largo", "Movimiento"), ("swish", "Swish", "Movimiento"), ("subida", "Subida", "Movimiento"), ("bajada", "Bajada", "Movimiento"),
        ("pop", "Pop", "Interfaz"), ("clic", "Clic", "Interfaz"), ("tecla", "Tecla", "Interfaz"), ("aviso", "Aviso", "Interfaz"), ("moneda", "Moneda", "Interfaz"), ("error", "Error", "Interfaz"), ("camara", "Cámara", "Interfaz"),
        ("impacto", "Impacto", "Impactos"), ("boom", "Boom", "Impactos"), ("golpe", "Golpe", "Impactos"), ("palmada", "Palmada", "Impactos"), ("platillo", "Platillo", "Impactos"),
        ("campana", "Campana", "Tonos"), ("brillo", "Brillo", "Tonos"), ("laser", "Láser", "Tonos"), ("bip", "Bip de censura", "Tonos"), ("sirena", "Sirena", "Tonos"),
        ("rebobinar", "Rebobinar", "Tonos"), ("glitch", "Glitch", "Tonos"), ("latido", "Latido", "Tonos"), ("vinilo", "Vinilo", "Ambiente"), ("lluvia", "Lluvia", "Ambiente"), ("viento", "Viento", "Ambiente")]

    static let fonts: [(String, String, String)] = [
        ("AvenirNext-Bold", "Avenir", "Simple"), ("HelveticaNeue-Bold", "Helvética", "Simple"), ("Futura-Bold", "Futura", "Simple"), ("GillSans-SemiBold", "Gill Sans", "Simple"), ("AvenirNext-Medium", "Avenir fina", "Simple"), ("HelveticaNeue-Thin", "Delgada", "Simple"),
        ("AvenirNext-Heavy", "Pesada", "Gruesa"), ("Futura-CondensedExtraBold", "Condensada", "Gruesa"), ("HelveticaNeue-CondensedBlack", "Impacto", "Gruesa"), ("AvenirNextCondensed-Heavy", "Titular", "Gruesa"), ("Copperplate-Bold", "Placa", "Gruesa"), ("Rockwell-Bold", "Rockwell", "Gruesa"),
        ("Georgia-Bold", "Georgia", "Con serifa"), ("Didot-Bold", "Didot", "Con serifa"), ("Baskerville-SemiBold", "Baskerville", "Con serifa"), ("TimesNewRomanPS-BoldItalicMT", "Times cursiva", "Con serifa"), ("Cochin-BoldItalic", "Cochin", "Con serifa"), ("BodoniSvtyTwoITCTT-Bold", "Bodoni", "Con serifa"), ("Palatino-BoldItalic", "Palatino", "Con serifa"),
        ("SnellRoundhand-Black", "Caligrafía", "A mano"), ("Noteworthy-Bold", "Nota", "A mano"), ("MarkerFelt-Wide", "Rotulador", "A mano"), ("BradleyHandITCTT-Bold", "Bolígrafo", "A mano"), ("SavoyeLetPlain", "Pluma", "A mano"), ("Zapfino", "Zapfino", "A mano"),
        ("AmericanTypewriter-Bold", "Máquina", "Divertida"), ("ChalkboardSE-Bold", "Pizarra", "Divertida"), ("Chalkduster", "Tiza", "Divertida"), ("Papyrus", "Papiro", "Divertida"), ("PartyLetPlain", "Fiesta", "Divertida"), ("CourierNewPS-BoldMT", "Courier", "Divertida"), ("Menlo-Bold", "Código", "Divertida")]
    static let fontCats = ["Simple", "Gruesa", "Con serifa", "A mano", "Divertida"]

    static let colors: [RGBA] = [.white, .black, RGBA(hex: 0x8E8E93), RGBA(hex: 0xFFD60A), RGBA(hex: 0xFF9500), RGBA(hex: 0xFF3B30), RGBA(hex: 0xFF2D78), RGBA(hex: 0xFF8AC4), RGBA(hex: 0xBF5AF2), RGBA(hex: 0x6E3BFF), RGBA(hex: 0x0A6CFF), RGBA(hex: 0x32ADE6), RGBA(hex: 0x00E0D0), RGBA(hex: 0x34C759), RGBA(hex: 0xB8FF3C), RGBA(hex: 0xF5E6CC), RGBA(hex: 0x7A4B2A)]

    static func textPresets() -> [(String, TextStyle)] {
        var o: [(String, TextStyle)] = []
        func add(_ n: String, _ f: (inout TextStyle) -> Void) { var s = TextStyle(); f(&s); o.append((n, s)) }
        add("Simple") { _ in }
        add("Contorno") { $0.font = "AvenirNext-Heavy"; $0.strokeW = 0.5 }
        add("Etiqueta") { $0.bg = .white; $0.color = .black; $0.bgPerLine = true }
        add("Etiqueta negra") { $0.bg = RGBA(0, 0, 0, 0.75); $0.bgPerLine = true }
        add("Amarillo") { $0.font = "HelveticaNeue-CondensedBlack"; $0.color = RGBA(hex: 0xFFD60A); $0.strokeW = 0.6; $0.upper = true; $0.size = 0.1 }
        add("Neón rosa") { $0.font = "AvenirNext-Medium"; $0.glow = 0.9; $0.shadowColor = RGBA(hex: 0xFF2D78) }
        add("Neón azul") { $0.font = "AvenirNext-Medium"; $0.glow = 0.9; $0.shadowColor = RGBA(hex: 0x18A0FF) }
        add("Cine") { $0.font = "Didot-Bold"; $0.spacing = 0.18; $0.upper = true; $0.size = 0.055 }
        add("Retro") { $0.font = "Cochin-BoldItalic"; $0.color = RGBA(hex: 0xFFB23F); $0.strokeW = 0.5; $0.strokeColor = RGBA(hex: 0x7A1E12); $0.size = 0.11 }
        add("Sombra dura") { $0.font = "Futura-CondensedExtraBold"; $0.shadow = 1; $0.upper = true; $0.size = 0.1 }
        add("A mano") { $0.font = "BradleyHandITCTT-Bold"; $0.size = 0.09 }
        add("Máquina") { $0.font = "AmericanTypewriter-Bold"; $0.bg = RGBA(hex: 0xF5E6CC); $0.color = RGBA(hex: 0x2B2118); $0.bgRound = 0; $0.size = 0.055 }
        return o
    }
    static func captionPresets() -> [(String, TextStyle)] {
        var o: [(String, TextStyle)] = []
        func add(_ n: String, _ f: (inout TextStyle) -> Void) { var s = TextStyle(); s.size = 0.062; f(&s); o.append((n, s)) }
        add("Clásico") { $0.shadow = 0.5 }
        add("Caja rosa") { $0.font = "Georgia-Bold"; $0.shadow = 0.4; $0.hl = "caja"; $0.hlColor = RGBA(hex: 0xFF1F6B) }
        add("Karaoke") { $0.font = "AvenirNext-Heavy"; $0.strokeW = 0.5; $0.hl = "color"; $0.hlText = RGBA(hex: 0xFFD60A) }
        add("Salto") { $0.font = "Futura-CondensedExtraBold"; $0.upper = true; $0.strokeW = 0.6; $0.size = 0.08; $0.hl = "salto"; $0.hlText = RGBA(hex: 0xB8FF3C) }
        add("Una a una") { $0.font = "HelveticaNeue-CondensedBlack"; $0.upper = true; $0.strokeW = 0.6; $0.size = 0.13; $0.hl = "una" }
        add("Revelar") { $0.font = "AvenirNext-Bold"; $0.shadow = 0.5; $0.hl = "revelar" }
        add("Banda negra") { $0.bg = RGBA(0, 0, 0, 0.7); $0.bgPerLine = true; $0.size = 0.052; $0.font = "HelveticaNeue-Bold" }
        add("Banda blanca") { $0.bg = .white; $0.color = .black; $0.bgPerLine = true; $0.size = 0.052; $0.hl = "color"; $0.hlText = RGBA(hex: 0x6E3BFF) }
        add("Neón") { $0.font = "AvenirNext-Medium"; $0.glow = 0.9; $0.shadowColor = RGBA(hex: 0x6E3BFF); $0.hl = "color"; $0.hlText = RGBA(hex: 0x00E0D0) }
        add("Elegante") { $0.font = "Didot-Bold"; $0.spacing = 0.06; $0.size = 0.05; $0.shadow = 0.4; $0.hl = "revelar" }
        return o
    }
}
