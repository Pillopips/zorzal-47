import AVFoundation
import UIKit
import Vision
import CoreImage
import Accelerate
import Speech
import UniformTypeIdentifiers

struct Fail: LocalizedError { let m: String; init(_ m: String) { self.m = m }; var errorDescription: String? { m } }

/// Trabajo pesado con los archivos: importar, silueta, invertir, voces, ritmo, subtítulos…
enum Media {
    // MARK: Importar
    static func info(_ url: URL) async throws -> MediaRef {
        let a = AVURLAsset(url: url)
        let v = try await a.loadTracks(withMediaType: .video).first, s = try await a.loadTracks(withMediaType: .audio).first
        let d = try await a.load(.duration).seconds
        guard let v else { return MediaRef(file: url.lastPathComponent, kind: .audio, width: 0, height: 0, duration: d, hasAudio: s != nil) }
        let (n, t, r) = try await v.load(.naturalSize, .preferredTransform, .timeRange)
        var o = 1
        if t.b > 0.5 && t.c < -0.5 { o = 6 } else if t.b < -0.5 && t.c > 0.5 { o = 8 } else if t.a < -0.5 && t.d < -0.5 { o = 3 }
        return MediaRef(file: url.lastPathComponent, kind: .video, width: abs(n.width), height: abs(n.height), duration: r.duration.seconds > 0 ? r.end.seconds : d, hasAudio: s != nil, orientation: o)
    }
    static func isImage(_ url: URL) -> Bool { UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false }

    /// Copia un archivo al proyecto (las fotos se dejan derechas y en sRGB)
    static func add(_ url: URL, to dir: URL) async throws -> MediaRef {
        if isImage(url) {
            guard let d = try? Data(contentsOf: url), let i = UIImage(data: d) else { throw Fail("No se pudo abrir la foto") }
            return try save(i, to: dir, png: ["png", "gif", "webp"].contains(url.pathExtension.lowercased()))
        }
        let to = dir.appendingPathComponent(newID() + "." + (url.pathExtension.isEmpty ? "mov" : url.pathExtension.lowercased()))
        try FileManager.default.copyItem(at: url, to: to)
        return try await info(to)
    }
    static func save(_ i: UIImage, to dir: URL, png: Bool, maxSide: CGFloat = 4096) throws -> MediaRef {
        let px = CGSize(width: i.size.width * i.scale, height: i.size.height * i.scale)
        let k = min(1, maxSide / max(px.width, px.height)), s = CGSize(width: (px.width * k).rounded(), height: (px.height * k).rounded())
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = !png; f.preferredRange = .standard
        let r = UIGraphicsImageRenderer(size: s, format: f)
        let draw: (UIGraphicsImageRendererContext) -> Void = { _ in i.draw(in: CGRect(origin: .zero, size: s)) }
        let name = newID() + (png ? ".png" : ".jpg")
        let data = png ? r.pngData(actions: draw) : r.jpegData(withCompressionQuality: 0.93, actions: draw)
        try data.write(to: dir.appendingPathComponent(name))
        return MediaRef(file: name, kind: .photo, width: s.width, height: s.height, duration: 0)
    }

    // MARK: Leer y escribir fotogramas
    static func reader(_ url: URL, _ r: CMTimeRange, _ size: CGSize?) async throws -> (AVAssetReader, AVAssetReaderTrackOutput, AVAssetTrack) {
        let a = AVURLAsset(url: url)
        guard let t = try await a.loadTracks(withMediaType: .video).first else { throw Fail("El archivo no tiene imagen") }
        let rd = try AVAssetReader(asset: a); rd.timeRange = r
        var st: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                                 AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]]
        if let size { st[kCVPixelBufferWidthKey as String] = Int(size.width); st[kCVPixelBufferHeightKey as String] = Int(size.height) }
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: st); o.alwaysCopiesSampleData = false
        rd.add(o); return (rd, o, t)
    }
    static func writer(_ url: URL, _ size: CGSize, _ rate: Double) throws -> (AVAssetWriter, AVAssetWriterInput, AVAssetWriterInputPixelBufferAdaptor) {
        let w = try AVAssetWriter(outputURL: url, fileType: .mov)
        let i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Int(size.width * size.height * rate), AVVideoMaxKeyFrameIntervalKey: 15]])
        i.expectsMediaDataInRealTime = false
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: nil)
        w.add(i); return (w, i, ad)
    }
    /// Fotogramas por segundo del archivo
    static func cadencia(_ url: URL) async -> Double {
        guard let t = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first, let f = try? await t.load(.nominalFrameRate), f > 1 else { return 30 }
        return Double(f)
    }
    static func fit(_ w: Double, _ h: Double, _ m: Double) -> CGSize {
        let k = min(1, m / max(w, h)); return CGSize(width: (w * k / 2).rounded() * 2, height: (h * k / 2).rounded() * 2)
    }

    // MARK: Quitar fondo
    /// Analiza el trozo usado y guarda la silueta como vídeo en grises, con los mismos tiempos que el original.
    static func matte(_ c: Clip, dir: URL, mode: String, point: CGPoint? = nil, progress: @escaping (Double) -> Void) async throws -> (String, Double) {
        let url = dir.appendingPathComponent(c.media.file)
        let name = "silueta-" + newID() + (c.media.kind == .photo ? ".png" : ".mov"), to = dir.appendingPathComponent(name)
        if c.media.kind == .photo { throw Fail("foto") }
        let from = max(0, c.srcStart - 0.2), end = min(c.media.duration, c.srcStart + c.srcDur + 0.2)
        let size = fit(c.media.width, c.media.height, mode == "persona" ? 1280 : 1024)
        let (rd, out, _) = try await reader(url, TR(from, end), size)
        let (wr, inp, ad) = try writer(to, size, 4)
        guard rd.startReading() else { throw rd.error ?? Fail("No se pudo leer el vídeo") }
        wr.startWriting(); wr.startSession(atSourceTime: .zero)
        let ori = CGImagePropertyOrientation(rawValue: UInt32(c.media.orientation)) ?? .up
        let m = Matter(mode: mode, orientation: ori, point: point)
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height), kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &pool)
        var n = 0, found = 0
        while let sb = out.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let pb = CMSampleBufferGetImageBuffer(sb), let pool else { continue }
            var o: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, pool, &o)
            guard let o else { continue }
            autoreleasepool {
                let r = CGRect(origin: .zero, size: size)
                if let g = m.next(pb, size) { found += 1; Renderer.shared.ctx.render(g.composited(over: CIImage(color: .black)).cropped(to: r), to: o, bounds: r, colorSpace: nil) }
                else { Renderer.shared.ctx.render(CIImage(color: .black).cropped(to: r), to: o, bounds: r, colorSpace: nil) }
            }
            while !inp.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
            let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds
            ad.append(o, withPresentationTime: T(max(0, t - from)))
            n += 1; progress(min(1, (t - from) / max(0.1, end - from)))
        }
        inp.markAsFinished(); await wr.finishWriting()
        if let e = m.error, found == 0 { throw e }
        guard found > 0 else { try? FileManager.default.removeItem(at: to); throw Fail(mode == "persona" ? "No se ve ninguna persona en este clip" : "No se encuentra un sujeto claro en este clip") }
        return (name, from)
    }
    /// En una foto se recorta directamente y se guarda con transparencia
    static func cutPhoto(_ url: URL, dir: URL, mode: String) throws -> MediaRef {
        guard let i = UIImage(contentsOfFile: url.path), let cg = i.cgImage else { throw Fail("No se pudo abrir la foto") }
        let h = VNImageRequestHandler(cgImage: cg, options: [:]), src = CIImage(cgImage: cg, options: [.colorSpace: NSNull()])
        var m: CIImage?
        if mode == "persona" {
            let r = VNGeneratePersonSegmentationRequest(); r.qualityLevel = .accurate; r.outputPixelFormat = kCVPixelFormatType_OneComponent8
            try h.perform([r]); if let b = r.results?.first?.pixelBuffer { m = CIImage(cvPixelBuffer: b, options: [.colorSpace: NSNull()]) }
        } else {
            let r = VNGenerateForegroundInstanceMaskRequest(); try h.perform([r])
            if let o = r.results?.first { m = CIImage(cvPixelBuffer: try o.generateScaledMaskForImage(forInstances: o.allInstances, from: h), options: [.colorSpace: NSNull()]) }
        }
        guard var q = m else { throw Fail("No se encuentra un sujeto claro en la foto") }
        q = q.transformed(by: .init(scaleX: src.extent.width / q.extent.width, y: src.extent.height / q.extent.height))
        let o = src.applyingFilter("CIBlendWithRedMask", parameters: ["inputBackgroundImage": CIImage(color: .clear).cropped(to: src.extent), "inputMaskImage": q]).cropped(to: src.extent)
        guard let r = Renderer.shared.cg(o) else { throw Fail("No se pudo recortar") }
        return try save(UIImage(cgImage: r), to: dir, png: true)
    }

    final class Matter {
        let mode: String, ori: CGImagePropertyOrientation, point: CGPoint?
        let seq = VNSequenceRequestHandler()
        let person = VNGeneratePersonSegmentationRequest()
        var last: CIImage?, center: CGPoint?
        var error: Error?
        init(mode: String, orientation: CGImagePropertyOrientation, point: CGPoint?) {
            self.mode = mode; ori = orientation; self.point = point
            // El dedo toca la imagen derecha; Vision numera los sujetos sobre la imagen tal como está en el archivo
            center = point.map { p in
                switch orientation {
                case .right: return CGPoint(x: p.y, y: 1 - p.x)
                case .left: return CGPoint(x: 1 - p.y, y: p.x)
                case .down: return CGPoint(x: 1 - p.x, y: 1 - p.y)
                default: return p
                }
            }
            person.qualityLevel = .accurate; person.outputPixelFormat = kCVPixelFormatType_OneComponent8
        }
        /// Silueta del fotograma, girada como el vídeo original y suavizada con la anterior para que no tiemble
        func next(_ pb: CVPixelBuffer, _ size: CGSize) -> CIImage? {
            var m: CIImage?
            do {
                if mode == "persona" {
                    try seq.perform([person], on: pb, orientation: ori)
                    if let b = person.results?.first?.pixelBuffer { m = CIImage(cvPixelBuffer: b, options: [.colorSpace: NSNull()]) }
                } else {
                    let r = VNGenerateForegroundInstanceMaskRequest(), h = VNImageRequestHandler(cvPixelBuffer: pb, orientation: ori)
                    try h.perform([r])
                    if let o = r.results?.first {
                        var pick = o.allInstances
                        if let c = center, let i = near(o.instanceMask, c) { pick = [i.0]; center = i.1 }
                        m = CIImage(cvPixelBuffer: try o.generateScaledMaskForImage(forInstances: pick, from: h), options: [.colorSpace: NSNull()])
                    }
                }
            } catch { self.error = error }
            guard var q = m else { return nil }
            // Vision contesta con la imagen derecha: se devuelve al giro del archivo (salvo que ya venga como el archivo)
            let turned = ori == .right || ori == .left, tall = size.height > size.width
            let raw = !turned || (abs(size.width - size.height) > 8 && (q.extent.height > q.extent.width) == tall)
            let back: [CGImagePropertyOrientation: Int32] = [.up: 1, .right: 8, .down: 3, .left: 6]
            if !raw { q = q.oriented(forExifOrientation: back[ori] ?? 1) }
            q = q.transformed(by: .init(translationX: -q.extent.minX, y: -q.extent.minY))
            q = q.transformed(by: .init(scaleX: size.width / q.extent.width, y: size.height / q.extent.height)).cropped(to: CGRect(origin: .zero, size: size))
            if let l = last { q = q.applyingFilter("CIDissolveTransition", parameters: ["inputTargetImage": l, "inputTime": 0.22]).cropped(to: q.extent) }
            if let cg = Renderer.shared.ctx.createCGImage(q, from: CGRect(origin: .zero, size: size), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) { last = CIImage(cgImage: cg, options: [.colorSpace: NSNull()]) }
            return last
        }
        /// Instancia más cercana al punto (en fracciones, Y hacia abajo) y su nuevo centro
        private func near(_ b: CVPixelBuffer, _ p: CGPoint) -> (Int, CGPoint)? {
            CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(b)?.assumingMemoryBound(to: UInt8.self) else { return nil }
            let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), bp = CVPixelBufferGetBytesPerRow(b)
            var s: [Int: (Double, Double, Double)] = [:], best: (Int, Double)?
            for y in stride(from: 0, to: h, by: 4) { for x in stride(from: 0, to: w, by: 4) {
                let v = Int(base[y * bp + x]); if v == 0 { continue }
                let fx = Double(x) / Double(w), fy = Double(y) / Double(h), d = hypot(fx - p.x, fy - p.y)
                let o = s[v] ?? (0, 0, 0); s[v] = (o.0 + fx, o.1 + fy, o.2 + 1)
                if best == nil || d < best!.1 { best = (v, d) }
            } }
            guard let i = best?.0, let q = s[i] else { return nil }
            return (i, CGPoint(x: q.0 / q.2, y: q.1 / q.2))
        }
    }

    // MARK: Invertir
    static func reverse(_ c: Clip, dir: URL, progress: @escaping (Double) -> Void) async throws -> MediaRef {
        let url = dir.appendingPathComponent(c.media.file), name = "inv-" + newID() + ".mov", to = dir.appendingPathComponent(name)
        let size = fit(c.media.width, c.media.height, 1920)
        let (wr, inp, ad) = try writer(to, size, 9)
        var audio: AVAssetWriterInput?
        var pcm: [Float] = []
        if c.media.hasAudio, let p = try? await self.pcm(url, from: c.srcStart, dur: c.srcDur), !p.isEmpty {
            pcm = p.reversed()
            let i = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 160000])
            i.expectsMediaDataInRealTime = false; wr.add(i); audio = i
        }
        wr.startWriting(); wr.startSession(atSourceTime: .zero)
        if let audio, let sb = sample(pcm, rate: 44100) { audio.append(sb); audio.markAsFinished() }
        let step = 0.5, end = c.srcStart + c.srcDur
        var hi = end
        while hi > c.srcStart + 0.0005 {
            try Task.checkCancellation()
            let lo = max(c.srcStart, hi - step)
            let (rd, out, _) = try await reader(url, TR(lo, hi), size)
            rd.startReading()
            var fr: [(CVPixelBuffer, Double)] = []
            while let s = out.copyNextSampleBuffer() {
                let t = CMSampleBufferGetPresentationTimeStamp(s).seconds
                if let p = CMSampleBufferGetImageBuffer(s), t >= lo - 1e-4, t < hi - 1e-4 { fr.append((p, t)) }
            }
            for f in fr.reversed() {
                while !inp.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
                ad.append(f.0, withPresentationTime: T(max(0, end - f.1 - 1 / 60.0)))
            }
            hi = lo; progress(1 - (hi - c.srcStart) / max(0.01, c.srcDur))
        }
        inp.markAsFinished(); await wr.finishWriting()
        guard wr.status == .completed else { throw wr.error ?? Fail("No se pudo invertir") }
        var m = c.media; m.file = name; m.duration = c.srcDur; m.width = size.width; m.height = size.height
        return m
    }
    private static func sample(_ x: [Float], rate: Double) -> CMSampleBuffer? {
        guard let f = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: true), !x.isEmpty else { return nil }
        var bb: CMBlockBuffer?; let n = x.count * 4
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: n, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: n, flags: 0, blockBufferOut: &bb)
        guard let bb else { return nil }
        x.withUnsafeBytes { p in _ = CMBlockBufferReplaceDataBytes(with: p.baseAddress!, blockBuffer: bb, offsetIntoDestination: 0, dataLength: n) }
        var sb: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: bb, formatDescription: f.formatDescription, sampleCount: x.count, presentationTimeStamp: .zero, packetDescriptions: nil, sampleBufferOut: &sb)
        return sb
    }

    // MARK: Fotograma suelto
    static func still(_ url: URL, _ t: Double, max m: CGFloat = 0, exact: Bool = true) async -> UIImage? {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: url)); g.appliesPreferredTrackTransform = true
        if exact { g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero }
        if m > 0 { g.maximumSize = CGSize(width: m, height: m) }
        guard let r = try? await g.image(at: T(t)) else { return nil }
        return UIImage(cgImage: r.image)
    }

    // MARK: Sonido
    static func pcm(_ url: URL, from: Double = 0, dur: Double? = nil, rate: Double = 44100, canales: Int = 1) async throws -> [Float] {
        let a = AVURLAsset(url: url)
        guard let t = try await a.loadTracks(withMediaType: .audio).first else { return [] }
        let rd = try AVAssetReader(asset: a)
        if let dur { rd.timeRange = TR(from, from + dur) }
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: canales, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        rd.add(o); guard rd.startReading() else { throw rd.error ?? Fail("No se pudo leer el sonido") }
        var out: [Float] = []
        while let s = o.copyNextSampleBuffer() {
            guard let b = CMSampleBufferGetDataBuffer(s) else { continue }
            let n = CMBlockBufferGetDataLength(b), at = out.count
            out.append(contentsOf: repeatElement(0, count: n / 4))
            out.withUnsafeMutableBytes { p in _ = CMBlockBufferCopyDataBytes(b, atOffset: 0, dataLength: n, destination: p.baseAddress! + at * 4) }
        }
        return out
    }
    /// 2 si el archivo tiene sonido en estéreo (o más canales), 1 si es mono
    static func canales(_ url: URL) async -> Int {
        guard let t = try? await AVURLAsset(url: url).loadTracks(withMediaType: .audio).first, let d = try? await t.load(.formatDescriptions).first else { return 1 }
        return (CMAudioFormatDescriptionGetStreamBasicDescription(d)?.pointee.mChannelsPerFrame ?? 1) > 1 ? 2 : 1
    }
    static func write(_ x: [Float], _ url: URL, rate: Double = 44100, canales: Int = 1) throws {
        let f = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: canales, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false], commonFormat: .pcmFormatFloat32, interleaved: false)
        var i = 0
        let total = x.count / canales
        while i < total {
            let n = min(65536, total - i)
            guard let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(n)) else { break }
            b.frameLength = AVAudioFrameCount(n)
            x.withUnsafeBufferPointer { q in
                if canales == 1 { b.floatChannelData![0].update(from: q.baseAddress! + i, count: n) } else { for c in 0..<canales { let d = b.floatChannelData![c]; for j in 0..<n { d[j] = q[(i + j) * canales + c] } } }
            }
            try f.write(from: b); i += n
        }
    }

    /// Voz limpia, efecto de voz y sonido VX1000, en ese orden. Devuelve el archivo tratado, con la misma duración que el original.
    static func treat(_ url: URL, dir: URL, voice: String?, enhance: Bool, vx: SonidoVX? = nil) async throws -> String {
        // Los arreglos de voz trabajan en mono; el sonido VX1000 conserva el estéreo del clip
        let ch = voice == nil && !enhance ? await canales(url) : 1
        let hz: Double = vx != nil && voice == nil && !enhance ? 48000 : 44100      // a 48000 el sonido VX1000 es igual que el elegido
        var x = try await pcm(url, rate: hz, canales: ch)
        guard !x.isEmpty else { throw Fail("Este clip no tiene sonido") }
        if enhance { x = clean(x) }
        if let voice { x = try effect(x, voice) }
        if let vx { x.withUnsafeMutableBufferPointer { pv_sonido_vx($0.baseAddress, Int32($0.count / ch), Int32(ch), Float(hz), Float(vx.k), Float(vx.golpe)) } }
        let n = "voz-" + newID() + ".caf"
        try write(x, dir.appendingPathComponent(n), rate: hz, canales: ch); return n
    }

    /// Efectos de voz hechos a mano (solo el cambio de tono usa el sistema): suenan igual en cualquier aparato
    static func effect(_ x: [Float], _ id: String, rate: Double = 44100) throws -> [Float] {
        func drive(_ x: [Float], _ g: Float) -> [Float] { let n = tanh(g); return x.map { tanh($0 * g * 1.6) / n * 0.7 } }
        func ring(_ x: [Float], _ f: Double, _ w: Float) -> [Float] {
            var p = 0.0; let d = 2 * Double.pi * f / rate
            return x.map { (v: Float) -> Float in p += d; if p > 2 * .pi { p -= 2 * .pi }; let m = Float(sin(p)); return v * (1 - w) + v * w * 1.4 * m }
        }
        func echo(_ x: [Float], _ t: Double, _ fb: Float, _ w: Float) -> [Float] {
            let n = max(1, Int(t * rate)); var y = x, o = x
            for i in x.indices where i >= n { y[i] = x[i] + y[i - n] * fb; o[i] = x[i] * (1 - w * 0.35) + y[i - n] * w }
            return o
        }
        /// Filtro clásico de segundo orden: 0 quita agudos, 1 quita graves, 2 realza una zona
        func filt(_ x: [Float], _ type: Int, _ f: Double, _ q: Double = 0.75, _ db: Double = 0) -> [Float] {
            let w = 2 * Double.pi * f / rate, c = cos(w), al = sin(w) / (2 * q), A = pow(10, db / 40)
            var b: (Double, Double, Double) = (0, 0, 0), a: (Double, Double, Double) = (1, 0, 0)
            switch type {
            case 0: b = ((1 - c) / 2, 1 - c, (1 - c) / 2); a = (1 + al, -2 * c, 1 - al)
            case 1: b = ((1 + c) / 2, -(1 + c), (1 + c) / 2); a = (1 + al, -2 * c, 1 - al)
            default: b = (1 + al * A, -2 * c, 1 - al * A); a = (1 + al / A, -2 * c, 1 - al / A)
            }
            var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
            return x.map { (v: Float) -> Float in
                let i = Double(v)
                var o: Double = b.0 * i
                o += b.1 * x1; o += b.2 * x2; o -= a.1 * y1; o -= a.2 * y2; o /= a.0
                x2 = x1; x1 = i; y2 = y1; y1 = o
                return Float(o)
            }
        }
        /// Reverberación: ocho ecos en paralelo con agudos apagados y cuatro difusores
        func room(_ x: [Float], _ size: Float, _ damp: Float, _ w: Float) -> [Float] {
            var sum = [Float](repeating: 0, count: x.count)
            for n in [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617] {
                var buf = [Float](repeating: 0, count: n), k = 0, lp: Float = 0
                for i in x.indices { let o = buf[k]; lp = o * (1 - damp) + lp * damp; buf[k] = x[i] * 0.03 + lp * size; k += 1; if k == n { k = 0 }; sum[i] += o }
            }
            for n in [556, 441, 341, 225] {
                var buf = [Float](repeating: 0, count: n), k = 0
                for i in sum.indices { let o = buf[k], v = sum[i]; buf[k] = v + o * 0.5; sum[i] = o - v; k += 1; if k == n { k = 0 } }
            }
            let dry = 1 - w * 0.5, wet = w * 3
            return zip(x, sum).map { (p: Float, q: Float) -> Float in p * dry + q * wet }
        }
        var o: [Float]
        switch id {
        case "helio": o = try pitch(x, 750, rate)
        case "grave": o = try pitch(x, -420, rate)
        case "monstruo": o = room(drive(try pitch(x, -900, rate), 3.2), 0.78, 0.4, 0.3)
        case "robot": o = ring(echo(x, 0.011, 0.72, 0.7), 48, 0.7)
        case "alien": o = echo(ring(try pitch(x, 350, rate), 27, 0.6), 0.05, 0.4, 0.3)
        case "eco": o = echo(x, 0.28, 0.45, 0.45)
        case "catedral": o = room(x, 0.93, 0.25, 0.65)
        case "sala": o = room(x, 0.8, 0.35, 0.45)
        case "telefono": o = drive(filt(filt(filt(x, 1, 420), 0, 3100), 2, 1600, 0.9, 7), 1.6)
        case "megafono": o = drive(filt(filt(filt(x, 1, 520), 0, 4200), 2, 2000, 0.9, 9), 7)
        case "agua": o = echo(filt(filt(x, 0, 480), 2, 260, 0.9, 6), 0.03, 0.4, 0.4)
        default: return x
        }
        return level(o, 0.95)
    }
    private static func pitch(_ x: [Float], _ cents: Float, _ rate: Double) throws -> [Float] {
        let e = AVAudioEngine(), pl = AVAudioPlayerNode(), tp = AVAudioUnitTimePitch(); tp.pitch = cents
        guard let f = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1), let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(x.count)) else { return x }
        b.frameLength = AVAudioFrameCount(x.count)
        x.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: x.count) }
        e.attach(pl); e.attach(tp); e.connect(pl, to: tp, format: f); e.connect(tp, to: e.mainMixerNode, format: f)
        try e.enableManualRenderingMode(.offline, format: f, maximumFrameCount: 4096)
        try e.start(); pl.scheduleBuffer(b); pl.play()
        var out: [Float] = []; out.reserveCapacity(x.count)
        guard let r = AVAudioPCMBuffer(pcmFormat: e.manualRenderingFormat, frameCapacity: 4096) else { return x }
        // El cambio de tono llega con un pequeño retraso: se descuenta para que la voz siga en sincronía
        let lat = Int(tp.auAudioUnit.latency * rate)
        while out.count < x.count + lat {
            guard try e.renderOffline(4096, to: r) == .success, r.frameLength > 0 else { break }
            out.append(contentsOf: UnsafeBufferPointer(start: r.floatChannelData![0], count: Int(r.frameLength)))
        }
        e.stop()
        if lat > 0, out.count > lat { out.removeFirst(lat) }
        if out.count > x.count { out.removeLast(out.count - x.count) } else if out.count < x.count { out += [Float](repeating: 0, count: x.count - out.count) }
        return out
    }
    static func level(_ x: [Float], _ to: Float) -> [Float] {
        var m: Float = 0; vDSP_maxmgv(x, 1, &m, vDSP_Length(x.count))
        return m > to ? vDSP.multiply(to / m, x) : x
    }

    /// Voz clara: resta el ruido de fondo por frecuencias, quita graves y nivela el volumen
    static func clean(_ x: [Float]) -> [Float] {
        let N = 1024, H = 256, half = N / 2
        guard x.count > N * 4,
              let fwd = try? vDSP.DiscreteFourierTransform(previous: nil, count: N, direction: .forward, transformType: .complexComplex, ofType: Float.self),
              let inv = try? vDSP.DiscreteFourierTransform(previous: nil, count: N, direction: .inverse, transformType: .complexComplex, ofType: Float.self) else { return x }
        let win = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: N, isHalfWindow: false).map { sqrt(max(0, $0)) }
        let F = (x.count - N) / H + 1, zero = [Float](repeating: 0, count: N)
        // Suelo de ruido: lo más flojo que suena en cada frecuencia
        var hist = [[Float]](repeating: [], count: half + 1)
        let every = max(1, F / 600)
        for f in stride(from: 0, to: F, by: every) {
            let s = vDSP.multiply(Array(x[(f * H)..<(f * H + N)]), win), r = fwd.transform(real: s, imaginary: zero)
            for k in 0...half { hist[k].append(hypot(r.real[k], r.imaginary[k])) }
        }
        let noise = hist.map { h -> Float in let s = h.sorted(); return s.isEmpty ? 0 : s[min(s.count - 1, s.count / 6)] * 1.6 }
        var out = [Float](repeating: 0, count: x.count), gPrev = [Float](repeating: 1, count: half + 1)
        let hp = Int(85.0 * Double(N) / 44100)
        for f in 0..<F {
            let s = vDSP.multiply(Array(x[(f * H)..<(f * H + N)]), win)
            var r = fwd.transform(real: s, imaginary: zero)
            for k in 0...half {
                let m = hypot(r.real[k], r.imaginary[k]); var g: Float = 0.08
                if m > noise[k] { g = max(0.08, 1 - pow(noise[k] / max(m, 1e-9), 1.5)) }
                g = max(g, gPrev[k] * 0.72); gPrev[k] = g
                if k <= hp { g *= 0.05 }
                r.real[k] *= g; r.imaginary[k] *= g
                if k > 0 && k < half { r.real[N - k] *= g; r.imaginary[N - k] *= g }
            }
            let y = inv.transform(real: r.real, imaginary: r.imaginary)
            for i in 0..<N { out[f * H + i] += y.real[i] * win[i] / Float(N) / 2 }
        }
        // Compresor sencillo + volumen final
        var env: Float = 0
        for i in out.indices {
            let a = abs(out[i]); env = a > env ? env + (a - env) * 0.02 : env + (a - env) * 0.0004
            if env > 0.12 { out[i] *= pow(env / 0.12, -0.45) }
        }
        var m: Float = 0; vDSP_maxmgv(out, 1, &m, vDSP_Length(out.count))
        return m > 0.001 ? vDSP.multiply(min(6, 0.85 / m), out) : out
    }

    /// Picos por 1/50 de segundo, para dibujar la onda
    static func peaks(_ url: URL) async -> [Float] {
        guard let x = try? await pcm(url, rate: 8000), !x.isEmpty else { return [] }
        let w = 160
        return stride(from: 0, to: x.count, by: w).map { i in
            var m: Float = 0; let n = min(w, x.count - i)
            x.withUnsafeBufferPointer { vDSP_maxmgv($0.baseAddress! + i, 1, &m, vDSP_Length(n)) }
            return m
        }
    }
    /// Golpes de ritmo en segundos. fino = más marcas
    static func beats(_ url: URL, fine: Bool) async -> [Double] {
        guard let x = try? await pcm(url, rate: 11025), x.count > 11025 else { return [] }
        let H = 128
        var lo: Float = 0, e: [Float] = []
        for i in stride(from: 0, to: x.count - H, by: H) {
            var s: Float = 0, a: Float = 0
            for j in 0..<H { lo += (x[i + j] - lo) * 0.09; s += lo * lo; a += x[i + j] * x[i + j] }
            e.append(log(1 + 400 * (s * 3 + a * (fine ? 0.8 : 0.25)) / Float(H)))
        }
        var on = [Float](repeating: 0, count: e.count)
        for i in 3..<e.count { on[i] = max(0, e[i] - (e[i - 1] + e[i - 2] + e[i - 3]) / 3) }
        let dt = Double(H) / 11025, W = Int(0.7 / dt), gap = fine ? 0.2 : 0.36
        var out: [Double] = []
        for i in 4..<max(5, on.count - 4) {
            guard on[i] >= on[i - 1], on[i] > on[i + 1], on[i] == (on[(i - 4)...(i + 4)].max() ?? 0) else { continue }
            let a = max(0, i - W), b = min(on.count, i + W)
            let m = on[a..<b].reduce(0, +) / Float(b - a), t = Double(i) * dt
            if on[i] > m * (fine ? 2.0 : 2.8) + 0.05, t - (out.last ?? -1) > gap { out.append(t) }
        }
        return out
    }
    /// Trozos con sonido (para quitar silencios), en segundos del original
    static func speech(_ url: URL, from: Double, dur: Double, minGap: Double = 0.45) async -> [(Double, Double)] {
        guard let x = try? await pcm(url, from: from, dur: dur, rate: 8000), x.count > 800 else { return [] }
        let w = 160
        var r: [Float] = []
        for i in stride(from: 0, to: x.count - w, by: w) { var s: Float = 0; for j in 0..<w { s += x[i + j] * x[i + j] }; r.append(sqrt(s / Float(w))) }
        let so = r.sorted(); guard let pk = so.dropLast(max(1, so.count / 50)).last else { return [] }
        let th = max(0.004, min(pk * 0.14, so[so.count / 10] * 4 + 0.002)), dt = Double(w) / 8000
        var out: [(Double, Double)] = [], s: Double?, l = 0.0
        for (i, v) in r.enumerated() {
            let t = Double(i) * dt
            if v > th { if s == nil { s = t }; l = t } else if let a = s, t - l > minGap { if l - a > 0.08 { out.append((a, l)) }; s = nil }
        }
        if let a = s { out.append((a, l)) }
        var m: [(Double, Double)] = []
        for q in out { let a = max(0, q.0 - 0.1), b = min(dur, q.1 + 0.16); if let k = m.last, a <= k.1 { m[m.count - 1].1 = b } else { m.append((a, b)) } }
        return m.map { (from + $0.0, from + $0.1) }
    }

    // MARK: Subtítulos
    static func locales() -> [(String, String)] {
        let pref = ["es-ES", "es-MX", "en-US", "en-GB", "ca-ES", "fr-FR", "it-IT", "de-DE", "pt-BR", "pt-PT", "ja-JP", "zh-CN", "ko-KR", "ar-SA", "ru-RU"]
        let ok = Set(SFSpeechRecognizer.supportedLocales().map { $0.identifier.replacingOccurrences(of: "_", with: "-") })
        return pref.filter { ok.contains($0) || ok.isEmpty }.map { ($0, (Locale(identifier: "es").localizedString(forIdentifier: $0) ?? $0).capitalized) }
    }
    static func transcribe(_ p: Project, dir: URL, locale: String, progress: @escaping (String) -> Void) async throws -> [WordT] {
        let auth = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard auth == .authorized else { throw Fail("Activa el reconocimiento de voz para PipsVids en Ajustes del iPhone") }
        guard let rec = SFSpeechRecognizer(locale: Locale(identifier: locale)), rec.isAvailable else { throw Fail("Este idioma no está disponible ahora mismo") }
        progress("Preparando la voz…")
        // Solo voces: sin música ni efectos
        var q = p; q.audios = p.audios.filter { $0.kind == "voz" }; q.texts = []; q.layers = []
        guard let b = await Builder.build(q, dir: dir, size: CGSize(width: 128, height: 128), fps: 5, final: true), !b.comp.tracks(withMediaType: .audio).isEmpty else { throw Fail("No hay voz en el vídeo") }
        let rd = try AVAssetReader(asset: b.comp)
        let o = AVAssetReaderAudioMixOutput(audioTracks: b.comp.tracks(withMediaType: .audio), audioSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        o.audioMix = b.mix; rd.add(o); guard rd.startReading() else { throw rd.error ?? Fail("No se pudo leer el sonido") }
        var x: [Float] = []
        while let s = o.copyNextSampleBuffer() {
            guard let bb = CMSampleBufferGetDataBuffer(s) else { continue }
            let n = CMBlockBufferGetDataLength(bb), at = x.count
            x.append(contentsOf: repeatElement(0, count: n / 4))
            x.withUnsafeMutableBytes { p in _ = CMBlockBufferCopyDataBytes(bb, atOffset: 0, dataLength: n, destination: p.baseAddress! + at * 4) }
        }
        let R = 16000, len = 50 * R
        // Trozos de menos de un minuto, cortados donde hay menos sonido para no partir palabras
        var cuts = [0]
        while x.count - cuts.last! > len {
            let a = cuts.last! + len - 8 * R, e = cuts.last! + len
            var best = e, bv = Float.greatestFiniteMagnitude
            for i in stride(from: a, to: e - 3200, by: 800) { var s: Float = 0; for j in stride(from: 0, to: 3200, by: 8) { s += abs(x[i + j]) }; if s < bv { bv = s; best = i + 1600 } }
            cuts.append(best)
        }
        cuts.append(x.count)
        var out: [WordT] = []
        for i in 0..<(cuts.count - 1) {
            try Task.checkCancellation()
            progress(cuts.count > 2 ? "Escuchando \(i + 1) de \(cuts.count - 1)…" : "Escuchando…")
            let part = Array(x[cuts[i]..<cuts[i + 1]]), u = FileManager.default.temporaryDirectory.appendingPathComponent(newID() + ".caf")
            try write(part, u, rate: Double(R)); defer { try? FileManager.default.removeItem(at: u) }
            let off = Double(cuts[i]) / Double(R)
            for w in try await recognize(rec, u) { out.append(WordT(s: w.s, t: w.t + off, d: w.d)) }
        }
        guard !out.isEmpty else { throw Fail("No se ha entendido ninguna palabra") }
        return out
    }
    private static func recognize(_ r: SFSpeechRecognizer, _ u: URL) async throws -> [WordT] {
        let rq = SFSpeechURLRecognitionRequest(url: u)
        rq.shouldReportPartialResults = true; rq.addsPunctuation = true
        if r.supportsOnDeviceRecognition { rq.requiresOnDeviceRecognition = true }
        return try await withCheckedThrowingContinuation { c in
            var got: [Int: WordT] = [:], done = false
            func take(_ t: SFTranscription) { for s in t.segments where s.duration > 0 || s.timestamp > 0 { got[Int((s.timestamp * 20).rounded())] = WordT(s: s.substring, t: s.timestamp, d: max(0.05, s.duration)) } }
            func finish(_ e: Error?) {
                guard !done else { return }; done = true
                let w = got.values.sorted { $0.t < $1.t }
                if w.isEmpty, let e, (e as NSError).code != 1110 { c.resume(throwing: e) } else { c.resume(returning: w) }
            }
            r.recognitionTask(with: rq) { res, e in
                if let res {
                    // Tras una pausa el sistema empieza de cero: se guarda cada frase según se cierra
                    if res.speechRecognitionMetadata != nil || res.isFinal { take(res.bestTranscription) }
                    if res.isFinal { finish(nil) }
                }
                if let e { finish(e) }
            }
        }
    }
    /// Agrupa palabras en líneas de subtítulo
    static func captions(_ w: [WordT], maxChars: Int, style: TextStyle) -> [TextItem] {
        var out: [TextItem] = [], cur: [WordT] = []
        func flush(_ next: Double?) {
            guard let a = cur.first, let b = cur.last else { return }
            var e = b.t + b.d + 0.25; if let next { e = min(e, next) }
            var x = TextItem(); x.caption = true; x.style = style; x.xf.y = 0.24
            x.start = a.t; x.dur = max(0.2, e - a.t)
            x.words = cur.map { WordT(s: $0.s, t: $0.t - a.t, d: $0.d) }
            x.text = cur.map(\.s).joined(separator: " "); out.append(x); cur = []
        }
        for q in w {
            if let l = cur.last {
                let n = cur.map(\.s.count).reduce(0, +) + cur.count + q.s.count
                let stop = l.s.hasSuffix(".") || l.s.hasSuffix("?") || l.s.hasSuffix("!")
                if n > maxChars || q.t - (l.t + l.d) > 0.7 || stop { flush(q.t) }
            }
            cur.append(q)
        }
        flush(nil); return out
    }

    // MARK: Texto a voz
    static func voices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("es") || $0.language.hasPrefix("en") }.sorted { ($0.language.hasPrefix("es") ? 0 : 1, -$0.quality.rawValue, $0.name) < ($1.language.hasPrefix("es") ? 0 : 1, -$1.quality.rawValue, $1.name) }
    }
    static func speak(_ text: String, voice: String, rate: Float, pitch: Float, dir: URL) async throws -> (String, Double) {
        let u = AVSpeechUtterance(string: text); u.voice = AVSpeechSynthesisVoice(identifier: voice); u.rate = rate; u.pitchMultiplier = pitch
        let name = "tts-" + newID() + ".caf", url = dir.appendingPathComponent(name), syn = AVSpeechSynthesizer()
        var file: AVAudioFile?, frames = 0.0, done = false
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            syn.write(u) { b in
                guard !done else { return }
                guard let p = b as? AVAudioPCMBuffer, p.frameLength > 0 else { done = true; c.resume(); return }
                do {
                    if file == nil { file = try AVAudioFile(forWriting: url, settings: p.format.settings, commonFormat: p.format.commonFormat, interleaved: p.format.isInterleaved) }
                    try file?.write(from: p); frames += Double(p.frameLength) / p.format.sampleRate
                } catch { done = true; c.resume(throwing: error) }
            }
        }
        file = nil; _ = syn
        guard frames > 0 else { throw Fail("No se pudo generar la voz") }
        return (name, frames)
    }

    /// Une el sonido de un vídeo en un archivo aparte
    static func extractAudio(_ url: URL, dir: URL) async throws -> (String, Double) {
        let x = try await pcm(url); guard !x.isEmpty else { throw Fail("Este vídeo no tiene sonido") }
        let n = "aud-" + newID() + ".caf"; try write(x, dir.appendingPathComponent(n)); return (n, Double(x.count) / 44100)
    }
    static func emoji(_ s: String, dir: URL) throws -> MediaRef {
        let f = UIFont.systemFont(ofSize: 400), a = NSAttributedString(string: s, attributes: [.font: f]), z = a.size()
        let i = UIGraphicsImageRenderer(size: z, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.preferredRange = .standard; return f }()).image { _ in a.draw(at: .zero) }
        return try save(i, to: dir, png: true)
    }
}

// MARK: - Miniaturas y ondas para la línea de tiempo

final class Thumbs {
    static let shared = Thumbs()
    private let cache = NSCache<NSString, UIImage>()
    private var gens: [String: AVAssetImageGenerator] = [:]
    private var pending: [String: [(UIImage) -> Void]] = [:]
    private var waves: [String: [Float]] = [:]
    private var wavePending: Set<String> = []
    init() { cache.countLimit = 900 }
    /// Solo desde el hilo principal
    func get(_ url: URL, _ kind: MediaKind, _ t: Double, _ done: @escaping (UIImage) -> Void) -> UIImage? {
        let q = kind == .photo ? 0 : (t * 4).rounded() / 4, key = "\(url.lastPathComponent)@\(q)"
        if let i = cache.object(forKey: key as NSString) { return i }
        if pending[key] != nil { pending[key]?.append(done); return nil }
        pending[key] = [done]
        let fin: (UIImage?) -> Void = { i in
            DispatchQueue.main.async {
                let l = self.pending.removeValue(forKey: key) ?? []
                if let i { self.cache.setObject(i, forKey: key as NSString); l.forEach { $0(i) } }
            }
        }
        if kind == .photo {
            DispatchQueue.global(qos: .utility).async { fin(UIImage(contentsOfFile: url.path)?.preparingThumbnail(of: CGSize(width: 160, height: 160))) }
        } else {
            let g = gens[url.path] ?? {
                let g = AVAssetImageGenerator(asset: AVURLAsset(url: url)); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 170, height: 170)
                g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 4); g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 4)
                gens[url.path] = g; return g
            }()
            g.generateCGImageAsynchronously(for: T(q)) { cg, _, _ in fin(cg.map { UIImage(cgImage: $0) }) }
        }
        return nil
    }
    func wave(_ url: URL, _ done: @escaping () -> Void) -> [Float]? {
        if let w = waves[url.path] { return w }
        if wavePending.contains(url.path) { return nil }
        wavePending.insert(url.path)
        Task.detached(priority: .utility) {
            let w = await Media.peaks(url)
            await MainActor.run { self.waves[url.path] = w; self.wavePending.remove(url.path); done() }
        }
        return nil
    }
}
