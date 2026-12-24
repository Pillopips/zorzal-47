import AVFoundation
import CoreImage
import SwiftUI

/// Estabilizar: se mide una vez cómo se movió la cámara y se guarda; el camino suave se calcula al momento, así la intensidad se cambia sin esperar.
/// Se aplica sobre la imagen original, antes que nada: así un ojo de pez puesto en la app se dobla sobre la imagen ya quieta. El cálculo está en `Nucleo.c`.
final class Estable {
    static let shared = Estable()
    /// Medidas de un trozo del archivo original: segundo de cada fotograma y lo que se movió respecto al anterior
    struct Medida: Codable { var t: [Double] = []; var mov: [Float] = []; var corte: [Int] = []; var asp = 1.78; var fps = 30.0 }
    struct Camino { let t: [Double]; let corr: [Float]; let zoom: Double }
    private let l = NSLock()
    private var medidas: [String: Medida] = [:], caminos: [String: Camino] = [:]

    private func medida(_ u: URL) -> Medida? {
        if let m = medidas[u.path] { return m }
        guard let d = try? Data(contentsOf: u), let m = try? JSONDecoder().decode(Medida.self, from: d), m.t.count > 1, m.mov.count == m.t.count * 4 else { return nil }
        medidas[u.path] = m; return m
    }
    func camino(_ e: EstabUse, _ dir: URL) -> Camino? {
        let u = dir.appendingPathComponent(e.file), k = (e.k * 50).rounded() / 50, key = "\(u.path)|\(k)"
        l.lock(); defer { l.unlock() }
        if let c = caminos[key] { return c }
        guard let m = medida(u) else { return nil }
        var corr = [Float](repeating: 0, count: m.mov.count), cor = [UInt8](repeating: 0, count: m.t.count); for i in m.corte where cor.indices.contains(i) { cor[i] = 1 }
        let z = pv_suaviza(m.mov, cor, Int32(m.t.count), Float(m.asp), Float(m.fps), Float(k), &corr)
        if caminos.count > 40 { caminos.removeAll() }
        let c = Camino(t: m.t, corr: corr, zoom: Double(z)); caminos[key] = c; return c
    }
    /// Cuánto se amplía, para enseñarlo
    func zoom(_ e: EstabUse, _ dir: URL) -> Double { camino(e, dir)?.zoom ?? 1 }

    /// Cómo hay que mover el fotograma que se ve en el segundo t del clip. Tiene que ser justo ese fotograma: con el de al lado, temblaría
    private func mueve(_ c: Clip, _ e: EstabUse, _ t: Double, _ dir: URL) -> (x: Double, y: Double, g: Double, s: Double, z: Double)? {
        guard let p = camino(e, dir), let u = p.t.last, let p0 = p.t.first else { return nil }
        let s = min(u, max(p0, SpeedMap.source(c, t))) + 0.000025
        var a = 0, b = p.t.count - 1; while a < b { let m = (a + b + 1) / 2; if p.t[m] <= s { a = m } else { b = m - 1 } }
        var f = 0.0
        if let q = c.fluido, c.masLento < 0.995, s >= q.from, s <= q.from + q.dur, a + 1 < p.t.count {
            // Con cámara lenta fluida lo que se ve puede ser un fotograma inventado, a medio camino entre dos
            let i0 = p.t.firstIndex { $0 >= (q.ini ?? q.from) - 0.001 } ?? 0, i = q.pasos.index(q.pasos.startIndex, offsetBy: max(0, a - i0), limitedBy: q.pasos.endIndex)
            if let i, i < q.pasos.endIndex, let n = q.pasos[i].hexDigitValue, n > 1 { f = floor((s - p.t[a]) / max(1e-6, p.t[a + 1] - p.t[a]) * Double(n)) / Double(n) }
        }
        func v(_ k: Int) -> Double { let x = Double(p.corr[a * 4 + k]); return f > 0 ? x + (Double(p.corr[a * 4 + 4 + k]) - x) * min(1, f) : x }
        return (v(0), v(1), v(2), v(3), p.zoom)
    }
    /// `t`: segundo dentro del clip. La imagen vuelve del mismo tamaño, ampliada lo justo para que no se vean los bordes
    func aplica(_ i: CIImage, _ c: Clip, _ t: Double, _ dir: URL) -> CIImage {
        guard let e = c.estab, c.media.kind == .video, let m = mueve(c, e, t, dir) else { return i }
        let E = i.extent, k = m.z * exp(m.s)
        var a = CGAffineTransform(translationX: -E.midX, y: -E.midY)
        a = a.concatenating(.init(scaleX: k, y: k)).concatenating(.init(rotationAngle: -m.g))
        a = a.concatenating(.init(translationX: E.midX + m.x * m.z * E.width, y: E.midY - m.y * m.z * E.width))
        return i.clampedToExtent().transformed(by: a).cropped(to: E)
    }

    // MARK: Medir
    static func mide(_ c: Clip, dir: URL, progress: @escaping (Double) -> Void) async throws -> EstabUse {
        let url = dir.appendingPathComponent(c.media.file), from = max(0, c.srcStart - 0.5), end = min(c.media.duration, c.srcStart + c.srcDur + 0.5)
        let (rd, out, _) = try await Media.reader(url, TR(from, end), Media.fit(c.media.width, c.media.height, 480))
        guard rd.startReading() else { throw rd.error ?? Fail("No se pudo leer el vídeo") }
        var m = Medida(); m.fps = await Media.cadencia(url)
        var ant: [UInt8] = [], hAnt: [Float] = [], antes = [Float](repeating: 0, count: 4), sabe = false, sin = 0
        while let sb = out.copyNextSampleBuffer() {
            if Task.isCancelled { rd.cancelReading(); throw CancellationError() }
            guard let pb = CMSampleBufferGetImageBuffer(sb) else { continue }
            let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds, (g, w, h) = gris(pb, c.media.orientation)
            guard w > 32, h > 32 else { throw Fail("El vídeo es demasiado pequeño") }
            m.asp = Double(w) / Double(h)
            var hist = [Float](repeating: 0, count: 32); for i in stride(from: 0, to: g.count, by: 7) { hist[Int(g[i]) >> 3] += 1 }; let n = max(1, Float(g.count / 7)); for i in 0..<32 { hist[i] /= n }
            var mv = [Float](repeating: 0, count: 4)
            if ant.count == g.count {
                let corte = zip(hist, hAnt).reduce(0) { $0 + abs($1.0 - $1.1) } / 2 > 0.45
                if corte { m.corte.append(m.t.count); sabe = false } else {
                    let ok = sabe ? pv_mueve(ant, g, Int32(w), Int32(h), antes, &mv) : pv_mueve(ant, g, Int32(w), Int32(h), nil, &mv)
                    sabe = ok > 0; if sabe { antes = mv } else { sin += 1 }
                }
            }
            m.t.append(t); m.mov += mv; ant = g; hAnt = hist; progress(min(1, (t - from) / max(0.05, end - from)))
        }
        guard m.t.count > 4 else { throw Fail("El clip es demasiado corto para estabilizarlo") }
        guard sin * 2 < m.t.count else { throw Fail("No hay bastante detalle para saber cómo se movió la cámara") }
        let n = "estab-" + newID() + ".json"; try JSONEncoder().encode(m).write(to: dir.appendingPathComponent(n), options: .atomic)
        return EstabUse(file: n, from: m.t[0], hasta: m.t[m.t.count - 1])
    }
    /// Solo el brillo, ya derecho
    private static func gris(_ pb: CVPixelBuffer, _ o: Int) -> ([UInt8], Int, Int) {
        CVPixelBufferLockBaseAddress(pb, .readOnly); defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let p = CVPixelBufferGetBaseAddressOfPlane(pb, 0)?.assumingMemoryBound(to: UInt8.self) else { return ([], 0, 0) }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0), bp = CVPixelBufferGetBytesPerRowOfPlane(pb, 0), gira = o == 6 || o == 8, W = gira ? h : w, H = gira ? w : h
        var g = [UInt8](repeating: 0, count: w * h)
        g.withUnsafeMutableBufferPointer { q in
            switch o {
            case 6: for y in 0..<H { for x in 0..<W { q[y * W + x] = p[(h - 1 - x) * bp + y] } }
            case 8: for y in 0..<H { for x in 0..<W { q[y * W + x] = p[x * bp + w - 1 - y] } }
            case 3: for y in 0..<H { for x in 0..<W { q[y * W + x] = p[(h - 1 - y) * bp + w - 1 - x] } }
            default: for y in 0..<H { memcpy(q.baseAddress! + y * W, p + y * bp, W) }
            }
        }
        return (g, W, H)
    }
}
extension Clip {
    /// Se ha alargado después de medirlo: lo nuevo no está medido
    var estabCorto: Bool { guard let e = estab, media.kind == .video else { return false }; return srcStart < e.from - 0.1 || srcStart + srcDur > e.hasta + 0.15 }
}

struct EstablePanel: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        let e = m.clip?.estab
        if let e {
            Row(name: "Intensidad", value: e.k, reset: 0.4) { v in m.editClip("estab") { $0.estab?.k = v } }
            Text("Recorta un \(Int(((1 - 1 / Estable.shared.zoom(e, m.dir)) * 100).rounded())) % los bordes").font(.system(size: 13, weight: .medium)).foregroundStyle(.gray)
            HStack(spacing: 8) {
                if m.clip?.estabCorto ?? false { BigButton(icon: "arrow.triangle.2.circlepath", name: "Medir lo que falta") { m.estabiliza(true) } }
                BigButton(icon: "nosign", name: "Quitar") { m.estabiliza(false) }
            }.padding(.horizontal, 16).padding(.top, 4)
        } else {
            BigButton(icon: "gyroscope", name: "Estabilizar este clip") { m.estabiliza(true) }.padding(.horizontal, 16).padding(.top, 6)
            Text("Quita el temblor de la mano y suaviza el movimiento de la cámara. A cambio recorta un poco los bordes; luego eliges cuánto.").font(.footnote).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.top, 6)
        }
    }
}
