import AVFoundation
import CoreImage

/// Cuánta luz tiene normalmente cada clip (la mitad de la imagen es más clara y la otra mitad más oscura, de 0 a 1). El look VX1000 reparte sol y sombra alrededor de ese valor.
/// Es uno para todo el archivo original: así no cambia al mover la cámara, ni al dividir el clip, y la vista previa y lo exportado salen iguales.
final class Escena {
    static let shared = Escena()
    private let l = NSLock()
    private var hechas: [String: Double] = [:]

    func de(_ c: Clip, _ dir: URL) -> Double {
        let u = dir.appendingPathComponent(c.media.file)
        l.lock(); defer { l.unlock() }
        if let x = hechas[u.path] { return x }
        let x = c.media.kind == .photo ? Renderer.shared.photo(u).map(Self.mide) ?? 0.5 : Self.video(u, c.media.duration)
        if hechas.count > 300 { hechas.removeAll() }
        hechas[u.path] = x; return x
    }
    /// La de en medio de cinco momentos del vídeo
    private static func video(_ u: URL, _ dur: Double) -> Double {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.maximumSize = CGSize(width: 240, height: 240)
        let m = CMTime(seconds: max(0.05, dur * 0.08), preferredTimescale: 600); g.requestedTimeToleranceBefore = m; g.requestedTimeToleranceAfter = m
        let v = [0.1, 0.3, 0.5, 0.7, 0.9].compactMap { k in (try? g.copyCGImage(at: CMTime(seconds: dur * k, preferredTimescale: 600), actualTime: nil)).map { mide(CIImage(cgImage: $0, options: [.colorSpace: NSNull()])) } }.sorted()
        return v.isEmpty ? 0.5 : v[v.count / 2]
    }
    static func mide(_ i: CIImage) -> Double {
        let e = i.extent, n = 64; guard e.width > 1, e.height > 1, !e.isInfinite else { return 0.5 }
        let s = i.clampedToExtent().transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY).concatenating(.init(scaleX: CGFloat(n) / e.width, y: CGFloat(n) / e.height)))
        var px = [UInt8](repeating: 0, count: n * n * 4)
        Renderer.shared.ctx.render(s, toBitmap: &px, rowBytes: n * 4, bounds: CGRect(x: 0, y: 0, width: n, height: n), format: .RGBA8, colorSpace: nil)
        var h = [Int](repeating: 0, count: 256), tot = 0
        for k in 0..<n * n where px[k * 4 + 3] > 127 { h[min(255, (Int(px[k * 4]) * 299 + Int(px[k * 4 + 1]) * 587 + Int(px[k * 4 + 2]) * 114 + 500) / 1000)] += 1; tot += 1 }
        guard tot > 0 else { return 0.5 }
        var ac = 0; for k in 0..<256 { ac += h[k]; if ac * 2 >= tot { return Double(k) / 255 } }
        return 0.5
    }
}
