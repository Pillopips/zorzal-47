import Foundation

struct FXDef: Identifiable {
    enum Kind { case simple, film, grain, medido, tape, dv, vx }
    let id: String; let name: String; let cat: String
    var blur = false
    var kind = Kind.simple
    var v: [String: Double] = [:]        // valores del preajuste
}
struct FXParam { let id: String; let name: String; var lo = 0.0; var hi = 1.0; var group = "" }

enum Catalog {
    // MARK: Película y cinta: un motor por familia y muchos controles
    static let grainParams: [FXParam] = [
        .init(id: "gran", name: "Cantidad", hi: 1.5, group: "Grano"), .init(id: "tam", name: "Tamaño", lo: 0.8, hi: 6, group: "Grano"), .init(id: "rug", name: "Rugosidad", group: "Grano"), .init(id: "cro", name: "Color", group: "Grano"),
        .init(id: "integ", name: "Integración", group: "Grano"), .init(id: "gs", name: "En sombras", hi: 1.5, group: "Grano"), .init(id: "gm", name: "En medios", hi: 1.5, group: "Grano"), .init(id: "gh", name: "En luces", hi: 1.5, group: "Grano"), .init(id: "fps", name: "Cadencia", lo: 6, hi: 30, group: "Grano")]
    static let filmParams: [FXParam] = [
        .init(id: "hal", name: "Halación", hi: 1.5, group: "Luz"), .init(id: "bloom", name: "Resplandor", group: "Luz"), .init(id: "vin", name: "Viñeta", group: "Luz"),
        .init(id: "suav", name: "Suavidad", group: "Óptica"), .init(id: "desg", name: "Desgaste", group: "Óptica"),
        .init(id: "temb", name: "Vaivén", hi: 1.5, group: "Proyector"), .init(id: "parp", name: "Parpadeo", group: "Proyector"), .init(id: "suc", name: "Suciedad", group: "Proyector"), .init(id: "ray", name: "Rayas", group: "Proyector")] + grainParams
    static let tapeParams: [FXParam] = [
        .init(id: "def", name: "Definición", group: "Señal"), .init(id: "sang", name: "Sangrado", group: "Señal"), .init(id: "halo", name: "Realce", group: "Señal"), .init(id: "ruido", name: "Ruido", hi: 1.5, group: "Señal"), .init(id: "color", name: "Desgaste", group: "Señal"),
        .init(id: "wob", name: "Inestable", hi: 1.5, group: "Cinta"), .init(id: "seg", name: "Seguimiento", group: "Cinta"), .init(id: "cab", name: "Cabezal", group: "Cinta"), .init(id: "perd", name: "Pérdidas", group: "Cinta"),
        .init(id: "lin", name: "Líneas", group: "Pantalla"), .init(id: "ent", name: "Entrelazado", group: "Pantalla")]
    static let dvParams: [FXParam] = [.init(id: "blo", name: "Compresión", group: "Vídeo digital"), .init(id: "nit", name: "Nitidez dura", group: "Vídeo digital"), .init(id: "color", name: "Desgaste", group: "Vídeo digital")]
    static let vxParams: [FXParam] = [
        .init(id: "expo", name: "Exposición", group: "Cámara"), .init(id: "quem", name: "Quemado", group: "Cámara"), .init(id: "duro", name: "Sol duro", group: "Cámara"), .init(id: "cal", name: "Calidez", hi: 1.5, group: "Cámara"), .init(id: "sat", name: "Color Sony", hi: 1.6, group: "Cámara"), .init(id: "neg", name: "Negros lavados", group: "Cámara"),
        .init(id: "ojo", name: "Ojo de pez", group: "Lente"), .init(id: "esq", name: "Esquinas negras", group: "Lente"),
        .init(id: "def", name: "Definición", group: "Cinta"), .init(id: "nit", name: "Realce", hi: 1.6, group: "Cinta"), .init(id: "sang", name: "Sangrado", hi: 1.6, group: "Cinta"), .init(id: "ent", name: "Entrelazado", group: "Cinta"),
        .init(id: "ruido", name: "Ruido", hi: 1.5, group: "Cinta"), .init(id: "blo", name: "Compresión", hi: 1.5, group: "Cinta"), .init(id: "est", name: "Estela de luces", group: "Cinta")]
    static let medidoParams: [FXParam] = [
        .init(id: "gran", name: "Cantidad", hi: 0.8, group: "Grano"), .init(id: "tam", name: "Tamaño", lo: 0.6, hi: 3, group: "Grano"), .init(id: "cro", name: "Color", group: "Grano"), .init(id: "agl", name: "Aglomerado", group: "Grano"), .init(id: "integ", name: "Integración", group: "Grano"),
        .init(id: "gs", name: "En sombras", hi: 1.5, group: "Grano"), .init(id: "gm", name: "En medios", hi: 1.5, group: "Grano"), .init(id: "gh", name: "En luces", hi: 1.5, group: "Grano"), .init(id: "fps", name: "Cadencia", lo: 6, hi: 30, group: "Grano")]
    static func params(_ d: FXDef) -> [FXParam] { switch d.kind { case .film: return filmParams; case .grain: return grainParams; case .medido: return medidoParams; case .tape: return tapeParams; case .dv: return dvParams; case .vx: return vxParams; case .simple: return [] } }
    /// Tipo de película (respuesta de color) y ventanilla
    static let stocks: [(Double, String)] = [(0, "Neutra"), (1, "Luz día"), (2, "Tungsteno"), (3, "Diapositiva"), (4, "Desvaída"), (5, "Blanco y negro")]
    static let gates: [(Double, String)] = [(0, "Sin marco"), (4, "35 mm"), (3, "16 mm"), (1, "Super 8"), (2, "8 mm")]

    private static func g(_ gran: Double, _ tam: Double, _ rug: Double, _ cro: Double, _ fps: Double = 24, _ s: (Double, Double, Double) = (0.7, 1, 0.45), _ integ: Double = 0.35) -> [String: Double] {
        ["gran": gran, "tam": tam, "rug": rug, "cro": cro, "fps": fps, "gs": s.0, "gm": s.1, "gh": s.2, "integ": integ]
    }
    private static func film(_ id: String, _ name: String, _ tono: Double, suav: Double, hal: Double, temb: Double, parp: Double, suc: Double, ray: Double = 0, vin: Double, desg: Double = 0, bloom: Double = 0.15, marco: Double = 0, _ grain: [String: Double]) -> FXDef {
        FXDef(id: id, name: name, cat: "Película", kind: .film, v: ["tono": tono, "suav": suav, "hal": hal, "temb": temb, "parp": parp, "suc": suc, "ray": ray, "vin": vin, "desg": desg, "bloom": bloom, "marco": marco].merging(grain) { $1 })
    }
    private static func tape(_ id: String, _ name: String, _ a: [Double]) -> FXDef {
        FXDef(id: id, name: name, cat: "Cinta", kind: .tape, v: Dictionary(uniqueKeysWithValues: zip(["def", "sang", "halo", "ruido", "wob", "seg", "cab", "perd", "color", "lin", "ent"], a)))
    }
    private static func vx(_ id: String, _ name: String, _ a: [Double]) -> FXDef {
        FXDef(id: id, name: name, cat: "Cinta", kind: .vx, v: Dictionary(uniqueKeysWithValues: zip(["expo", "quem", "duro", "cal", "sat", "neg", "def", "nit", "sang", "ruido", "blo", "est", "ent", "ojo", "esq", "cuatro"], a)))
    }
    private static func medido(_ id: String, _ name: String, _ gran: Double, _ tam: Double, _ cro: Double, _ agl: Double) -> FXDef { FXDef(id: id, name: name, cat: "Grano", kind: .medido, v: ["gran": gran, "tam": tam, "cro": cro, "agl": agl, "integ": 0.65, "gs": 1, "gm": 1, "gh": 1, "fps": 24]) }
    private static func grain(_ id: String, _ name: String, _ v: [String: Double]) -> FXDef { FXDef(id: id, name: name, cat: "Grano", kind: .grain, v: v) }

    static let fx: [FXDef] = [
        film("f35", "35 mm", 1, suav: 0.10, hal: 0.45, temb: 0.18, parp: 0.12, suc: 0.08, vin: 0.22, g(0.34, 1.5, 0.35, 0.4)),
        film("f35t", "35 mm tungsteno", 2, suav: 0.10, hal: 1.0, temb: 0.18, parp: 0.12, suc: 0.08, vin: 0.25, bloom: 0.25, g(0.5, 1.7, 0.45, 0.45)),
        film("f35n", "35 mm neutro", 0, suav: 0.06, hal: 0.3, temb: 0.12, parp: 0.08, suc: 0.04, vin: 0.12, bloom: 0.1, g(0.32, 1.5, 0.35, 0.35)),
        film("f16", "16 mm", 1, suav: 0.32, hal: 0.5, temb: 0.4, parp: 0.3, suc: 0.3, ray: 0.12, vin: 0.35, desg: 0.12, bloom: 0.2, g(0.62, 2.3, 0.5, 0.32)),
        film("f16bn", "16 mm B/N", 5, suav: 0.3, hal: 0, temb: 0.4, parp: 0.3, suc: 0.3, ray: 0.12, vin: 0.35, bloom: 0.25, g(0.75, 2.4, 0.55, 0)),
        film("s8", "Super 8", 1, suav: 0.6, hal: 0.6, temb: 0.8, parp: 0.55, suc: 0.5, ray: 0.3, vin: 0.55, desg: 0.25, bloom: 0.25, marco: 1, g(0.8, 3.1, 0.6, 0.3, 18)),
        film("f8", "8 mm", 3, suav: 0.78, hal: 0.5, temb: 1.0, parp: 0.7, suc: 0.7, ray: 0.5, vin: 0.65, desg: 0.35, bloom: 0.2, g(0.92, 3.7, 0.65, 0.25, 16)),
        film("f35bn", "35 mm B/N", 5, suav: 0.1, hal: 0, temb: 0.18, parp: 0.12, suc: 0.1, vin: 0.25, g(0.6, 1.9, 0.5, 0)),
        film("diapo", "Diapositiva", 3, suav: 0.08, hal: 0.2, temb: 0, parp: 0, suc: 0.05, vin: 0.2, bloom: 0.1, g(0.26, 1.4, 0.3, 0.35)),
        film("caduca", "Bobina caducada", 4, suav: 0.45, hal: 0.3, temb: 0.6, parp: 0.5, suc: 0.7, ray: 0.5, vin: 0.45, desg: 0.5, bloom: 0.2, g(0.75, 2.7, 0.6, 0.4, 18)),
        film("mudo", "Cine mudo", 5, suav: 0.55, hal: 0, temb: 0.9, parp: 0.9, suc: 0.9, ray: 0.8, vin: 0.8, bloom: 0.2, marco: 4, g(0.8, 2.7, 0.6, 0, 16)),

        // Recorrido de la luz de la Sony DCR-VX1000 (Vx.metal), ajustado con fotogramas de varios filmers. De serie, blancos neutros y poco quemado
        //                                  expo  quem  duro  cal   color negro defin realc sang  ruido compr estel entre ojo   esq   4:3
        vx("vx1000", "VX1000",              [0.24, 0.45, 0.45, 0.42, 1.00, 0.20, 0.28, 0.45, 0.80, 0.15, 0.80, 0.35, 0.60]),
        vx("vx1000f", "VX1000 ojo de pez",  [0.24, 0.45, 0.45, 0.42, 1.00, 0.20, 0.28, 0.45, 0.80, 0.15, 0.80, 0.35, 0.60, 0.60, 0.60]),
        vx("vx1000c", "VX1000 4:3",         [0.24, 0.45, 0.45, 0.42, 1.00, 0.20, 0.28, 0.45, 0.80, 0.15, 0.80, 0.35, 0.60, 0.60, 0.70, 1.00]),
        vx("vx1000a", "VX1000 arena",       [0.24, 0.45, 0.45, 1.15, 1.00, 0.20, 0.28, 0.45, 0.80, 0.15, 0.80, 0.35, 0.60]),
        vx("vx1000t", "VX1000 atardecer",   [0.05, 0.55, 0.45, 1.10, 1.15, 0.20, 0.28, 0.45, 0.80, 0.18, 0.80, 0.45, 0.60]),
        vx("vx1000n", "VX1000 noche",       [0.12, 0.55, 0.25, 0.50, 0.90, 0.05, 0.35, 0.45, 0.80, 0.80, 0.70, 0.50, 0.60]),
        //                              def   sang  halo  ruido inest segui cabez pérd  desg  lín   entr
        tape("vhslimpio", "VHS limpio", [0.55, 0.52, 0.55, 0.10, 0.10, 0.00, 0.00, 0.00, 0.32, 0.10, 0.30]),
        tape("vhs", "VHS",             [0.45, 0.50, 0.45, 0.45, 0.45, 0.00, 0.55, 0.25, 0.35, 0.30, 0.60]),
        tape("vhsep", "VHS larga duración", [0.20, 0.70, 0.60, 0.75, 0.65, 0.25, 0.75, 0.50, 0.55, 0.30, 0.70]),
        tape("vhsmal", "VHS gastada",  [0.15, 0.85, 0.65, 1.00, 0.95, 0.85, 1.00, 0.95, 0.85, 0.35, 0.80]),
        tape("video8", "Video8",       [0.70, 0.35, 0.60, 0.35, 0.25, 0.00, 0.20, 0.15, 0.20, 0.20, 0.60]),
        tape("betacam", "Tele de los 90", [1.00, 0.14, 0.50, 0.16, 0.08, 0.00, 0.00, 0.00, 0.05, 0.20, 0.40]),
        FXDef(id: "minidv", name: "MiniDV", cat: "Cinta", kind: .dv, v: ["blo": 0.6, "nit": 0.6, "color": 0.3]),
        FXDef(id: "crt", name: "Tele de tubo", cat: "Cinta", blur: true), FXDef(id: "nieve", name: "Sin señal", cat: "Cinta"),

        medido("mfino", "Foto fino", 0.17, 1.0, 0.12, 0), medido("mmedio", "Foto medio", 0.2, 1.4, 0.12, 0), medido("mfuerte", "Foto fuerte", 0.27, 1.9, 0.12, 0.2), medido("mbn", "Foto B/N", 0.28, 1.6, 0, 0.25),
        grain("g50", "35 mm · 50", g(0.28, 1.3, 0.3, 0.3)), grain("g250", "35 mm · 250", g(0.45, 1.6, 0.4, 0.35)), grain("g500", "35 mm · 500", g(0.58, 1.8, 0.45, 0.4)), grain("g800", "35 mm · 800", g(0.7, 2.0, 0.5, 0.4)),
        grain("g16", "16 mm", g(0.8, 2.6, 0.5, 0.3)), grain("gs8", "Super 8", g(0.9, 3.2, 0.6, 0.28, 18)), grain("g8", "8 mm", g(1.0, 3.8, 0.65, 0.25, 16)),
        grain("gbn", "B/N · 400", g(0.7, 2.0, 0.55, 0)), grain("gbn32", "B/N · 3200", g(1.05, 2.9, 0.75, 0, 24, (0.9, 1, 0.5), 0.6)),

        .init(id: "halacion", name: "Halación", cat: "Luz", kind: .film, v: ["hal": 1.1]), .init(id: "sueno", name: "Filtro difusor", cat: "Luz", blur: true),
        .init(id: "rayos", name: "Rayos", cat: "Luz", blur: true), .init(id: "destello", name: "Destello", cat: "Luz", blur: true), .init(id: "polvo", name: "Polvo y pelos", cat: "Luz", kind: .film, v: ["suc": 0.95, "ray": 0.35]),
        .init(id: "vineta", name: "Viñeta", cat: "Óptica", kind: .film, v: ["vin": 0.9]), .init(id: "cromatica", name: "Aberración", cat: "Óptica"), .init(id: "desenfoque", name: "Desenfoque", cat: "Óptica", blur: true), .init(id: "desenfpulso", name: "Foco vivo", cat: "Óptica", blur: true),
        .init(id: "tilt", name: "Basculante", cat: "Óptica", blur: true), .init(id: "movimiento", name: "Movimiento", cat: "Óptica"), .init(id: "radial", name: "Zoom radial", cat: "Óptica"), .init(id: "girozoom", name: "Giro radial", cat: "Óptica"), .init(id: "ojopez", name: "Ojo de pez", cat: "Óptica"),
        .init(id: "camara", name: "Cámara en mano", cat: "Cámara"), .init(id: "zoomlento", name: "Zoom lento", cat: "Cámara"), .init(id: "golpe", name: "Golpe de zoom", cat: "Cámara"), .init(id: "temblor", name: "Temblor", cat: "Cámara"), .init(id: "parpadeo", name: "Parpadeo", cat: "Cámara"), .init(id: "estrobo", name: "Estrobo", cat: "Cámara"),
        .init(id: "rgb", name: "RGB", cat: "Digital"), .init(id: "glitch", name: "Glitch", cat: "Digital"), .init(id: "bloques", name: "Datos rotos", cat: "Digital"), .init(id: "entrelazado", name: "Entrelazado", cat: "Digital"), .init(id: "pixel", name: "Píxel", cat: "Digital"),
        .init(id: "eco", name: "Eco", cat: "Extra"), .init(id: "clones", name: "Clones", cat: "Extra"), .init(id: "dos", name: "Doble", cat: "Extra"), .init(id: "tres", name: "Triple", cat: "Extra"), .init(id: "rejilla", name: "Collage", cat: "Extra"),
        .init(id: "espejo", name: "Espejo", cat: "Extra"), .init(id: "espejo4", name: "Espejo ×4", cat: "Extra"), .init(id: "caleido", name: "Caleidoscopio", cat: "Extra"), .init(id: "ondas", name: "Ondas", cat: "Extra"), .init(id: "gota", name: "Gota", cat: "Extra"), .init(id: "remolino", name: "Remolino", cat: "Extra"),
        .init(id: "cristal", name: "Cristal", cat: "Extra"), .init(id: "calor", name: "Calor", cat: "Extra"), .init(id: "semitono", name: "Semitono", cat: "Extra"), .init(id: "poster", name: "Póster", cat: "Extra"), .init(id: "boceto", name: "Boceto", cat: "Extra", blur: true), .init(id: "duotono", name: "Duotono", cat: "Extra"),
        .init(id: "termica", name: "Térmica", cat: "Extra"), .init(id: "nocturna", name: "Visión nocturna", cat: "Extra"), .init(id: "negativo", name: "Negativo", cat: "Extra"), .init(id: "selectivo", name: "Solo rojo", cat: "Extra"), .init(id: "neon", name: "Bordes", cat: "Extra"), .init(id: "latido", name: "Latido", cat: "Extra"), .init(id: "cinta", name: "Desfile", cat: "Extra"),
    ]
    static let filmCats = ["Película", "Cinta", "Grano"], fxCats = ["Luz", "Óptica", "Cámara", "Digital", "Extra"]
    static func analog(_ f: FXUse) -> Bool { fxDef(f.id).map { filmCats.contains($0.cat) } ?? false }
    static func fxDef(_ id: String) -> FXDef? { fx.first { $0.id == id } }

    static let trans: [FXDef] = [
        .init(id: "fundido", name: "Fundido", cat: "Cine"), .init(id: "negro", name: "A negro", cat: "Cine"), .init(id: "blanco", name: "A blanco", cat: "Cine"), .init(id: "proyector", name: "Salto de proyector", cat: "Cine"), .init(id: "bobina", name: "Fin de bobina", cat: "Cine"),
        .init(id: "quemado", name: "Celuloide quemado", cat: "Cine"), .init(id: "cinta", name: "Corte de cinta", cat: "Cine"), .init(id: "brillo", name: "Por luminosidad", cat: "Cine"), .init(id: "flash", name: "Flash", cat: "Cine"), .init(id: "desenfoque", name: "Desenfoque", cat: "Cine"), .init(id: "tinta", name: "Tinta", cat: "Cine"),
        .init(id: "fuga", name: "Fuga de luz", cat: "Fugas"), .init(id: "fugafranja", name: "Franja", cat: "Fugas"), .init(id: "fugahaz", name: "Haz", cat: "Fugas"), .init(id: "fugavelo", name: "Velo", cat: "Fugas"), .init(id: "fugaborde", name: "Borde rojo", cat: "Fugas"),
        .init(id: "acercar", name: "Acercar", cat: "Cámara"), .init(id: "alejar", name: "Alejar", cat: "Cámara"), .init(id: "giro", name: "Giro", cat: "Cámara"), .init(id: "latigoizq", name: "Barrido izq.", cat: "Cámara"), .init(id: "latigoder", name: "Barrido der.", cat: "Cámara"), .init(id: "latigoarriba", name: "Barrido arriba", cat: "Cámara"), .init(id: "temblor", name: "Temblor", cat: "Cámara"),
        .init(id: "empujarizq", name: "Empujar izq.", cat: "Mover"), .init(id: "empujarder", name: "Empujar der.", cat: "Mover"), .init(id: "empujararriba", name: "Empujar arriba", cat: "Mover"), .init(id: "empujarabajo", name: "Empujar abajo", cat: "Mover"), .init(id: "cubrir", name: "Cubrir", cat: "Mover"), .init(id: "barrido", name: "Cortina", cat: "Mover"), .init(id: "diagonal", name: "Diagonal", cat: "Mover"),
        .init(id: "circulo", name: "Iris abre", cat: "Mover"), .init(id: "cierre", name: "Iris cierra", cat: "Mover"),
        .init(id: "glitch", name: "Glitch", cat: "Digital"), .init(id: "rgb", name: "RGB", cat: "Digital"), .init(id: "pixel", name: "Píxel", cat: "Digital"),
        .init(id: "puertas", name: "Puertas", cat: "Extra"), .init(id: "cubo", name: "Cubo", cat: "Extra"), .init(id: "reloj", name: "Reloj", cat: "Extra"), .init(id: "persianas", name: "Persianas", cat: "Extra"), .init(id: "estirar", name: "Estirar", cat: "Extra"), .init(id: "ondas", name: "Ondas", cat: "Extra"), .init(id: "mosaico", name: "Mosaico", cat: "Extra"), .init(id: "caleido", name: "Caleidoscopio", cat: "Extra"),
    ]
    static let transCats = ["Cine", "Fugas", "Cámara", "Mover", "Digital", "Extra"]

    /// Claves de los ajustes: nombre, icono y si va de −1 a 1 (o de 0 a 1)
    static let adjust: [(id: String, name: String, icon: String, bi: Bool)] = [
        ("expo", "Exposición", "sun.max", true), ("contraste", "Contraste", "circle.lefthalf.filled", true), ("luces", "Luces", "circle.bottomhalf.filled", true),
        ("sombras", "Sombras", "circle.tophalf.filled", true), ("blancos", "Blancos", "circle", true), ("negros", "Negros", "circle.fill", true),
        ("sat", "Saturación", "drop.halffull", true), ("viveza", "Viveza", "paintpalette", true), ("temp", "Temperatura", "thermometer.medium", true), ("tinte", "Tinte", "eyedropper.halffull", true),
        ("nitidez", "Nitidez", "triangle", false), ("claridad", "Claridad", "aqi.medium", true), ("limpia", "Reducción del ruido", "aqi.low", false), ("fade", "Atenuado", "cloud.fog", false), ("vineta", "Viñeta", "circle.dashed", true), ("grano", "Grano", "circle.dotted", false),
    ]

    /// Color por tonos: h0…h7 matiz, s0…s7 saturación, l0…l7 luminosidad
    static let bands: [(String, Double)] = [("Rojo", 0), ("Naranja", 30), ("Amarillo", 60), ("Verde", 120), ("Aguamarina", 180), ("Azul", 230), ("Morado", 275), ("Magenta", 320)]
    /// Tono dividido: zona, clave del tono, clave de la intensidad y tono de partida
    static let split: [(String, String, String, Double)] = [("Sombras", "shT", "shS", 0.55), ("Medios", "mdT", "mdS", 0.08), ("Luces", "hiT", "hiS", 0.11)]
    /// Marcos: clave, nombre, número en el sombreador, color de partida y si llevan texto
    static let marcos: [(id: String, name: String, st: Double, color: RGBA, text: Bool)] = [
        ("liso", "Liso", 1, .white, false), ("polaroid", "Polaroid", 2, RGBA(0.957, 0.941, 0.92), false), ("instax", "Instax", 4, RGBA(0.98, 0.98, 0.98), false), ("tinta", "Tinta", 6, .white, false),
        ("escaner", "Escáner", 7, .white, true), ("peli35", "Película 35", 8, RGBA(0.02, 0.02, 0.02), false), ("tira", "Tira 35 mm", 9, RGBA(0.02, 0.02, 0.02), true)]
    static func filterName(_ id: String) -> String { Filtros.def(id)?.name ?? viejos.first { $0.id == id }?.name ?? (id.hasPrefix("lut:") ? String(id.dropFirst(4).dropLast(5)) : "Filtro") }

    static let blends: [(String, String, String)] = [
        ("normal", "Normal", "CISourceOverCompositing"), ("pantalla", "Trama", "CIScreenBlendMode"), ("multiplicar", "Multiplicar", "CIMultiplyBlendMode"),
        ("superponer", "Superponer", "CIOverlayBlendMode"), ("luzsuave", "Luz suave", "CISoftLightBlendMode"), ("luzfuerte", "Luz fuerte", "CIHardLightBlendMode"),
        ("aclarar", "Aclarar", "CILightenBlendMode"), ("oscurecer", "Oscurecer", "CIDarkenBlendMode"), ("sumar", "Sumar", "CIAdditionCompositing"),
        ("diferencia", "Diferencia", "CIDifferenceBlendMode"), ("exclusion", "Exclusión", "CIExclusionBlendMode"), ("subexponer", "Subexponer", "CIColorBurnBlendMode"),
        ("sobreexponer", "Sobreexponer", "CIColorDodgeBlendMode"), ("color", "Color", "CIColorBlendMode"), ("luminosidad", "Luminosidad", "CILuminosityBlendMode")]

    static let masks: [(String, String, String, Double)] = [
        ("linea", "Línea", "line.diagonal", 0), ("espejo", "Espejo", "equal", 1), ("circulo", "Círculo", "circle", 2),
        ("rect", "Rectángulo", "rectangle", 3)]

    // MARK: Filtros (receta → tabla 3D). Fáciles de portar: solo números.
    struct Recipe {
        var con = 0.0, sat = 1.0, temp = 0.0, tint = 0.0, fade = 0.0, exp = 0.0
        var sh = (0.0, 0.0, 0.0), hi = (0.0, 0.0, 0.0)    // color que se suma en sombras y luces
        var bw = 0.0, soft = 0.0                          // blanco y negro, hombro suave en luces
        var skin = 0.0, green = 0.0, blue = 0.0           // calidez de naranjas, verdes hacia oliva, azules hacia petróleo
    }
    struct FilterDef: Identifiable { let id: String; let name: String; let cat: String; let r: Recipe }
    /// Los filtros de la 0.2: ya no salen en la lista, pero los proyectos que los usan se siguen viendo igual
    static let viejos: [FilterDef] = [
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
        .init(id: "vivo", name: "Vivo", cat: "Extra", r: .init(con: 0.14, sat: 1.3, exp: 0.03)),
        .init(id: "tropico", name: "Trópico", cat: "Extra", r: .init(con: 0.1, sat: 1.25, temp: 0.08, exp: 0.05, hi: (0.03, 0.01, 0), blue: 0.5)),
        .init(id: "neon", name: "Neón", cat: "Extra", r: .init(con: 0.2, sat: 1.35, temp: -0.05, tint: 0.1, sh: (0.02, -0.02, 0.08), hi: (0.03, -0.01, 0.03))),
        .init(id: "atardecer", name: "Atardecer", cat: "Extra", r: .init(con: 0.1, sat: 1.18, temp: 0.16, tint: 0.06, sh: (0.05, 0, 0.04), hi: (0.06, 0.01, -0.05))),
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
        ("proyector", "Proyector", "Analógico"), ("arranque", "Proyector arranca", "Analógico"), ("obturador", "Obturador réflex", "Analógico"), ("carrete", "Pasar carrete", "Analógico"), ("cintadentro", "Meter la cinta", "Analógico"), ("rebobinar", "Rebobinar", "Analógico"), ("soplido", "Soplido de cinta", "Analógico"), ("vinilo", "Vinilo", "Analógico"), ("estatica", "Tele sin señal", "Analógico"),
        ("whoosh", "Whoosh", "Movimiento"), ("whoosh2", "Whoosh largo", "Movimiento"), ("swish", "Swish", "Movimiento"), ("subida", "Subida", "Movimiento"), ("bajada", "Bajada", "Movimiento"),
        ("impacto", "Impacto", "Impactos"), ("boom", "Boom", "Impactos"), ("golpe", "Golpe", "Impactos"), ("palmada", "Palmada", "Impactos"), ("platillo", "Platillo", "Impactos"), ("latido", "Latido", "Impactos"),
        ("clic", "Clic", "Detalles"), ("tecla", "Tecla", "Detalles"), ("pop", "Pop", "Detalles"), ("aviso", "Aviso", "Detalles"), ("campana", "Campana", "Detalles"), ("bip", "Bip de censura", "Detalles"), ("glitch", "Glitch", "Detalles"),
        ("lluvia", "Lluvia", "Ambiente"), ("viento", "Viento", "Ambiente")]
    static let sfxCats = ["Analógico", "Movimiento", "Impactos", "Detalles", "Ambiente"]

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
        add("Cine") { $0.font = "Didot-Bold"; $0.spacing = 0.18; $0.upper = true; $0.size = 0.055 }
        add("Título ancho") { $0.font = "HelveticaNeue-Thin"; $0.spacing = 0.42; $0.upper = true; $0.size = 0.05 }
        add("Futura") { $0.font = "Futura-Bold"; $0.upper = true; $0.spacing = 0.04; $0.color = RGBA(hex: 0xE8D9B5) }
        add("Años 70") { $0.font = "Cochin-BoldItalic"; $0.color = RGBA(hex: 0xF0B24A); $0.shadow = 0.6; $0.size = 0.11 }
        add("Fecha de cámara") { $0.font = "CourierNewPS-BoldMT"; $0.color = RGBA(hex: 0xFF7A1F); $0.shadowColor = RGBA(hex: 0xFF3A00); $0.glow = 0.35; $0.size = 0.05; $0.spacing = 0.06 }
        add("Videocámara") { $0.font = "Menlo-Bold"; $0.upper = true; $0.shadow = 1; $0.size = 0.05; $0.align = 0 }
        add("Etiqueta") { $0.bg = RGBA(hex: 0xF1ECE0); $0.color = RGBA(hex: 0x1A1816); $0.bgPerLine = true; $0.bgRound = 0.12 }
        add("Etiqueta negra") { $0.bg = RGBA(0, 0, 0, 0.75); $0.bgPerLine = true; $0.bgRound = 0.12 }
        add("Contorno") { $0.font = "AvenirNext-Heavy"; $0.strokeW = 0.5 }
        add("Titular") { $0.font = "HelveticaNeue-CondensedBlack"; $0.upper = true; $0.size = 0.11; $0.lineGap = 0.86 }
        add("Máquina") { $0.font = "AmericanTypewriter-Bold"; $0.bg = RGBA(hex: 0xEFE3CB); $0.color = RGBA(hex: 0x2B2118); $0.bgRound = 0; $0.size = 0.055 }
        add("A mano") { $0.font = "BradleyHandITCTT-Bold"; $0.size = 0.09 }
        return o
    }
    static func captionPresets() -> [(String, TextStyle)] {
        var o: [(String, TextStyle)] = []
        func add(_ n: String, _ f: (inout TextStyle) -> Void) { var s = TextStyle(); s.size = 0.062; f(&s); o.append((n, s)) }
        add("Clásico") { $0.shadow = 0.5 }
        add("Cine") { $0.font = "HelveticaNeue-Bold"; $0.color = RGBA(hex: 0xF4DE7A); $0.strokeW = 0.25; $0.size = 0.05 }
        add("Revelar") { $0.font = "AvenirNext-Bold"; $0.shadow = 0.5; $0.hl = "revelar" }
        add("Elegante") { $0.font = "Didot-Bold"; $0.spacing = 0.06; $0.size = 0.052; $0.shadow = 0.5; $0.hl = "revelar" }
        add("Caja") { $0.font = "Georgia-Bold"; $0.shadow = 0.4; $0.hl = "caja"; $0.hlColor = RGBA(hex: 0xC2391F) }
        add("Karaoke") { $0.font = "AvenirNext-Heavy"; $0.strokeW = 0.5; $0.hl = "color"; $0.hlText = RGBA(hex: 0xFFD60A) }
        add("Una a una") { $0.font = "HelveticaNeue-CondensedBlack"; $0.upper = true; $0.strokeW = 0.4; $0.size = 0.13; $0.hl = "una" }
        add("Titular") { $0.font = "Futura-CondensedExtraBold"; $0.upper = true; $0.strokeW = 0.5; $0.size = 0.08; $0.hl = "salto"; $0.hlText = RGBA(hex: 0xFFD60A) }
        add("Banda negra") { $0.bg = RGBA(0, 0, 0, 0.7); $0.bgPerLine = true; $0.bgRound = 0.12; $0.size = 0.052; $0.font = "HelveticaNeue-Bold" }
        add("Videocámara") { $0.font = "Menlo-Bold"; $0.upper = true; $0.shadow = 1; $0.size = 0.045 }
        return o
    }
}
