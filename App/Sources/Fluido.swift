import AVFoundation
import CoreML
import CoreImage
import Accelerate

/// Cámara lenta fluida: inventa los fotogramas que faltan entre dos de verdad.
/// El modelo (RIFE 4.17, licencia MIT, `tools/fluido.py`) dice, en pequeño, de dónde viene cada punto; la mezcla se hace con los fotogramas a tamaño completo (`Fluido.metal`).
/// El resultado es un vídeo con los mismos tiempos que el original pero con más fotogramas donde hacen falta, así que velocidad, curvas y sonido siguen igual.
final class Fluido {
    static let W = 640, H = 384
    private let net: MLModel, R = Renderer.shared
    private var pool: CVPixelBufferPool?

    init() throws {
        guard let u = Bundle.main.url(forResource: "ModeloFluido", withExtension: "mlmodelc") else { throw Fail("Falta el modelo de cámara lenta") }
        let c = MLModelConfiguration()
        #if targetEnvironment(simulator)
        c.computeUnits = .cpuOnly
        #else
        c.computeUnits = .cpuAndGPU
        #endif
        net = try MLModel(contentsOf: u, configuration: c)
        CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Self.W, kCVPixelBufferHeightKey as String: Self.H, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true] as CFDictionary, &pool)
    }

    /// Un fotograma ya preparado: entero (apaisado, que es como trabaja el modelo) y en pequeño
    final class Foto { let pb: CVPixelBuffer, img: CIImage, chica: CVPixelBuffer, hist: [Float]
        init(_ p: CVPixelBuffer, _ i: CIImage, _ c: CVPixelBuffer, _ h: [Float]) { pb = p; img = i; chica = c; hist = h } }
    private static func enCero(_ i: CIImage) -> CIImage { i.transformed(by: .init(translationX: -i.extent.minX, y: -i.extent.minY)) }

    func foto(_ pb: CVPixelBuffer) throws -> Foto {
        var i = CIImage(cvPixelBuffer: pb); if i.extent.height > i.extent.width { i = Self.enCero(i.oriented(.right)) }
        let e = i.extent, r = CGRect(x: 0, y: 0, width: Self.W, height: Self.H), k = Double(Self.H) / e.height
        var o: CVPixelBuffer?; if let pool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &o) }
        guard let o else { throw Fail("Sin memoria") }
        let s = i.clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k, "inputAspectRatio": Double(Self.W) / e.width / k])
        R.ctx.render(s, to: o, bounds: r, colorSpace: nil)
        return Foto(pb, i, o, Self.hist(o))
    }
    /// Reparto de colores, para notar un corte dentro del clip: ahí no se inventa nada
    private static func hist(_ b: CVPixelBuffer) -> [Float] {
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        var h = [Float](repeating: 0, count: 48); guard let p = CVPixelBufferGetBaseAddress(b)?.assumingMemoryBound(to: UInt8.self) else { return h }
        let bp = CVPixelBufferGetBytesPerRow(b); var n: Float = 0
        for y in stride(from: 2, to: H, by: 5) { for x in stride(from: 2, to: W, by: 5) { let q = y * bp + x * 4; for c in 0..<3 { h[c * 16 + Int(p[q + c]) / 16] += 1 }; n += 1 } }
        return h.map { $0 / n }
    }
    static func corte(_ a: Foto, _ b: Foto) -> Bool { zip(a.hist, b.hist).reduce(0) { $0 + abs($1.0 - $1.1) } / 6 > 0.5 }

    /// Fotograma en el momento t (0…1) entre a y b, en el mismo formato y con el mismo giro que los del archivo
    func entre(_ a: Foto, _ b: Foto, _ t: Double, _ to: CVPixelBuffer) throws {
        let ta = try MLMultiArray(shape: [1, 1, 1, 1], dataType: .float32); ta[0] = NSNumber(value: t)
        let o = try net.prediction(from: MLDictionaryFeatureProvider(dictionary: ["a": MLFeatureValue(pixelBuffer: a.chica), "b": MLFeatureValue(pixelBuffer: b.chica), "t": MLFeatureValue(multiArray: ta)]))
        guard let f0 = o.featureValue(for: "f0")?.multiArrayValue, let f1 = o.featureValue(for: "f1")?.multiArrayValue else { throw Fail("El modelo no ha contestado") }
        guard let x = Self.mapa(f0), let y = Self.mapa(f1) else { throw Fail("Respuesta desconocida del modelo: \(f0.shape) \(f0.strides) \(f0.dataType.rawValue)") }
        guard let r = R.fluido(a.img, b.img, x, y) else { throw Fail("No se pudo crear el fotograma") }
        let alto = CVPixelBufferGetHeight(to) > CVPixelBufferGetWidth(to), q = alto ? Self.enCero(r.oriented(.left)) : r
        CVBufferPropagateAttachments(a.pb, to)      // mismo color que los de al lado: si no, parpadearía
        R.ctx.render(q, to: to, bounds: CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(to), height: CVPixelBufferGetHeight(to)), colorSpace: nil)
    }
    /// La salida del modelo (1 × alto × ancho × 4) como imagen de medios decimales. Cada chip la deja en memoria con su propio relleno entre puntos: se copia según lo que diga
    private static func mapa(_ m: MLMultiArray) -> CIImage? {
        let st = m.strides.map(\.intValue), sh = m.shape.map(\.intValue)
        guard sh.count == 4, sh[1] == Self.H, sh[2] == Self.W, sh[3] == 4 else { return nil }
        let W = Self.W, H = Self.H; var d = Data(count: W * H * 8)
        let ok: Bool = d.withUnsafeMutableBytes { o in
            guard let q = o.bindMemory(to: UInt16.self).baseAddress else { return false }
            return m.withUnsafeBytes { r -> Bool in
                guard let b = r.baseAddress else { return false }
                switch m.dataType {
                case .float16:
                    let p = b.assumingMemoryBound(to: UInt16.self)
                    for y in 0..<H { for x in 0..<W { let i = y * st[1] + x * st[2], k = (y * W + x) * 4; q[k] = p[i]; q[k + 1] = p[i + st[3]]; q[k + 2] = p[i + 2 * st[3]]; q[k + 3] = p[i + 3 * st[3]] } }
                    return true
                case .float32:
                    let p = b.assumingMemoryBound(to: Float.self); var f = [Float](repeating: 0, count: W * H * 4)
                    for y in 0..<H { for x in 0..<W { for c in 0..<4 { f[(y * W + x) * 4 + c] = p[y * st[1] + x * st[2] + c * st[3]] } } }
                    return f.withUnsafeMutableBytes { g in
                        var s = vImage_Buffer(data: g.baseAddress, height: vImagePixelCount(H), width: vImagePixelCount(W * 4), rowBytes: W * 16), t = vImage_Buffer(data: UnsafeMutableRawPointer(q), height: vImagePixelCount(H), width: vImagePixelCount(W * 4), rowBytes: W * 8)
                        return vImageConvert_PlanarFtoPlanar16F(&s, &t, 0) == kvImageNoError
                    }
                default: return false
                }
            }
        }
        return ok ? CIImage(bitmapData: d, bytesPerRow: W * 8, size: CGSize(width: W, height: H), format: .RGBAh, colorSpace: nil) : nil
    }

    // MARK: Cuántos hacen falta
    static let tope = 10
    /// En cuántos trozos hay que partir el hueco entre dos fotogramas para que a esa velocidad salga uno distinto cada vez
    static func trozos(_ v: Double, origen: Double, salida: Double) -> Int { min(tope, max(1, Int((salida / max(0.5, origen * max(0.02, v)) - 0.12).rounded(.up)))) }
    static func velocidad(_ c: Clip, _ src: Double) -> Double { c.curve.map { max(0.05, SpeedMap.value($0, (src - c.srcStart) / max(0.01, c.srcDur))) } ?? c.speed }

    /// Crea el vídeo con los fotogramas añadidos para el trozo que usa el clip
    static func crea(_ c: Clip, dir: URL, fps: Double, progress: @escaping (Double) -> Void) async throws -> FluidoUse {
        let url = dir.appendingPathComponent(c.media.file), name = "fluido-" + newID() + ".mov", to = dir.appendingPathComponent(name)
        let from = max(0, c.srcStart - 0.2), end = min(c.media.duration, c.srcStart + c.srcDur + 0.2), size = Media.fit(c.media.width, c.media.height, 1920)
        let origen = await Media.cadencia(url), f = try Fluido()
        let (rd, out, _) = try await Media.reader(url, TR(from, end), size)
        // Peso según los fotogramas que va a llevar de verdad
        var suma = 0.0; for i in 0..<40 { suma += Double(trozos(velocidad(c, from + (end - from) * (Double(i) + 0.5) / 40), origen: origen, salida: fps)) }
        let (wr, inp, ad) = try Media.writer(to, size, min(75, 0.22 * origen * suma / 40))
        var ok = false; defer { if !ok { rd.cancelReading(); if wr.status == .writing { wr.cancelWriting() }; try? FileManager.default.removeItem(at: to) } }
        guard rd.startReading() else { throw rd.error ?? Fail("No se pudo leer el vídeo") }
        guard wr.startWriting() else { throw wr.error ?? Fail("No se pudo crear el archivo") }
        wr.startSession(atSourceTime: .zero)
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height), kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true] as CFDictionary, &pool)
        func mete(_ b: CVPixelBuffer, _ t: Double) async throws {
            while !inp.isReadyForMoreMediaData { try Task.checkCancellation(); if wr.status == .failed { throw wr.error ?? Fail("No se pudo guardar") }; try await Task.sleep(nanoseconds: 1_000_000) }
            if !ad.append(b, withPresentationTime: T(max(0, t - from))) { throw wr.error ?? Fail("No se pudo guardar") }
        }
        var ant: (Foto, Double)?, pasos = "", ini: Double?
        while let sb = out.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let pb = CMSampleBufferGetImageBuffer(sb) else { continue }
            let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds, x = try autoreleasepool { try f.foto(pb) }
            if let (a, t0) = ant, t > t0 {
                let n = t - t0 > 0.2 || corte(a, x) ? 1 : trozos(velocidad(c, (t0 + t) / 2), origen: 1 / (t - t0), salida: fps)
                pasos += String(n, radix: 16)
                for j in 1..<max(2, n) where j < n {
                    var o: CVPixelBuffer?; if let pool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &o) }
                    guard let o else { throw Fail("Sin memoria") }
                    try autoreleasepool { try f.entre(a, x, Double(j) / Double(n), o) }
                    try await mete(o, t0 + (t - t0) * Double(j) / Double(n))
                }
            }
            try await mete(pb, t); ant = (x, t); ini = ini ?? t; progress(min(1, (t - from) / max(0.05, end - from)))
        }
        if rd.status == .failed { throw rd.error ?? Fail("No se pudo leer el vídeo") }
        inp.markAsFinished(); await wr.finishWriting()
        guard wr.status == .completed, let u = ant?.1 else { throw wr.error ?? Fail("No se pudieron crear los fotogramas") }
        ok = true
        return FluidoUse(file: name, from: from, dur: u - from + 1 / max(1, origen), pasos: pasos, fps: fps, ini: ini)
    }
}

extension Clip {
    /// Velocidad más baja del clip
    var masLento: Double { curve.map { c in (0...24).map { SpeedMap.value(c, Double($0) / 24) }.min() ?? 1 } ?? speed }
    /// ¿Le falta algún trozo o va más lento que cuando se crearon los fotogramas?
    var fluidoCorto: Bool {
        guard let f = fluido, media.kind == .video, !f.pasos.isEmpty else { return false }
        if srcStart < f.from - 0.02 || srcStart + srcDur > f.from + f.dur + 0.02 { return true }
        let p = f.pasos.compactMap(\.hexDigitValue), dt = f.dur / Double(p.count + 1); var dentro = 0.0, faltan = 0.0
        for i in p.indices {
            let t = f.from + (Double(i) + 0.5) * dt; guard t > srcStart, t < srcStart + srcDur else { continue }
            dentro += 1; if p[i] < Fluido.tope, f.fps * dt / Fluido.velocidad(self, t) > Double(p[i]) * 1.15 { faltan += 1 }
        }
        return faltan > dentro * 0.1        // alguno suelto puede ser un corte, donde no se inventa nada
    }
}
