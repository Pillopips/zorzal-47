import Foundation
import CoreImage
import Accelerate
import UIKit

/// Filtros medidos (elegidos entre los 216 de Editor 2) y recetas de película. Las tablas salen de tools/filtros.py.
enum Filtros {
    struct Def: Decodable, Identifiable {
        let id: String; let name: String; let cat: String
        var sub: Int? = nil                 // tiene Carácter
        var cal: Bool? = nil                // tiene Calidez
        var gran: Double? = nil, tam: Double? = nil, cro: Double? = nil, agl: Double? = nil, hal: Double? = nil, vin: Double? = nil    // lo que trae la receta además del color
    }
    static let n = 25, per = 25 * 25 * 25 * 3
    static let cats = ["Película", "Cine", "Retrato", "B y N", "Recetas"]
    static let all: [Def] = {
        guard let u = Bundle.main.url(forResource: "filtros", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [] }
        return (try? JSONDecoder().decode([Def].self, from: d)) ?? []
    }()
    private static let index = Dictionary(uniqueKeysWithValues: all.enumerated().map { ($1.id, $0) })
    private static let bin: Data? = Bundle.main.url(forResource: "filtros", withExtension: "bin").flatMap { try? Data(contentsOf: $0, options: .alwaysMapped) }
    static func def(_ id: String) -> Def? { index[id].map { all[$0] } }

    /// Tabla para CIColorCube. car y cal van de −1 a 1: se interpola entre las tablas medidas (Carácter por tramos, Calidez recta a cada lado)
    static func table(_ id: String, car: Double, cal: Double, luz: Double = 0) -> Data? {
        guard let k = index[id], let bin, bin.count >= (k + 1) * per else { return nil }
        let d = all[k]; var w = [Float](repeating: 0, count: 6)
        if d.sub != nil {
            let a = Float(abs(car)) * 6
            if a > 0 { let far = max(0, a - 3) / 3, near = a <= 3 ? a / 3 : (6 - a) / 3; if car < 0 { w[0] = far; w[1] = near } else { w[3] = far; w[2] = near } }
            if d.cal == true { if cal < 0 { w[4] = Float(-cal) } else { w[5] = Float(cal) } }
        }
        let so = (all.count + (d.sub ?? 0) * 6) * per
        guard d.sub == nil || bin.count >= so + 6 * per else { return nil }
        var o = [Float](repeating: 1, count: n * n * n * 4)
        bin.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            let base = k * per
            for i in 0..<(n * n * n) { for c in 0..<3 {
                let q = i * 3 + c, b0 = Float(b[base + q]); var v = b0
                for j in 0..<6 where w[j] != 0 { v += w[j] * (Float(b[so + j * per + q]) - b0) }
                o[i * 4 + c] = min(1, max(0, v / 255))
            } }
        }
        if luz > 0 {
            // Los filtros de foto aplastan las luces, y en vídeo las paredes y los cielos claros quedaban planos:
            // se les devuelve parte de la diferencia de brillo que tenían. El blanco puro y los tonos medios no cambian
            let g = Float(n - 1)
            for b in 0..<n { for gg in 0..<n { for r in 0..<n {
                let i = (b * n * n + gg * n + r) * 4, y0 = (0.2126 * Float(r) + 0.7152 * Float(gg) + 0.0722 * Float(b)) / g, y = 0.2126 * o[i] + 0.7152 * o[i + 1] + 0.0722 * o[i + 2]
                let t = min(1, max(0, (y - 0.72) / 0.25)), k = max(0, y - Float(luz) * 0.62 * t * t * (3 - 2 * t) * (1 - y0)) / max(y, 0.001)
                o[i] *= k; o[i + 1] *= k; o[i + 2] *= k
            } } }
        }
        return o.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}

/// Grano medido: ruido blanco → diferencia de gaussianas (+ aglomerados), como en Editor 2. Una losa periódica de 512 × 512 por tamaño.
final class Losa {
    static let shared = Losa()
    static let T = 512
    private var cache: [String: CIImage] = [:]
    private let lock = NSLock()
    private lazy var ruido: [[Float]] = (0..<6).map { Self.blanco(UInt64($0 + 1)) }

    /// tam: tamaño del grano a 1080; corto: lado corto real de la imagen. Devuelve la losa y cuánto grano sobrevive a esa resolución
    func get(tam: Double, agl: Double, corto: Double) -> (CIImage, Double) {
        let k = corto / 1080, m = max(0.45, (tam * k * 10).rounded() / 10), a = (agl * 10).rounded() / 10, key = "\(m)|\(a)"
        // Al ver el vídeo más pequeño que 1080 los granos se promedian y pierden fuerza, igual que al encoger la imagen final
        let g = k >= 0.99 ? 1 : max(0.35, min(1, Self.resto(tam, k)))
        lock.lock(); defer { lock.unlock() }
        if let i = cache[key] { return (i, g) }
        if cache.count > 24 { cache.removeAll() }
        let i = make(m, a); cache[key] = i
        return (i, g)
    }
    /// Parte de la energía del grano que cabe en la resolución k (1 = 1080)
    private static func resto(_ m: Double, _ k: Double) -> Double {
        var d = 0.0, t = 0.0
        for y in 0..<24 { for x in 0..<24 {
            let fx = (Double(x) + 0.5) / 48, fy = (Double(y) + 0.5) / 48, r = fx * fx + fy * fy, q = -2 * Double.pi * Double.pi * m * m * r
            let h = exp(q * 0.853 * 0.853) - 0.343 * exp(q * 2.308 * 2.308), e = h * h; t += e; if max(fx, fy) <= k / 2 { d += e }
        } }
        return (d / max(t, 1e-9)).squareRoot()
    }
    private static func blanco(_ seed: UInt64) -> [Float] {
        var s = seed &* 0x9E3779B97F4A7C15 | 1
        func r() -> Float { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Float((s >> 11) & 0xFFFFFF) / 16777216 }
        var o = [Float](repeating: 0, count: T * T), i = 0
        while i < o.count { let a = (-2 * log(max(r(), 1e-7))).squareRoot(), b = 2 * Float.pi * r(); o[i] = a * cos(b); o[i + 1] = a * sin(b); i += 2 }
        return o
    }
    /// Desenfoque periódico por filas; se llama dos veces, girando en medio
    private static func filas(_ s: [Float], _ sig: Double) -> [Float] {
        let R = min(200, max(1, Int((3.6 * sig).rounded(.up)))); var k = (-R...R).map { Float(exp(-Double($0 * $0) / (2 * sig * sig))) }
        let sum = k.reduce(0, +); k = k.map { $0 / sum }
        var o = [Float](repeating: 0, count: T * T), l = [Float](repeating: 0, count: T + 2 * R)
        for y in 0..<T {
            for x in 0..<(T + 2 * R) { l[x] = s[y * T + (x - R + T) % T] }
            o.withUnsafeMutableBufferPointer { q in vDSP_conv(l, 1, k, 1, q.baseAddress! + y * T, 1, vDSP_Length(T), vDSP_Length(2 * R + 1)) }
        }
        var g = o; vDSP_mtrans(o, 1, &g, 1, vDSP_Length(T), vDSP_Length(T)); return g
    }
    private static func gauss(_ s: [Float], _ sx: Double, _ sy: Double) -> [Float] { filas(filas(s, sx), sy) }
    private static func norma(_ s: [Float]) -> [Float] {
        var e: Float = 0; vDSP_rmsqv(s, 1, &e, vDSP_Length(s.count)); let k = 1 / max(e, 1e-9); return vDSP.multiply(k, s)
    }
    private func make(_ m: Double, _ a: Double) -> CIImage {
        let T = Self.T; var b = [UInt8](repeating: 255, count: T * T * 4)
        for c in 0..<3 {
            let g1 = Self.gauss(ruido[c], 0.853 * m, 0.78 * m), g2 = Self.gauss(ruido[c], 2.308 * m, 2.112 * m)
            var r = Self.norma(vDSP.add(g1, vDSP.multiply(-0.343, g2)))
            if a > 0.01 { let q = Self.norma(Self.gauss(ruido[c + 3], 3.8 * m, 3.8 * m)), w = Float(a * 0.9); r = vDSP.multiply(1 / (1 + w * w).squareRoot(), vDSP.add(r, vDSP.multiply(w, q))) }
            for i in 0..<(T * T) { b[i * 4 + c] = UInt8(min(255, max(0, (r[i] * 32 + 128).rounded()))) }
        }
        return CIImage(bitmapData: Data(b), bytesPerRow: T * 4, size: CGSize(width: T, height: T), format: .RGBA8, colorSpace: nil)
    }
}

/// Tira de texto del borde de la película: dos filas de 64 en 2048 × 128 que se repiten sin costura
final class Rotulos {
    static let shared = Rotulos()
    private var cache: [String: CIImage] = [:]
    private let lock = NSLock()
    func get(_ t: String) -> CIImage {
        lock.lock(); defer { lock.unlock() }
        if let i = cache[t] { return i }
        if cache.count > 12 { cache.removeAll() }
        let f = UIFormat(), size = CGSize(width: 2048, height: 128), font = UIFont(name: "CourierNewPS-BoldMT", size: 61) ?? .monospacedSystemFont(ofSize: 58, weight: .bold)
        let name = t.trimmingCharacters(in: .whitespaces).uppercased()
        let u = UIGraphicsImageRenderer(size: size, format: f.f).image { c in
            UIColor.black.setFill(); c.fill(CGRect(origin: .zero, size: size))
            for (r, s) in [(name.isEmpty ? "" : name + "   ") + "▸ 12   ▸ 12A   ", "▸ 24 FPS   ▸ 35MM   5247   13   "].enumerated() {
                let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: UIColor.white, .kern: 3]), w = max(10, a.size().width), n = max(1, (2048 / w).rounded()), step = 2048 / n
                for i in 0..<Int(n) {
                    c.cgContext.saveGState(); c.cgContext.clip(to: CGRect(x: 0, y: CGFloat(r) * 64, width: 2048, height: 64)); c.cgContext.translateBy(x: CGFloat(i) * step, y: CGFloat(r) * 64 + 50 - font.ascender); c.cgContext.scaleBy(x: step / w, y: 1)
                    a.draw(at: .zero); c.cgContext.restoreGState()
                }
            }
        }
        let i = u.cgImage.map { CIImage(cgImage: $0, options: [.colorSpace: NSNull()]) } ?? CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: size))
        cache[t] = i; return i
    }
    private struct UIFormat { let f: UIGraphicsImageRendererFormat = { let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true; f.preferredRange = .standard; return f }() }
}
