import AVFoundation
import CoreImage
import UIKit
import QuartzCore

let TS: CMTimeScale = 90000
func T(_ s: Double) -> CMTime { CMTime(value: CMTimeValue((s * Double(TS)).rounded()), timescale: TS) }
func TR(_ a: Double, _ b: Double) -> CMTimeRange { CMTimeRange(start: T(a), end: T(max(a, b))) }

final class PlanBox {
    private let l = NSLock()
    private var p: RenderPlan
    init(_ p: RenderPlan) { self.p = p }
    var plan: RenderPlan { get { l.lock(); defer { l.unlock() }; return p } set { l.lock(); p = newValue; l.unlock() } }
}

final class Instr: NSObject, AVVideoCompositionInstructionProtocol {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    let box: PlanBox
    init(_ r: CMTimeRange, _ ids: [CMPersistentTrackID], _ b: PlanBox) { timeRange = r; requiredSourceTrackIDs = ids.map { NSNumber(value: $0) }; box = b }
}

/// Último fotograma pintado y las imágenes con las que se pintó: permite retocar en pausa sin volver a descodificar.
final class PreviewHub {
    static let shared = PreviewHub()
    private let l = NSLock()
    private var src: [CMPersistentTrackID: CVPixelBuffer] = [:]
    private var time = 0.0
    weak var box: PlanBox?
    var onFrame: ((CVPixelBuffer, Double) -> Void)?
    func put(_ s: [CMPersistentTrackID: CVPixelBuffer], _ t: Double) { l.lock(); src = s; time = t; l.unlock() }
    func get() -> ([CMPersistentTrackID: CVPixelBuffer], Double) { l.lock(); defer { l.unlock() }; return (src, time) }
    func clear() { l.lock(); src = [:]; l.unlock() }
}

final class Compositor: NSObject, AVVideoCompositing {
    private let q = DispatchQueue(label: "pips.compositor", qos: .userInteractive)
    private let fin = DispatchQueue(label: "pips.compositor.fin", qos: .userInteractive)
    private let huecos = DispatchSemaphore(value: 2)        // mientras la gráfica acaba uno, se prepara el siguiente
    private var chico: (de: RenderPlan, k: Double, plan: RenderPlan)?
    private var cancelled = false
    var sourcePixelBufferAttributes: [String: Any]? = [
        kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelFormatType_32BGRA],
        kCVPixelBufferMetalCompatibilityKey as String: true]
    var requiredPixelBufferAttributesForRenderContext: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()]
    func renderContextChanged(_ c: AVVideoCompositionRenderContext) {}
    func cancelAllPendingVideoCompositionRequests() { cancelled = true; q.async { self.cancelled = false } }

    func startRequest(_ r: AVAsynchronousVideoCompositionRequest) {
        q.async {
            autoreleasepool {
                if self.cancelled { r.finishCancelledRequest(); return }
                guard let i = r.videoCompositionInstruction as? Instr, let out = r.renderContext.newPixelBuffer() else {
                    r.finish(with: NSError(domain: "pips", code: 1)); return
                }
                let plan = i.box.plan, t = r.compositionTime.seconds
                if !plan.final { self.vista(r, i, plan, t, out); return }
                let img = Renderer.shared.frame(plan, at: t) { r.sourceFrame(byTrackID: $0) }
                Renderer.shared.ctx.render(img, to: out, bounds: CGRect(origin: .zero, size: plan.size), colorSpace: nil)
                r.finish(withComposedVideoFrame: out)
            }
        }
    }
    /// Vista previa: se pinta al tamaño que el iPhone aguante sin tirones y se amplía al final
    private func vista(_ r: AVAsynchronousVideoCompositionRequest, _ i: Instr, _ plan: RenderPlan, _ t: Double, _ out: CVPixelBuffer) {
        huecos.wait()
        let k = Ritmo.shared.escala, R = CGRect(origin: .zero, size: plan.size)
        var p = plan
        if k < 0.99 { if let c = chico, c.de === plan, c.k == k { p = c.plan } else { p = plan.scaled(k); chico = (plan, k, p) } }
        var img = Renderer.shared.frame(p, at: t) { r.sourceFrame(byTrackID: $0) }
        if p !== plan { img = img.clampedToExtent().transformed(by: .init(scaleX: plan.size.width / p.size.width, y: plan.size.height / p.size.height)).cropped(to: R) }
        let d = CIRenderDestination(pixelBuffer: out); d.colorSpace = nil
        guard let task = try? Renderer.shared.vista(plan).startTask(toRender: img, from: R, to: d, at: .zero) else { huecos.signal(); r.finish(with: NSError(domain: "pips", code: 3)); return }
        let t1 = CACurrentMediaTime(), dur = i.timeRange.duration.seconds > 0 ? r.renderContext.videoComposition.frameDuration.seconds : 1 / 30.0
        fin.async {
            let info = try? task.waitUntilCompleted()
            self.huecos.signal()
            // Solo cuenta lo que tarda la gráfica: es lo único que se arregla pintando más pequeño
            let g = info?.kernelExecutionTime ?? 0
            Ritmo.shared.mide(g > 0 ? g : (CACurrentMediaTime() - t1) / 2, de: dur, plan)
            if PreviewHub.shared.box === i.box {
                var s: [CMPersistentTrackID: CVPixelBuffer] = [:]
                for id in r.sourceTrackIDs { if let b = r.sourceFrame(byTrackID: id.int32Value) { s[id.int32Value] = b } }
                PreviewHub.shared.put(s, t)
                PreviewHub.shared.onFrame?(out, t)
            }
            r.finish(withComposedVideoFrame: out)
        }
    }
}

/// Decide a qué tamaño se pinta al reproducir. En pausa y al exportar siempre es el completo.
final class Ritmo {
    static let shared = Ritmo()
    static let pasos = [1.0, 0.85, 0.7, 0.58, 0.48]
    private let l = NSLock()
    private var paso = 0, tope = 0, mal = 0, bien = 0, salta = 0
    private weak var plan: RenderPlan?
    private var on = false
    /// Solo baja mientras se reproduce
    var activo: Bool { get { l.lock(); defer { l.unlock() }; return on } set { l.lock(); on = newValue; mal = 0; bien = 0; salta = 2; l.unlock() } }
    var escala: Double { l.lock(); defer { l.unlock() }; return on ? Self.pasos[paso] : 1 }
    func mide(_ s: Double, de dur: Double, _ p: RenderPlan) {
        l.lock(); defer { l.unlock() }
        guard on else { return }
        if plan !== p { plan = p; tope = 0; salta = 2 }       // los primeros fotogramas de un efecto nuevo siempre tardan más
        if salta > 0 { salta -= 1; return }
        let u = s / max(0.01, dur)
        if u > 0.7 { mal += 1; bien = 0 } else { mal = 0; bien = u < 0.3 ? bien + 1 : 0 }
        if mal >= (u > 1.5 ? 1 : 3), paso < Self.pasos.count - 1 { paso += u > 2 && paso < Self.pasos.count - 2 ? 2 : 1; tope = paso; mal = 0; salta = 2 }
        else if bien >= 60, paso > tope { paso -= 1; bien = 0; salta = 2 }
        else if bien >= 240, paso > 0 { paso -= 1; tope = 0; bien = 0; salta = 2 }
    }
}

struct Built {
    let comp: AVMutableComposition
    let mix: AVMutableAudioMix
    let video: AVMutableVideoComposition
    let box: PlanBox
}

enum Builder {
    struct Src { let asset: AVURLAsset; let video: AVAssetTrack?; let audio: AVAssetTrack?; let vr: CMTimeRange; let ar: CMTimeRange }
    private static let lock = NSLock()
    private static var cache: [String: Src] = [:]

    static func source(_ url: URL) async -> Src? {
        lock.lock(); let c = cache[url.path]; lock.unlock()
        if let c { return c }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let a = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let v = try? await a.loadTracks(withMediaType: .video).first, s = try? await a.loadTracks(withMediaType: .audio).first
        var vr = CMTimeRange.zero, ar = CMTimeRange.zero
        if let v, let r = try? await v.load(.timeRange) { vr = r }
        if let s, let r = try? await s.load(.timeRange) { ar = r }
        let r = Src(asset: a, video: v, audio: s, vr: vr, ar: ar)
        guard !Task.isCancelled, v != nil || s != nil else { return r }     // a medio leer no se guarda: el clip se quedaría sin imagen
        lock.lock(); cache[url.path] = r; lock.unlock()
        return r
    }

    /// Vídeo negro diminuto: marca el paso cuando en pantalla solo hay fotos o textos
    static func clock() async -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("reloj2.mov")
        if FileManager.default.fileExists(atPath: u.path) { return u }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(newID() + ".mov")
        guard let w = try? AVAssetWriter(outputURL: tmp, fileType: .mov) else { return u }
        let i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 128, AVVideoHeightKey: 128])
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 128, kCVPixelBufferHeightKey as String: 128])
        w.add(i); w.startWriting(); w.startSession(atSourceTime: .zero)
        for n in 0..<30 {
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(nil, 128, 128, kCVPixelFormatType_32BGRA, nil, &pb)
            guard let pb else { continue }
            CVPixelBufferLockBaseAddress(pb, []); memset(CVPixelBufferGetBaseAddress(pb), 0, CVPixelBufferGetDataSize(pb)); CVPixelBufferUnlockBaseAddress(pb, [])
            while !i.isReadyForMoreMediaData { try? await Task.sleep(nanoseconds: 2_000_000) }
            ad.append(pb, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: 30))
        }
        i.markAsFinished(); w.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
        await w.finishWriting()
        try? FileManager.default.moveItem(at: tmp, to: u)
        return u
    }

    private static func insert(_ src: AVAssetTrack, _ limit: CMTimeRange, _ to: AVMutableCompositionTrack, _ segs: [(src: Double, srcEnd: Double, out: Double, outEnd: Double)], at start: Double, shift: Double = 0) {
        for s in segs {
            let full = TR(s.src - shift, s.srcEnd - shift)
            let r = full.intersection(limit)
            guard r.duration.seconds > 0.0005, full.duration.seconds > 0 else { continue }
            let k = (s.outEnd - s.out) / full.duration.seconds
            let a = T(start + s.out + (r.start - full.start).seconds * k), b = T(start + s.out + (r.end - full.start).seconds * k)
            guard b > a else { continue }
            do {
                try to.insertTimeRange(r, of: src, at: a)
                if abs((b - a).seconds - r.duration.seconds) > 0.00002 { to.scaleTimeRange(CMTimeRange(start: a, duration: r.duration), toDuration: b - a) }
            } catch { print("MONTAJE: \(error)") }
        }
    }

    static func build(_ p: Project, dir: URL, size: CGSize, fps: Int, final: Bool) async -> Built? {
        let total = p.duration
        guard total > 0.03 else { return nil }
        let comp = AVMutableComposition(), mix = AVMutableAudioMix()
        let plan = RenderPlan(project: p, size: size, dir: dir, final: final)
        if plan.vx { func vx(_ f: FXUse) -> Bool { Catalog.fxDef(f.id)?.kind == .vx }; let capa = p.layers.contains { $0.fx.map(vx) ?? false }; for c in p.main + p.overlays where capa || c.fx.contains(where: vx) { _ = Escena.shared.de(c, dir) } }       // con la luz ya medida, el primer fotograma no espera
        var need: [(Double, Double, CMPersistentTrackID)] = []
        // Reloj
        guard let ck = await source(await clock()), let cv = ck.video, let ct = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        try? ct.insertTimeRange(CMTimeRange(start: ck.vr.start, duration: CMTime(value: 1, timescale: 1)), of: cv, at: .zero)
        ct.scaleTimeRange(CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)), toDuration: T(total))
        need.append((0, total, ct.trackID))

        var vt: [String: AVMutableCompositionTrack] = [:], at: [String: AVMutableCompositionTrack] = [:]
        var ps: [String: AVMutableAudioMixInputParameters] = [:]
        func video(_ k: String) -> AVMutableCompositionTrack? {
            if let t = vt[k] { return t }
            let t = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid); vt[k] = t; return t
        }
        func audio(_ key: String, _ pitch: Bool) -> (AVMutableCompositionTrack, AVMutableAudioMixInputParameters)? {
            let k = key + (pitch ? "" : "v")
            if let t = at[k], let q = ps[k] { return (t, q) }
            guard let t = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
            let q = AVMutableAudioMixInputParameters(track: t); q.audioTimePitchAlgorithm = pitch ? .spectral : .varispeed
            at[k] = t; ps[k] = q; return (t, q)
        }
        /// Volumen con fundidos y fotogramas clave, como rampas seguidas que nunca se pisan
        func ramps(_ q: AVMutableAudioMixInputParameters, _ start: Double, _ dur: Double, _ vol: Double, _ fi: Double, _ fo: Double, _ kfs: [Keyframe]) {
            var pts: Set<Double> = [0, dur]
            if fi > 0.01 { pts.insert(min(fi, dur)) }
            if fo > 0.01 { pts.insert(max(0, dur - fo)) }
            for k in kfs where k.t > 0 && k.t < dur { pts.insert(k.t) }
            let s = pts.sorted()
            func v(_ t: Double) -> Float {
                var x = kfs.isEmpty ? vol : kfVolume(kfs, base: vol, at: t)
                if fi > 0.01 { x *= min(1, t / fi) }
                if fo > 0.01 { x *= min(1, max(0, dur - t) / fo) }
                return Float(max(0, x))
            }
            for i in 0..<(s.count - 1) where s[i + 1] - s[i] > 0.0005 {
                q.setVolumeRamp(fromStartVolume: v(s[i]), toEndVolume: v(s[i + 1]), timeRange: TR(start + s[i], start + s[i + 1]))
            }
        }
        func add(_ c: Clip, _ start: Double, _ lane: String, _ mute: Bool, _ fi: Double, _ fo: Double) async {
            guard c.media.kind == .video, let s = await source(dir.appendingPathComponent(c.media.file)) else { return }
            let segs = SpeedMap.segments(c)
            if let v = s.video, let t = video(lane) {
                if let f = c.fluido, c.masLento < 0.995, let fs = await source(dir.appendingPathComponent(f.file)), let fv = fs.video {
                    // Donde hay fotogramas creados se usan; lo que se haya alargado después va con el original. Siempre en orden: insertar en medio empujaría lo de detrás
                    for x in segs { for q in SpeedMap.reparte(x, f.from, f.from + f.dur) { insert(q.dentro ? fv : v, q.dentro ? fs.vr : s.vr, t, [q.tramo], at: start, shift: q.dentro ? f.from : 0) } }
                } else { insert(v, s.vr, t, segs, at: start) }
                plan.tracks[c.id] = t.trackID; need.append((start, start + c.dur, t.trackID))
            }
            if let k = c.cut, !k.matte.isEmpty, let m = await source(dir.appendingPathComponent(k.matte)), let mv = m.video, let t = video("m" + lane) {
                insert(mv, m.vr, t, segs, at: start, shift: k.from)
                plan.mattes[c.id] = t.trackID; need.append((start, start + c.dur, t.trackID))
            }
            if mute || (c.volume <= 0.001 && c.kfs.isEmpty) { return }
            var au = s
            if let f = c.audioFile, let q = await source(dir.appendingPathComponent(f)) { au = q }
            if let a = au.audio, let (t, q) = audio(lane, c.keepPitch) {
                insert(a, au.ar, t, segs, at: start)
                ramps(q, start, c.dur, c.volume, fi, fo, c.kfs)
            }
        }
        for (i, c) in p.main.enumerated() {
            let tin = p.transDur(i - 1), tout = p.transDur(i)
            await add(c, plan.starts[i], "p\(i % 2)", p.muteMain, max(c.fadeIn, tin), max(c.fadeOut, tout))
        }
        for c in p.overlays.sorted(by: { $0.start < $1.start }) { await add(c, c.start, "o\(c.lane)", false, c.fadeIn, c.fadeOut) }
        for a in p.audios.sorted(by: { $0.start < $1.start }) where a.start < total {
            guard let s = await source(dir.appendingPathComponent(a.audioFile ?? a.file)), let st = s.audio, let (t, q) = audio("a\(a.lane)", a.keepPitch) else { continue }
            let d = min(a.dur, total - a.start)
            guard d > 0.02 else { continue }
            insert(st, s.ar, t, [(a.srcStart, a.srcStart + d * a.speed, 0, d)], at: a.start)
            ramps(q, a.start, d, a.volume, a.fadeIn, a.fadeOut, [])
        }
        mix.inputParameters = Array(ps.values)

        // Instrucciones: un tramo por cada cambio de pistas en pantalla
        var cuts: Set<CMTimeValue> = [0, T(total).value]
        for n in need { for x in [n.0, n.1] { cuts.insert(min(T(total).value, max(0, T(x).value))) } }
        let cs = cuts.sorted(), box = PlanBox(plan)
        var ins: [Instr] = []
        for i in 0..<(cs.count - 1) {
            let a = CMTime(value: cs[i], timescale: TS), b = CMTime(value: cs[i + 1], timescale: TS), mid = (a.seconds + b.seconds) / 2
            let ids = Set(need.filter { $0.0 <= mid && $0.1 >= mid }.map { $0.2 })
            ins.append(Instr(CMTimeRange(start: a, end: b), Array(ids), box))
        }
        let vc = AVMutableVideoComposition()
        vc.customVideoCompositorClass = Compositor.self
        vc.instructions = ins
        vc.renderSize = size
        vc.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        vc.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        vc.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        vc.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        return Built(comp: comp, mix: mix, video: vc, box: box)
    }
}

// MARK: - Vista previa

/// Reproductor. Pinta en una capa propia, así no parpadea al cambiar el montaje y responde al instante al mover un control.
final class Player: NSObject, ObservableObject {
    @Published var time = 0.0
    @Published var playing = false
    let layer = AVSampleBufferDisplayLayer()
    private let av = AVPlayer()
    private var output: AVPlayerItemVideoOutput?
    private var link: CADisplayLink?
    private(set) var built: Built?
    private var seeking = false, wanted: Double?
    private var drawing = false, again: RenderPlan?
    private var pool: CVPixelBufferPool?, poolSize = CGSize.zero
    private let rq = DispatchQueue(label: "pips.preview", qos: .userInteractive)
    private var endObs: NSObjectProtocol?
    private var sucio = false               // hay cambios que lo ya preparado no tiene
    private var hasta: Double?              // parar aquí (enseñar una transición o una animación)
    /// Mientras se recorta un clip manda el dedo: se enseña el borde y se ignora lo demás
    var borde = false
    var duration: Double { built?.box.plan.duration ?? 0 }
    var loopRange: ClosedRange<Double>?

    override init() {
        super.init()
        layer.videoGravity = .resizeAspect
        av.actionAtItemEnd = .pause
        av.automaticallyWaitsToMinimizeStalling = false
        let l = CADisplayLink(target: self, selector: #selector(tick)); l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60); l.add(to: .main, forMode: .common); link = l
        PreviewHub.shared.onFrame = { [weak self] pb, t in
            DispatchQueue.main.async { guard let s = self, !s.playing, !s.borde else { return }; s.show(pb) }
        }
    }
    func close() { link?.invalidate(); link = nil; av.pause(); av.replaceCurrentItem(with: nil); PreviewHub.shared.onFrame = nil; PreviewHub.shared.clear() }

    func load(_ b: Built, at t: Double) {
        let was = playing
        built = b; PreviewHub.shared.box = b.box; hasta = nil
        let i = AVPlayerItem(asset: b.comp)
        i.videoComposition = b.video; i.audioMix = b.mix; i.audioTimePitchAlgorithm = .spectral
        i.seekingWaitsForVideoCompositionRendering = true
        let o = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        i.add(o); output = o
        if let e = endObs { NotificationCenter.default.removeObserver(e) }
        endObs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: i, queue: .main) { [weak self] _ in self?.playing = false; self?.hasta = nil; Ritmo.shared.activo = false; self?.time = self?.duration ?? 0 }
        av.replaceCurrentItem(with: i)
        seeking = false; wanted = nil
        let tt = min(max(0, t), b.box.plan.duration)
        time = tt
        av.seek(to: T(min(tt, b.box.plan.duration - 0.02)), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] ok in
            DispatchQueue.main.async { if was, ok { self?.play() } }
        }
        sucio = false
    }
    func unload() { built = nil; av.replaceCurrentItem(with: nil); PreviewHub.shared.clear(); layer.flushAndRemoveImage(); time = 0; playing = false }

    /// Cambios que no tocan el montaje (color, posición, texto, efectos): se repinta el fotograma en pausa
    func refresh(_ p: Project) {
        guard let b = built else { return }
        let plan = b.box.plan.with(p); b.box.plan = plan; sucio = true
        if !playing { redraw(plan) }
    }
    func repaint() { if let b = built, !playing { redraw(b.box.plan) } }
    /// Borde de un clip mientras se recorta, con sus filtros y efectos puestos
    func showEdge(_ q: Project, dir: URL, clip: String, _ im: CGImage, at t: Double, size: CGSize) {
        let plan = RenderPlan(project: q, size: size, dir: dir, final: false)
        plan.sueltas = [clip: CIImage(cgImage: im, options: [.colorSpace: NSNull()])]
        rq.async { [weak self] in
            guard let s = self, let pb = s.buffer(size) else { return }
            autoreleasepool { Renderer.shared.ctx.render(Renderer.shared.frame(plan, at: t) { _ in nil }, to: pb, bounds: CGRect(origin: .zero, size: size), colorSpace: nil) }
            DispatchQueue.main.async { if s.borde { s.show(pb) } }
        }
    }
    private func redraw(_ plan: RenderPlan) {
        if drawing { again = plan; return }
        drawing = true
        rq.async { [weak self] in
            guard let s = self else { return }
            let (src, visto) = PreviewHub.shared.get()
            let t = abs(visto - s.time) < 0.04 ? visto : s.time        // el instante exacto de esa imagen: lo necesita el estabilizado
            autoreleasepool {
                if let pb = s.buffer(plan.size) {
                    let img = Renderer.shared.frame(plan, at: min(t, plan.duration - 0.001)) { src[$0] }
                    Renderer.shared.ctx.render(img, to: pb, bounds: CGRect(origin: .zero, size: plan.size), colorSpace: nil)
                    DispatchQueue.main.async { if !s.playing, !s.borde { s.show(pb) } }
                }
            }
            DispatchQueue.main.async {
                s.drawing = false
                if let n = s.again { s.again = nil; s.redraw(n) }
            }
        }
    }
    /// Al terminar un gesto: descarta lo que el reproductor tuviera ya preparado
    func settle() { sucio = false; if let b = built, let i = av.currentItem { i.videoComposition = b.video.mutableCopy() as? AVMutableVideoComposition } }

    private func buffer(_ s: CGSize) -> CVPixelBuffer? {
        if pool == nil || poolSize != s {
            pool = nil; poolSize = s
            CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(s.width), kCVPixelBufferHeightKey as String: Int(s.height),
                                               kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true] as CFDictionary, &pool)
        }
        guard let pool else { return nil }
        var pb: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        if let pb {
            CVBufferSetAttachment(pb, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
            CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
            CVBufferSetAttachment(pb, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        }
        return pb
    }
    private func show(_ pb: CVPixelBuffer) {
        var f: CMFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pb, formatDescriptionOut: &f)
        guard let f else { return }
        var ti = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
        var sb: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pb, formatDescription: f, sampleTiming: &ti, sampleBufferOut: &sb)
        guard let sb else { return }
        if let a = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true), CFArrayGetCount(a) > 0 {
            let d = unsafeBitCast(CFArrayGetValueAtIndex(a, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(d, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        if layer.status == .failed { layer.flush() }
        layer.enqueue(sb)
    }

    @objc private func tick() {
        guard playing, let o = output else { return }
        let t = o.itemTime(forHostTime: CACurrentMediaTime())
        if o.hasNewPixelBuffer(forItemTime: t), let pb = o.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil) { show(pb) }
        let s = av.currentTime().seconds
        if s.isFinite { let n = min(duration, max(0, s)); if abs(n - time) > 0.012 { time = n } }
        if let h = hasta, time >= h { hasta = nil; pause(); return }
        if let r = loopRange, time >= r.upperBound { av.seek(to: T(r.lowerBound), toleranceBefore: .zero, toleranceAfter: .zero) }
    }

    func play(recording: Bool = false) {
        guard built != nil else { return }
        if sucio { settle() }
        if !recording {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        if time >= duration - 0.06 { time = 0; av.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) }
        Ritmo.shared.activo = true; playing = true; av.play()
    }
    /// Reproduce solo un trozo y se para al final
    func play(from a: Double, to b: Double) {
        guard built != nil else { return }
        if playing { av.pause(); playing = false }
        if sucio { settle() }
        wanted = nil; hasta = nil; time = min(max(0, a), duration)
        av.seek(to: T(time), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] ok in
            DispatchQueue.main.async { guard ok, let s = self else { return }; s.seeking = false; s.play(); s.hasta = min(b, s.duration - 0.05) }
        }
    }
    func pause() {
        hasta = nil
        guard playing else { return }
        let baja = Ritmo.shared.escala < 0.99
        av.pause(); playing = false; Ritmo.shared.activo = false
        let fps = Double(built?.video.frameDuration.timescale ?? 30)
        seek((time * fps).rounded(.down) / fps)
        if baja { settle() }        // en pausa, otra vez a tamaño completo
    }
    func toggle() { playing ? pause() : play() }
    /// Busca con el último valor pedido: al arrastrar no se acumulan peticiones
    func seek(_ t: Double) {
        hasta = nil
        if playing { av.pause(); playing = false; Ritmo.shared.activo = false }
        let x = min(max(0, t), duration)
        time = x; wanted = x
        guard !seeking else { return }
        next()
    }
    private func next() {
        guard let w = wanted, av.currentItem != nil else { return }
        wanted = nil; seeking = true
        av.seek(to: T(min(w, max(0, duration - 0.02))), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            DispatchQueue.main.async { self?.seeking = false; if self?.wanted != nil { self?.next() } }
        }
    }
}

// MARK: - Exportar

final class Exporter {
    private(set) var cancelled = false
    func cancel() { cancelled = true }

    /// calidad 0…1 decide el peso del archivo
    func run(_ p: Project, dir: URL, res: Int, fps: Int, quality: Double, hevc: Bool = true, progress: @escaping (Double) -> Void) async throws -> URL {
        let size = p.canvasSize(short: Double(res))
        guard let b = await Builder.build(p, dir: dir, size: size, fps: fps, final: true) else { throw err("El proyecto está vacío") }
        let name = p.name.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent((name.isEmpty ? "PipsVids" : name) + ".mp4")
        try? FileManager.default.removeItem(at: url)
        let rd = try AVAssetReader(asset: b.comp), wr = try AVAssetWriter(outputURL: url, fileType: .mp4)
        wr.shouldOptimizeForNetworkUse = true
        let vo = AVAssetReaderVideoCompositionOutput(videoTracks: b.comp.tracks(withMediaType: .video), videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        vo.videoComposition = b.video; vo.alwaysCopiesSampleData = false
        rd.add(vo)
        let px = Double(size.width * size.height), bits = px * Double(fps) * (0.05 + 0.16 * quality) * (hevc ? 1 : 1.5)
        let vi = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: hevc ? AVVideoCodecType.hevc : .h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Int(bits), AVVideoExpectedSourceFrameRateKey: fps, AVVideoMaxKeyFrameIntervalKey: fps * 2]])
        vi.expectsMediaDataInRealTime = false
        wr.add(vi)
        var ao: AVAssetReaderAudioMixOutput?, ai: AVAssetWriterInput?
        let ats = b.comp.tracks(withMediaType: .audio).filter { !$0.segments.isEmpty }
        if !ats.isEmpty {
            let o = AVAssetReaderAudioMixOutput(audioTracks: ats, audioSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
            o.audioMix = b.mix; o.audioTimePitchAlgorithm = .spectral; o.alwaysCopiesSampleData = false
            rd.add(o); ao = o
            let i = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256000])
            i.expectsMediaDataInRealTime = false; wr.add(i); ai = i
        }
        guard rd.startReading() else { throw rd.error ?? err("No se pudo leer el montaje") }
        guard wr.startWriting() else { throw wr.error ?? err("No se pudo crear el archivo") }
        wr.startSession(atSourceTime: .zero)
        let total = p.duration
        await withTaskGroup(of: Void.self) { g in
            g.addTask { await self.pump(vo, vi, "v") { progress(min(1, $0 / total)) } }
            if let ao, let ai { g.addTask { await self.pump(ao, ai, "a") { _ in } } }
        }
        if cancelled { rd.cancelReading(); wr.cancelWriting(); try? FileManager.default.removeItem(at: url); throw CancellationError() }
        if rd.status == .failed { wr.cancelWriting(); throw rd.error ?? err("Fallo al leer") }
        await wr.finishWriting()
        if wr.status != .completed { throw wr.error ?? err("Fallo al guardar") }
        return url
    }
    private func err(_ s: String) -> Error { NSError(domain: "pips", code: 2, userInfo: [NSLocalizedDescriptionKey: s]) }
    private func pump(_ o: AVAssetReaderOutput, _ i: AVAssetWriterInput, _ n: String, _ f: @escaping (Double) -> Void) async {
        let q = DispatchQueue(label: "pips.exp." + n)
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            var done = false
            i.requestMediaDataWhenReady(on: q) {
                while !done, i.isReadyForMoreMediaData {
                    if !self.cancelled, let s = o.copyNextSampleBuffer() {
                        f(CMSampleBufferGetPresentationTimeStamp(s).seconds)
                        if !i.append(s) { done = true; i.markAsFinished(); c.resume() }
                    } else { done = true; i.markAsFinished(); c.resume() }
                }
            }
        }
    }
}
