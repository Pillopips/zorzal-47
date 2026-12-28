import Foundation
import CoreGraphics

// Formato del proyecto: JSON puro, sin nada propio de iOS, para poder abrirlo luego en Android y en el navegador.
// Tiempos en segundos. Posiciones en fracción del lienzo desde el centro, con Y hacia abajo.

func newID() -> String { String(UUID().uuidString.prefix(8)).lowercased() }

struct RGBA: Codable, Hashable {
    var r = 1.0, g = 1.0, b = 1.0, a = 1.0
    init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
    init(hex: UInt32, a: Double = 1) {
        self.init(Double((hex >> 16) & 255) / 255, Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255, a)
    }
    static let white = RGBA(1, 1, 1), black = RGBA(0, 0, 0), clear = RGBA(0, 0, 0, 0)
}

enum MediaKind: String, Codable { case video, photo, audio }

struct MediaRef: Codable, Hashable {
    var file: String
    var kind: MediaKind
    var width = 1080.0
    var height = 1920.0
    var duration = 0.0
    var hasAudio = false
    /// 1 = derecho, 6 = girado 90°, 3 = 180°, 8 = 270° (como EXIF)
    var orientation = 1
}

struct Xform: Codable, Hashable {
    var x = 0.0, y = 0.0, scale = 1.0, rot = 0.0, opacity = 1.0
}

struct Keyframe: Codable, Hashable {
    var t: Double
    var v: Xform
    var volume = 1.0
    var ease = "suave"
}

struct SpeedPoint: Codable, Hashable { var x: Double; var v: Double }
/// `car` y `cal`: Carácter y Calidez, de −1 a 1 (solo en los filtros que los tienen) · `luz`: cuánto detalle del original se devuelve a las luces, de 0 a 1
struct FilterUse: Codable, Hashable { var id: String; var k = 1.0; var car: Double? = nil; var cal: Double? = nil; var luz: Double? = nil }
/// Marco alrededor de un clip o de todo el vídeo. `vivo`: el filo se rehace en cada fotograma, como en una copia proyectada
struct MarcoUse: Codable, Hashable { var id: String; var grosor = 0.3; var color = RGBA.white; var esquinas = 0.0; var sombra = 0.0; var irr = 0.5; var semilla = 0; var vivo = false; var texto = "PIPS 400" }
/// `p`: controles finos tocados por el usuario; los que no están usan el valor del preajuste
struct FXUse: Codable, Hashable { var id: String; var k = 0.6; var speed = 1.0; var p: [String: Double]? = nil }
struct AnimUse: Codable, Hashable { var id: String; var dur = 0.5 }
struct TransUse: Codable, Hashable { var id: String; var dur = 0.5 }
struct CropRect: Codable, Hashable { var x = 0.0, y = 0.0, w = 1.0, h = 1.0 }

struct MaskUse: Codable, Hashable {
    var id: String
    var x = 0.0, y = 0.0, w = 0.6, h = 0.6, rot = 0.0, feather = 0.05, round = 0.0
    var invert = false
}
struct ChromaUse: Codable, Hashable {
    var color = RGBA(0, 1, 0)
    var tol = 0.35, soft = 0.12, spill = 0.6
}
struct CutUse: Codable, Hashable {
    var mode = "persona"
    var matte = ""          // vídeo en grises con la silueta
    var from = 0.0          // segundo del original donde empieza la silueta
    var stroke = "no"       // no, liso, doble, neon, sombra
    var strokeW = 0.4
    var strokeColor = RGBA.white
    var invert = false
}

/// Vídeo con los fotogramas inventados para la cámara lenta: mismos tiempos que el original desde el segundo `from`.
/// `pasos`: en cuántas partes se ha dividido cada hueco entre dos fotogramas de verdad (una cifra hexadecimal por hueco), empezando en el fotograma del segundo `ini`
struct FluidoUse: Codable, Hashable { var file: String; var from: Double; var dur: Double; var pasos: String; var fps = 30.0; var ini: Double? = nil }

/// Estabilizado: archivo con lo medido (de `from` a `hasta`, en segundos del original) e intensidad
struct EstabUse: Codable, Hashable { var file: String; var k = 0.4; var from = 0.0; var hasta = 0.0 }

/// Sonido de la VX1000: intensidad y cuánto se adelantan los golpes. ruido y tipo eran de los anteriores: ya no se usan, pero están en los proyectos guardados
/// ver: con qué versión del efecto se hizo; los que no lleven la de ahora se rehacen al abrir el proyecto
struct SonidoVX: Codable, Hashable { static let actual = 3; var k = 1.0; var golpe = 0.5; var ruido = 0.5; var tipo: Int? = nil; var ver: Int? = SonidoVX.actual }

struct OriginalMedia: Codable, Hashable { var media: MediaRef; var srcStart: Double; var srcDur: Double }

struct Clip: Codable, Hashable, Identifiable {
    var id = newID()
    var media: MediaRef
    var srcStart = 0.0
    var srcDur = 3.0
    var start = 0.0         // solo capas; en la pista principal se calcula
    var lane = 0
    var speed = 1.0
    var curve: [SpeedPoint]? = nil
    var curveName: String? = nil
    var keepPitch = true
    var reversedFrom: OriginalMedia? = nil
    var volume = 1.0
    var fadeIn = 0.0
    var fadeOut = 0.0
    var voiceFX: String? = nil
    var enhance = false
    var audioFile: String? = nil    // sonido ya tratado (efecto de voz / voz limpia), mismo tiempo que el original
    var xf = Xform()
    var fill = false                // rellenar el lienzo en vez de encajar
    var flipH = false
    var flipV = false
    var crop = CropRect()
    var adjust: [String: Double] = [:]
    var filter: FilterUse? = nil
    var fx: [FXUse] = []
    var cut: CutUse? = nil
    var chroma: ChromaUse? = nil
    var mask: MaskUse? = nil
    var marco: MarcoUse? = nil
    var blend = "normal"
    var animIn: AnimUse? = nil
    var animOut: AnimUse? = nil
    var animLoop: AnimUse? = nil
    var kfs: [Keyframe] = []
    var trans: TransUse? = nil      // transición hacia el siguiente clip
    var sticker = false
    // Lo añadido después de la 0.7 va opcional: así se abren los proyectos antiguos
    var fluido: FluidoUse? = nil    // cámara lenta fluida
    var estab: EstabUse? = nil      // estabilizar
    var vxSon: SonidoVX? = nil      // sonido VX1000 (va dentro de audioFile, como los efectos de voz)

    var dur: Double {
        if media.kind == .photo { return max(0.1, srcDur) }
        if let c = curve, c.count > 1 { return max(0.05, srcDur * SpeedMap.meanInverse(c)) }
        return max(0.05, srcDur / max(0.05, speed))
    }
    /// Relación de aspecto visible (con giro del original y recorte)
    var aspect: Double {
        let swap = media.orientation == 6 || media.orientation == 8
        let w = (swap ? media.height : media.width) * crop.w, h = (swap ? media.width : media.height) * crop.h
        return max(0.01, w / max(1, h))
    }
}

struct WordT: Codable, Hashable { var s: String; var t: Double; var d: Double }

struct TextStyle: Codable, Hashable {
    var font = "AvenirNext-Bold"
    var size = 0.075                 // fracción del ancho del lienzo
    var color = RGBA.white
    var strokeColor = RGBA.black
    var strokeW = 0.0
    var bg = RGBA.clear
    var bgRound = 0.3
    var bgPerLine = false
    var shadow = 0.0
    var shadowColor = RGBA.black
    var glow = 0.0
    var align = 1                    // 0 izquierda, 1 centro, 2 derecha
    var spacing = 0.0
    var lineGap = 1.0
    var upper = false
    var maxW = 0.86
    // Subtítulos: cómo se marca la palabra que suena
    var hl = "no"                    // no, color, caja, salto, revelar, una
    var hlColor = RGBA(hex: 0xFFD60A)
    var hlText = RGBA.white
}

struct TextItem: Codable, Hashable, Identifiable {
    var id = newID()
    var text = ""
    var start = 0.0
    var dur = 3.0
    var lane = 0
    var style = TextStyle()
    var xf = Xform()
    var kfs: [Keyframe] = []
    var animIn: AnimUse? = nil
    var animOut: AnimUse? = nil
    var animLoop: AnimUse? = nil
    var caption = false
    var words: [WordT] = []
}

struct AudioItem: Codable, Hashable, Identifiable {
    var id = newID()
    var file: String
    var name: String
    var kind = "musica"              // musica, voz, efecto
    var start = 0.0
    var srcStart = 0.0
    var srcDur = 0.0
    var fileDur = 0.0
    var lane = 0
    var speed = 1.0
    var keepPitch = true
    var volume = 1.0
    var fadeIn = 0.0
    var fadeOut = 0.0
    var voiceFX: String? = nil
    var enhance = false
    var audioFile: String? = nil
    var beats: [Double] = []         // en segundos del archivo
    var dur: Double { max(0.05, srcDur / max(0.05, speed)) }
}

/// Capa de efecto, filtro o ajuste que actúa sobre todo lo que tiene debajo
struct LayerFX: Codable, Hashable, Identifiable {
    var id = newID()
    var kind = "efecto"              // efecto, filtro, ajuste
    var start = 0.0
    var dur = 3.0
    var lane = 0
    var fx: FXUse? = nil
    var filter: FilterUse? = nil
    var adjust: [String: Double] = [:]
}

struct Canvas: Codable, Hashable {
    var ratio = "9:16"
    var bg = "color"                 // color, borroso
    var color = RGBA.black
    var blur = 0.5
    static let ratios: [(String, Double)] = [("9:16", 9/16.0), ("3:4", 3/4.0), ("4:5", 4/5.0), ("1:1", 1), ("4:3", 4/3.0), ("16:9", 16/9.0), ("2.35:1", 2.35)]
    var aspect: Double { Canvas.ratios.first { $0.0 == ratio }?.1 ?? 9/16.0 }
}

struct Project: Codable, Hashable, Identifiable {
    var format = 1
    var id = newID()
    var name = "Sin título"
    var created = Date()
    var modified = Date()
    var canvas = Canvas()
    var fps = 30
    var res = 1080
    var main: [Clip] = []
    var overlays: [Clip] = []
    var texts: [TextItem] = []
    var audios: [AudioItem] = []
    var layers: [LayerFX] = []
    var muteMain = false
    var hideCaptions = false
    var marco: MarcoUse? = nil

    /// Duración real de la transición i (no puede comerse más de la mitad de cada clip)
    func transDur(_ i: Int) -> Double {
        guard i >= 0, i + 1 < main.count, let t = main[i].trans else { return 0 }
        return max(0, min(t.dur, main[i].dur * 0.5, main[i + 1].dur * 0.5))
    }
    func mainStarts() -> [Double] {
        var out: [Double] = [], t = 0.0
        for i in main.indices { out.append(t); t += main[i].dur - transDur(i) }
        return out
    }
    var mainDuration: Double {
        guard let l = main.last, let s = mainStarts().last else { return 0 }
        return s + l.dur
    }
    var duration: Double {
        var d = mainDuration
        if main.isEmpty {
            for o in overlays { d = max(d, o.start + o.dur) }
            for a in audios { d = max(d, a.start + a.dur) }
            for x in texts { d = max(d, x.start + x.dur) }
        } else {
            for o in overlays { d = max(d, o.start + o.dur) }
        }
        return d
    }
    func canvasSize(short: Double) -> CGSize {
        let a = canvas.aspect
        func even(_ v: Double) -> Double { (v / 2).rounded() * 2 }
        return a <= 1 ? CGSize(width: even(short), height: even(short / a)) : CGSize(width: even(short * a), height: even(short))
    }
}

// MARK: - Velocidad

enum SpeedMap {
    /// Velocidad en x (0…1 del original), con curva suave entre puntos y en escala logarítmica
    static func value(_ pts: [SpeedPoint], _ x: Double) -> Double {
        guard let f = pts.first, let l = pts.last else { return 1 }
        if x <= f.x { return f.v }
        if x >= l.x { return l.v }
        for i in 0..<(pts.count - 1) where x <= pts[i + 1].x {
            let a = pts[i], b = pts[i + 1]
            var k = (x - a.x) / max(1e-6, b.x - a.x)
            k = k * k * (3 - 2 * k)
            return exp(log(a.v) + (log(b.v) - log(a.v)) * k)
        }
        return l.v
    }
    static let steps = 48
    static func meanInverse(_ pts: [SpeedPoint]) -> Double {
        var s = 0.0
        for i in 0..<steps { s += 1 / max(0.05, value(pts, (Double(i) + 0.5) / Double(steps))) }
        return s / Double(steps)
    }
    /// Límites (original → línea de tiempo) para montar el clip a trozos
    static func segments(_ c: Clip) -> [(src: Double, srcEnd: Double, out: Double, outEnd: Double)] {
        guard c.media.kind == .video, let p = c.curve, p.count > 1 else {
            return [(c.srcStart, c.srcStart + c.srcDur, 0, c.dur)]
        }
        var r: [(Double, Double, Double, Double)] = [], o = 0.0
        let ds = c.srcDur / Double(steps)
        for i in 0..<steps {
            let v = max(0.05, value(p, (Double(i) + 0.5) / Double(steps)))
            let d = ds / v
            r.append((c.srcStart + ds * Double(i), c.srcStart + ds * Double(i + 1), o, o + d))
            o += d
        }
        return r
    }
    typealias Tramo = (src: Double, srcEnd: Double, out: Double, outEnd: Double)
    /// Parte un tramo por a y b (segundos del original): antes, dentro y después, en orden
    static func reparte(_ x: Tramo, _ a: Double, _ b: Double) -> [(tramo: Tramo, dentro: Bool)] {
        let k = (x.outEnd - x.out) / max(1e-9, x.srcEnd - x.src), p = min(x.srcEnd, max(x.src, a)), q = max(p, min(x.srcEnd, b))
        return [(x.src, p, false), (p, q, true), (q, x.srcEnd, false)].filter { $0.1 > $0.0 + 1e-6 }.map { (($0.0, $0.1, x.out + ($0.0 - x.src) * k, x.out + ($0.1 - x.src) * k), $0.2) }
    }
    /// De segundo dentro del clip (línea de tiempo) a segundo del original
    static func source(_ c: Clip, _ t: Double) -> Double {
        if c.media.kind != .video { return c.srcStart }
        for s in segments(c) where t <= s.outEnd {
            return s.src + (t - s.out) / max(1e-6, s.outEnd - s.out) * (s.srcEnd - s.src)
        }
        return c.srcStart + c.srcDur
    }
    /// De segundo del original a segundo dentro del clip (lo contrario de `source`)
    static func out(_ c: Clip, _ src: Double) -> Double {
        if c.media.kind != .video { return 0 }
        for s in segments(c) where src <= s.srcEnd { return max(0, s.out + (src - s.src) / max(1e-6, s.srcEnd - s.src) * (s.outEnd - s.out)) }
        return c.dur
    }
    /// El trozo a…b de una curva, estirado a 0…1. Las velocidades de cada momento no cambian
    static func crop(_ p: [SpeedPoint], _ a: Double, _ b: Double) -> [SpeedPoint] {
        let w = max(1e-6, b - a)
        return [SpeedPoint(x: 0, v: value(p, a))] + p.filter { $0.x > a + 0.004 && $0.x < b - 0.004 }.map { SpeedPoint(x: ($0.x - a) / w, v: $0.v) } + [SpeedPoint(x: 1, v: value(p, b))]
    }
    /// Acorta o alarga un clip con curva `d` segundos de la línea de tiempo por un lado, sin tocar la velocidad del resto
    static func trim(_ c: inout Clip, left: Bool, _ d: Double) {
        guard let p = c.curve, p.count > 1 else { return }
        let D = c.dur, S = c.srcDur, want = max(0.1, left ? D - d : D + d)
        if want < D {
            var lo = 0.0, hi = 1.0      // parte que se queda
            for _ in 0..<22 {
                let k = (lo + hi) / 2, q = left ? crop(p, 1 - k, 1) : crop(p, 0, k)
                if S * k * meanInverse(q) < want { lo = k } else { hi = k }
            }
            let k = max(0.002, hi)
            c.curve = left ? crop(p, 1 - k, 1) : crop(p, 0, k)
            if left { c.srcStart += S * (1 - k) }
            c.srcDur = S * k
        } else {
            let v = left ? p[0].v : p[p.count - 1].v, free = left ? c.srcStart : c.media.duration - c.srcStart - S
            let e = min(max(0, free), (want - D) * v), n = S + e
            guard e > 1e-4 else { return }
            var q = p.map { SpeedPoint(x: ($0.x * S + (left ? e : 0)) / n, v: $0.v) }
            // Si el borde ya era recto basta con estirarlo; si no, se añade un tramo recto
            if left { if p[1].v == v { q[0].x = 0 } else { q.insert(SpeedPoint(x: 0, v: v), at: 0) } }
            else { if p[p.count - 2].v == v { q[q.count - 1].x = 1 } else { q.append(SpeedPoint(x: 1, v: v)) } }
            c.curve = q; c.srcDur = n; if left { c.srcStart -= e }
        }
    }
    static let presets: [(String, String, [SpeedPoint])] = [
        ("montaje", "Montaje", [.init(x: 0, v: 1), .init(x: 0.2, v: 5), .init(x: 0.4, v: 0.5), .init(x: 0.6, v: 0.5), .init(x: 0.8, v: 5), .init(x: 1, v: 1)]),
        ("heroe", "Héroe", [.init(x: 0, v: 5), .init(x: 0.3, v: 5), .init(x: 0.45, v: 0.4), .init(x: 0.6, v: 0.4), .init(x: 0.75, v: 5), .init(x: 1, v: 5)]),
        ("bala", "Bala", [.init(x: 0, v: 6), .init(x: 0.35, v: 6), .init(x: 0.42, v: 0.3), .init(x: 0.62, v: 0.3), .init(x: 0.69, v: 6), .init(x: 1, v: 6)]),
        ("salto", "Corte", [.init(x: 0, v: 1), .init(x: 0.4, v: 1), .init(x: 0.5, v: 8), .init(x: 0.6, v: 1), .init(x: 1, v: 1)]),
        ("entrada", "Flash dentro", [.init(x: 0, v: 7), .init(x: 0.3, v: 6), .init(x: 0.5, v: 1), .init(x: 1, v: 1)]),
        ("salida", "Flash fuera", [.init(x: 0, v: 1), .init(x: 0.5, v: 1), .init(x: 0.7, v: 6), .init(x: 1, v: 7)]),
        ("ola", "Ola", [.init(x: 0, v: 3), .init(x: 0.25, v: 0.5), .init(x: 0.5, v: 3), .init(x: 0.75, v: 0.5), .init(x: 1, v: 3)]),
        ("lento", "Frenada", [.init(x: 0, v: 2.5), .init(x: 0.5, v: 1), .init(x: 1, v: 0.3)]),
        ("libre", "A medida", [.init(x: 0, v: 1), .init(x: 0.25, v: 1), .init(x: 0.5, v: 1), .init(x: 0.75, v: 1), .init(x: 1, v: 1)]),
    ]
}

// MARK: - Fotogramas clave

enum Ease {
    static let all = [("lineal", "Lineal"), ("suave", "Suave"), ("entra", "Acelera"), ("sale", "Frena"), ("rebote", "Rebote"), ("elastico", "Elástico"), ("fijo", "Salto")]
    static func f(_ id: String, _ x: Double) -> Double {
        let x = min(1, max(0, x))
        switch id {
        case "lineal": return x
        case "entra": return x * x * x
        case "sale": return 1 - pow(1 - x, 3)
        case "fijo": return x >= 1 ? 1 : 0
        case "elastico": return x == 0 || x == 1 ? x : pow(2, -10 * x) * sin((x * 10 - 0.75) * 2 * .pi / 3) + 1
        case "rebote":
            let n = 7.5625, d = 2.75
            if x < 1 / d { return n * x * x }
            if x < 2 / d { let y = x - 1.5 / d; return n * y * y + 0.75 }
            if x < 2.5 / d { let y = x - 2.25 / d; return n * y * y + 0.9375 }
            let y = x - 2.625 / d; return n * y * y + 0.984375
        default: return x * x * (3 - 2 * x)
        }
    }
}

func kfValue(_ kfs: [Keyframe], base: Xform, at t: Double) -> Xform {
    guard let f = kfs.first, let l = kfs.last else { return base }
    if t <= f.t { return f.v }
    if t >= l.t { return l.v }
    for i in 0..<(kfs.count - 1) where t <= kfs[i + 1].t {
        let a = kfs[i], b = kfs[i + 1]
        let k = Ease.f(a.ease, (t - a.t) / max(1e-6, b.t - a.t))
        func m(_ p: Double, _ q: Double) -> Double { p + (q - p) * k }
        return Xform(x: m(a.v.x, b.v.x), y: m(a.v.y, b.v.y), scale: m(a.v.scale, b.v.scale), rot: m(a.v.rot, b.v.rot), opacity: min(1, max(0, m(a.v.opacity, b.v.opacity))))
    }
    return l.v
}

func kfVolume(_ kfs: [Keyframe], base: Double, at t: Double) -> Double {
    guard let f = kfs.first, let l = kfs.last else { return base }
    if t <= f.t { return f.volume }
    if t >= l.t { return l.volume }
    for i in 0..<(kfs.count - 1) where t <= kfs[i + 1].t {
        let a = kfs[i], b = kfs[i + 1]
        return a.volume + (b.volume - a.volume) * (t - a.t) / max(1e-6, b.t - a.t)
    }
    return l.volume
}

// MARK: - Animaciones de entrada, salida y bucle

struct AnimPose { var dx = 0.0, dy = 0.0, scale = 1.0, rot = 0.0, opacity = 1.0, blur = 0.0, sx = 1.0, sy = 1.0, chars = 1.0, wave = 0.0 }

enum Anim {
    static let inOut: [(String, String)] = [
        ("fundido", "Fundido"), ("acercar", "Acercar"), ("alejar", "Alejar"), ("pop", "Pop"), ("izq", "Desde izquierda"), ("der", "Desde derecha"),
        ("arriba", "Desde arriba"), ("abajo", "Desde abajo"), ("giro", "Giro"), ("desenfoque", "Desenfoque"), ("caida", "Caída"), ("volteo", "Volteo"),
        ("estirar", "Estirar"), ("balanceo", "Balanceo"), ("latigazo", "Latigazo"), ("persiana", "Desplegar")]
    static let textOnly: [(String, String)] = [("maquina", "Máquina de escribir"), ("letras", "Letras en ola")]
    static let loops: [(String, String)] = [
        ("latido", "Latido"), ("flotar", "Flotar"), ("menear", "Menear"), ("girar", "Girar"), ("pendulo", "Péndulo"), ("temblor", "Temblor"),
        ("parpadeo", "Parpadeo"), ("respirar", "Respirar"), ("rebotar", "Rebotar"), ("volteo", "Moneda")]
    static let textLoops: [(String, String)] = [("ola", "Ola de letras")]

    /// p va de 0 (fuera) a 1 (en su sitio)
    static func pose(_ id: String, _ p: Double) -> AnimPose {
        var a = AnimPose()
        let e = Ease.f("sale", p), q = 1 - e
        switch id {
        case "fundido": a.opacity = p
        case "acercar": a.scale = 0.4 + 0.6 * e; a.opacity = min(1, p * 2)
        case "alejar": a.scale = 1 + 0.9 * q; a.opacity = min(1, p * 2)
        case "pop": a.scale = max(0.01, Ease.f("elastico", p)); a.opacity = min(1, p * 4)
        case "izq": a.dx = -1.1 * q
        case "der": a.dx = 1.1 * q
        case "arriba": a.dy = -1.1 * q
        case "abajo": a.dy = 1.1 * q
        case "giro": a.rot = -220 * q; a.scale = 0.2 + 0.8 * e; a.opacity = min(1, p * 2)
        case "desenfoque": a.blur = q; a.opacity = min(1, p * 1.6); a.scale = 1 + 0.12 * q
        case "caida": a.dy = -1.1 * (1 - Ease.f("rebote", p))
        case "volteo": a.sx = max(0.01, sin(e * .pi / 2)); a.opacity = min(1, p * 3)
        case "estirar": a.sx = 1 + 1.6 * q; a.sy = max(0.05, e); a.opacity = min(1, p * 2)
        case "balanceo": a.rot = 28 * q * cos(p * .pi * 4); a.opacity = min(1, p * 4)
        case "latigazo": a.dx = -1.2 * q; a.blur = q * 0.8; a.rot = -12 * q
        case "persiana": a.sy = max(0.01, e)
        case "maquina": a.chars = p
        case "letras": a.wave = 1 - p
        default: break
        }
        return a
    }
    static func loop(_ id: String, _ t: Double, _ period: Double) -> AnimPose {
        var a = AnimPose()
        let w = t / max(0.1, period) * 2 * .pi, s = sin(w)
        switch id {
        case "latido": let q = pow(max(0, s), 6) + 0.6 * pow(max(0, sin(w + 5.2)), 8); a.scale = 1 + 0.14 * q
        case "flotar": a.dy = 0.025 * s
        case "menear": a.rot = 5 * s
        case "girar": a.rot = w * 180 / .pi
        case "pendulo": a.rot = 14 * s; a.dx = 0.03 * s
        case "temblor": a.dx = 0.008 * sin(w * 9.1); a.dy = 0.008 * cos(w * 7.7); a.rot = 1.2 * sin(w * 8.3)
        case "parpadeo": a.opacity = s > -0.2 ? 1 : 0.1
        case "respirar": a.scale = 1.04 + 0.04 * s
        case "rebotar": a.dy = -0.05 * abs(s)
        case "volteo": a.sx = abs(cos(w / 2)) < 0.04 ? 0.04 : cos(w / 2)
        case "ola": a.wave = -1 - fmod(t / max(0.1, period), 1)   // negativo: ola continua
        default: break
        }
        return a
    }
    static func combined(in i: AnimUse?, out o: AnimUse?, loop l: AnimUse?, t: Double, dur: Double) -> AnimPose {
        var r = AnimPose()
        func mix(_ a: AnimPose) {
            r.dx += a.dx; r.dy += a.dy; r.scale *= a.scale; r.rot += a.rot; r.opacity *= a.opacity
            r.blur = max(r.blur, a.blur); r.sx *= a.sx; r.sy *= a.sy; r.chars = min(r.chars, a.chars)
            if a.wave != 0 { r.wave = a.wave }
        }
        if let l { mix(loop(l.id, t, l.dur)) }
        if let i, t < i.dur { mix(pose(i.id, max(0, t / max(0.01, min(i.dur, dur))))) }
        if let o, t > dur - o.dur { mix(pose(o.id, max(0, (dur - t) / max(0.01, min(o.dur, dur))))) }
        return r
    }
}
