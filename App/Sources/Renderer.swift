import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Todo lo que hace falta para pintar un instante del proyecto. Inmutable: se cambia entero en cada edición.
final class RenderPlan {
    let project: Project
    let size: CGSize
    let dir: URL
    let final: Bool
    let starts: [Double]
    let duration: Double
    let vx: Bool                                        // lleva algún VX1000
    var tracks: [String: CMPersistentTrackID] = [:]     // id del clip → pista de vídeo
    var mattes: [String: CMPersistentTrackID] = [:]     // id del clip → pista de la silueta
    var sueltas: [String: CIImage] = [:]                // id del clip → imagen puesta a mano (al recortar)
    init(project: Project, size: CGSize, dir: URL, final: Bool) {
        self.project = project; self.size = size; self.dir = dir; self.final = final
        starts = project.mainStarts(); duration = project.duration
        func es(_ f: FXUse) -> Bool { Catalog.fxDef(f.id)?.kind == .vx }
        vx = (project.main + project.overlays).contains { $0.fx.contains(where: es) } || project.layers.contains { $0.fx.map(es) ?? false }
    }
    func with(_ p: Project) -> RenderPlan {
        let r = RenderPlan(project: p, size: size, dir: dir, final: final)
        r.tracks = tracks; r.mattes = mattes
        return r
    }
    /// El mismo plan pintado más pequeño (para no ir a tirones al reproducir)
    func scaled(_ k: Double) -> RenderPlan {
        let r = RenderPlan(project: project, size: CGSize(width: (size.width * k / 2).rounded() * 2, height: (size.height * k / 2).rounded() * 2), dir: dir, final: final)
        r.tracks = tracks; r.mattes = mattes; r.sueltas = sueltas
        return r
    }
}

final class Renderer {
    static let shared = Renderer()
    let device = MTLCreateSystemDefaultDevice()!
    let ctx: CIContext
    /// Para reproducir: pasos intermedios de 8 bits, la mitad de memoria que mover
    let ligero: CIContext
    private var kernels: [String: CIKernel] = [:]
    private let lock = NSLock()
    private let photos = NSCache<NSString, CIImage>()
    private var luts: [String: Data] = [:]

    init() {
        // Sin gestión de color: los valores llegan y salen tal cual, igual que harán WebGL y Android.
        ctx = CIContext(mtlDevice: device, options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .cacheIntermediates: false, .name: "pips"])
        ligero = CIContext(mtlDevice: device, options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .workingFormat: CIFormat.BGRA8, .cacheIntermediates: false, .name: "pips.ligero"])
        photos.countLimit = 24
        if let url = Bundle.main.url(forResource: "default", withExtension: "metallib"), let data = try? Data(contentsOf: url) {
            let names = Catalog.fx.filter { $0.kind == .simple }.map { "fx_" + $0.id } + Catalog.trans.map { "tr_" + $0.id } + ["ajuste", "croma", "mascara", "silueta", "contorno", "cine", "grano_pro", "grano_med", "color_tonos", "marco", "ventanilla", "cinta_vhs", "minidv", "curvas", "limpia", "vx_luz", "vx_chico", "vx_log", "vx_cajah", "vx_cajav", "vx_guia", "vx_ccd", "vx_campo", "vx_tinta", "vx_cinta", "vx_sube", "century", "fluido"]
            for n in names {
                // Estos pasos llevan logaritmos y diferencias: necesitan más de 8 bits. Ver también vista(_:)
                do { kernels[n] = Self.finos.contains(n) ? try CIKernel(functionName: n, fromMetalLibraryData: data, outputPixelFormat: .RGBAh) : try CIKernel(functionName: n, fromMetalLibraryData: data) } catch { print("KERNEL-FALLA \(n): \(error)") }
            }
        } else { print("KERNEL-FALLA: no hay metallib") }
    }
    /// Con qué se pinta la vista previa. El VX1000 guarda logaritmos y diferencias entre pasos: en 8 bits sale otra imagen (en iOS el formato de cada núcleo no se respeta; en Mac sí)
    func vista(_ p: RenderPlan) -> CIContext { p.vx ? ctx : ligero }
    private static let finos: Set<String> = ["vx_log", "vx_cajah", "vx_cajav", "vx_guia", "vx_ccd", "vx_campo", "vx_tinta"]
    var kernelCount: Int { kernels.count }

    private func run(_ n: String, _ e: CGRect, _ args: [Any]) -> CIImage? {
        kernels[n]?.apply(extent: e, roiCallback: { _, _ in e }, arguments: args)
    }

    /// Con una segunda imagen de tamaño fijo (losa de grano, tira de texto)
    private func run2(_ n: String, _ e: CGRect, _ tile: CIImage, _ args: [Any]) -> CIImage? {
        kernels[n]?.apply(extent: e, roiCallback: { i, _ in i == 1 ? tile.extent : e }, arguments: args)
    }

    /// Con varias imágenes de tamaños distintos: de cada una se puede leer cualquier parte
    private func pasa(_ n: String, _ e: CGRect, _ im: [CIImage], _ args: [Any]) -> CIImage? {
        let r = im.map(\.extent)
        return kernels[n]?.apply(extent: e, roiCallback: { i, _ in r[min(Int(i), r.count - 1)] }, arguments: im + args)?.cropped(to: e)
    }

    /// Fotograma inventado entre a y b. x e y vienen del modelo (`Fluido`)
    func fluido(_ a: CIImage, _ b: CIImage, _ x: CIImage, _ y: CIImage) -> CIImage? {
        let e = a.extent
        return kernels["fluido"]?.apply(extent: e, roiCallback: { i, _ in i < 2 ? e : x.extent }, arguments: [a, b, x, y, CIVector(x: e.width, y: e.height), CIVector(x: x.extent.width, y: x.extent.height)])?.cropped(to: e)
    }

    // MARK: Fotograma completo
    func frame(_ plan: RenderPlan, at t: Double, source: (CMPersistentTrackID) -> CVPixelBuffer?) -> CIImage {
        let p = plan.project, R = CGRect(origin: .zero, size: plan.size)
        var active: [Int] = []
        for i in p.main.indices {
            let s = plan.starts[i], e = s + p.main[i].dur
            if t >= s - 1e-4 && t < e - 1e-4 { active.append(i) }
        }
        if active.isEmpty, let l = p.main.indices.last, t >= plan.starts[l] + p.main[l].dur - 1e-3, p.overlays.allSatisfy({ $0.start + $0.dur <= plan.starts[l] + p.main[l].dur + 1e-3 }) { active = [l] }

        func scene(_ i: Int) -> CIImage {
            let c = p.main[i]
            var bg = CIImage(color: ci(p.canvas.color)).cropped(to: R)
            let lt = min(max(0, t - plan.starts[i]), c.dur), img = quieto(clipSource(c, plan, source), c, lt, plan)
            if p.canvas.bg == "borroso", let img {
                let f = max(R.width / img.extent.width, R.height / img.extent.height) * 0.25
                let small = img.transformed(by: .init(scaleX: f, y: f))
                let q = small.transformed(by: .init(translationX: R.width * 0.125 - small.extent.midX, y: R.height * 0.125 - small.extent.midY))
                let rad: Double = 4 + 26 * p.canvas.blur * Double(R.width) / 1080
                let b: CIImage = blurred(q, rad)
                bg = b.transformed(by: CGAffineTransform(scaleX: 4, y: 4)).cropped(to: R)
            }
            guard let img, let l = layer(c, img, lt, plan, source) else { return bg }
            return blend(l, over: bg, c.blend, R)
        }
        var out: CIImage
        if active.count >= 2, let tr = p.main[active[0]].trans {
            let i = active[0], d = max(0.01, p.transDur(i))
            let k = min(1, max(0, (t - plan.starts[i + 1]) / d))
            let a = scene(i), b = scene(i + 1)
            out = run("tr_" + tr.id, R, [a.clampedToExtent().cropped(to: R), b.clampedToExtent().cropped(to: R), CIVector(x: R.width, y: R.height), k]) ?? (k < 0.5 ? a : b)
        } else if let i = active.first { out = scene(i) } else { out = CIImage(color: ci(p.main.isEmpty ? p.canvas.color : .black)).cropped(to: R) }

        for c in p.overlays.sorted(by: { $0.lane < $1.lane }) where t >= c.start - 1e-4 && t < c.start + c.dur - 1e-4 {
            if let img = quieto(clipSource(c, plan, source), c, t - c.start, plan), let l = layer(c, img, t - c.start, plan, source) { out = blend(l, over: out, c.blend, R) }
        }
        for l in p.layers.sorted(by: { $0.lane < $1.lane }) where t >= l.start - 1e-4 && t < l.start + l.dur - 1e-4 {
            if let f = l.fx { out = effect(out, f, t - l.start, luz: Catalog.fxDef(f.id)?.kind == .vx ? luz(plan, active, t) : nil) }
            if let f = l.filter { out = filter(out, f, t - l.start) }
            if !l.adjust.isEmpty { out = adjust(out, l.adjust, t) }
        }
        if let f = p.marco { out = marco(out.cropped(to: R), f, t) }
        for x in p.texts.sorted(by: { $0.lane < $1.lane }) where t >= x.start - 1e-4 && t < x.start + x.dur - 1e-4 {
            if x.caption && p.hideCaptions { continue }
            if let l = TextRender.shared.layer(x, at: t - x.start, canvas: plan.size) { out = l.composited(over: out) }
        }
        return out.cropped(to: R)
    }

    // MARK: Un clip
    /// La imagen del clip ya estabilizada, si lo está
    func quieto(_ i: CIImage?, _ c: Clip, _ t: Double, _ plan: RenderPlan) -> CIImage? {
        guard let i, c.estab != nil, plan.sueltas[c.id] == nil else { return i }
        return Estable.shared.aplica(i, c, t, plan.dir)
    }
    func clipSource(_ c: Clip, _ plan: RenderPlan, _ source: (CMPersistentTrackID) -> CVPixelBuffer?) -> CIImage? {
        if let i = plan.sueltas[c.id] { return i }
        if c.media.kind == .photo { return photo(plan.dir.appendingPathComponent(c.media.file)) }
        guard let id = plan.tracks[c.id], let pb = source(id) else { return nil }
        let img = CIImage(cvPixelBuffer: pb)
        let o = img.oriented(forExifOrientation: Int32(c.media.orientation))
        return o.transformed(by: .init(translationX: -o.extent.minX, y: -o.extent.minY))
    }

    func photo(_ url: URL) -> CIImage? {
        if let i = photos.object(forKey: url.path as NSString) { return i }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let out = c.makeImage() else { return nil }
        let i = CIImage(cgImage: out, options: [.colorSpace: NSNull()])
        photos.setObject(i, forKey: url.path as NSString)
        return i
    }

    /// Devuelve la capa colocada en el lienzo (transparente alrededor)
    func layer(_ c: Clip, _ src: CIImage, _ t: Double, _ plan: RenderPlan, _ source: (CMPersistentTrackID) -> CVPixelBuffer?) -> CIImage? {
        let R = plan.size
        var v = c.kfs.isEmpty ? c.xf : kfValue(c.kfs, base: c.xf, at: t)
        let pose = Anim.combined(in: c.animIn, out: c.animOut, loop: c.animLoop, t: t, dur: c.dur)
        v.opacity *= pose.opacity
        if v.opacity <= 0.001 { return nil }
        let E = src.extent
        // Recorte (en fracciones, desde arriba a la izquierda)
        let cr = CGRect(x: E.width * c.crop.x, y: E.height * (1 - c.crop.y - c.crop.h), width: E.width * c.crop.w, height: E.height * c.crop.h).integral.intersection(E)
        guard cr.width > 1, cr.height > 1 else { return nil }
        let fit = c.fill ? max(R.width / cr.width, R.height / cr.height) : min(R.width / cr.width, R.height / cr.height)
        // Se trabaja al tamaño que se va a ver, sin ampliar por encima del original
        let pre = min(1, fit * max(0.05, min(4, v.scale)))
        func prep(_ i: CIImage) -> CIImage {
            var q = i.cropped(to: cr).transformed(by: .init(translationX: -cr.minX, y: -cr.minY))
            if pre < 0.999 {
                if pre < 0.5, plan.final { q = q.applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": pre, "inputAspectRatio": 1.0]) } else {
                    // En la vista previa se encoge a mitades: con vídeo 4K cuesta mucho menos y no deja dientes
                    var k = pre; q = q.clampedToExtent()
                    while k < 0.5 { q = q.transformed(by: .init(scaleX: 0.5, y: 0.5)).cropped(to: CGRect(x: -2, y: -2, width: cr.width * pre / k * 0.5 + 4, height: cr.height * pre / k * 0.5 + 4)).insertingIntermediate(cache: false); k *= 2 }
                    q = q.transformed(by: .init(scaleX: k, y: k))
                }
            }
            let r = CGRect(x: 0, y: 0, width: max(2, (cr.width * pre).rounded(.down)), height: max(2, (cr.height * pre).rounded(.down)))
            return q.cropped(to: r)
        }
        var img = prep(src)
        let e = img.extent, sz = CIVector(x: e.width, y: e.height)
        var strokeImg: CIImage? = nil
        if let k = c.cut, !k.matte.isEmpty, let mid = plan.mattes[c.id], let mb = source(mid) {
            // La silueta está guardada con el mismo giro que el vídeo original
            var m = CIImage(cvPixelBuffer: mb).oriented(forExifOrientation: Int32(c.media.orientation))
            m = m.transformed(by: .init(translationX: -m.extent.minX, y: -m.extent.minY))
            m = m.transformed(by: .init(scaleX: E.width / m.extent.width, y: E.height / m.extent.height))
            m = quieto(m, c, t, plan) ?? m
            let mm = prep(m)
            if k.stroke != "no" {
                let kind: Double = k.stroke == "sombra" ? 4 : k.stroke == "neon" ? 3 : k.stroke == "doble" ? 2 : 1
                let g = kind > 2 ? blurred(mm, e.height * (0.008 + 0.03 * k.strokeW)) : mm
                strokeImg = run("contorno", e, [mm, g, sz, vec(k.strokeColor), CIVector(x: k.strokeW, y: kind, z: 0, w: 0)])
            }
            img = run("silueta", e, [img, mm, sz, k.invert ? 1.0 : 0.0]) ?? img
        }
        if let k = c.chroma { img = run("croma", e, [img, sz, vec(k.color), CIVector(x: k.tol, y: k.soft, z: k.spill, w: 0)]) ?? img }
        if !c.adjust.isEmpty { img = adjust(img, c.adjust, t) }
        if let f = c.filter { img = filter(img, f, t) }
        for f in c.fx { img = effect(img, f, t, luz: Catalog.fxDef(f.id)?.kind == .vx ? Escena.shared.de(c, plan.dir) : nil) }
        if let s = strokeImg { img = img.composited(over: s) }
        if let f = c.marco { img = marco(img.cropped(to: e), f, t) }
        if let m = c.mask, let type = Catalog.masks.first(where: { $0.0 == m.id })?.3 {
            img = run("mascara", e, [img, sz, type, CIVector(x: m.x, y: m.y, z: m.w, w: m.h), CIVector(x: m.rot * .pi / 180, y: m.feather, z: m.round, w: m.invert ? 1 : 0)]) ?? img
        }
        if pose.blur > 0.01 { img = blurred(img.cropped(to: e), pose.blur * e.width * 0.05, clamp: false) }
        // Borde transparente de un píxel: sin él, al girar o encoger se estiran los píxeles del filo
        let moved = abs(v.rot + pose.rot) > 0.01 || c.mask != nil || c.cut != nil || c.chroma != nil || c.sticker || abs(v.scale * pose.scale - 1) > 0.001 || pose.sx != 1 || pose.sy != 1
        if moved { img = img.cropped(to: e.insetBy(dx: 1, dy: 1)).composited(over: CIImage(color: .clear).cropped(to: e.insetBy(dx: -3, dy: -3))) }
        // Colocación
        let s = fit * v.scale * pose.scale / pre
        var m = CGAffineTransform(translationX: -e.midX, y: -e.midY)
        m = m.concatenating(.init(scaleX: s * pose.sx * (c.flipH ? -1 : 1), y: s * pose.sy * (c.flipV ? -1 : 1)))
        m = m.concatenating(.init(rotationAngle: -(v.rot + pose.rot) * .pi / 180))
        m = m.concatenating(.init(translationX: R.width * (0.5 + v.x + pose.dx), y: R.height * (0.5 - v.y - pose.dy)))
        img = img.transformed(by: m, highQualityDownsample: false)
        if v.opacity < 0.999 { img = fade(img, v.opacity) }
        return img
    }

    /// CIColorMatrix trabaja sin premultiplicar: basta con bajar el alfa
    func fade(_ i: CIImage, _ k: Double) -> CIImage {
        i.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: k)])
    }

    func blurred(_ i: CIImage, _ r: Double, clamp: Bool = true) -> CIImage {
        let e = i.extent
        guard r > 0.3 else { return i }
        // Radio grande: se desenfoca en pequeño, mucho más rápido e igual a la vista
        let k = r > 12 ? 0.25 : r > 5 ? 0.5 : 1.0
        var q = clamp ? i.clampedToExtent() : i
        if k < 1 { q = q.transformed(by: .init(scaleX: k, y: k)) }
        q = q.applyingFilter("CIGaussianBlur", parameters: ["inputRadius": r * k])
        if k < 1 { q = q.transformed(by: .init(scaleX: 1 / k, y: 1 / k)) }
        return clamp ? q.cropped(to: e) : q.cropped(to: e.insetBy(dx: -r * 3, dy: -r * 3))
    }

    /// Luz normal de lo que se ve en la pista principal, para un VX1000 puesto como capa. En una transición pasa poco a poco de un clip al otro
    private func luz(_ plan: RenderPlan, _ active: [Int], _ t: Double) -> Double? {
        let p = plan.project; guard let i = active.first else { return nil }
        let a = Escena.shared.de(p.main[i], plan.dir); guard active.count > 1 else { return a }
        return a + (Escena.shared.de(p.main[i + 1], plan.dir) - a) * min(1, max(0, (t - plan.starts[i + 1]) / max(0.01, p.transDur(i))))
    }
    /// luz: la normal del clip (`Escena`), para el VX1000. Sin ella se mide en la propia imagen
    func effect(_ i: CIImage, _ f: FXUse, _ t: Double, luz: Double? = nil) -> CIImage {
        guard let d = Catalog.fxDef(f.id) else { return i }
        let e = i.extent
        if d.kind != .simple { return analog(i, d, f, t, luz) }
        let rad: Double = ["desenfoque": 0.035 * f.k + 0.004, "desenfpulso": 0.02, "tilt": 0.014, "boceto": 0.006, "crt": 0.01, "rayos": 0.01][f.id] ?? 0.022
        let b = d.blur ? blurred(i, Double(max(e.width, e.height)) * rad) : i
        return run("fx_" + f.id, e, [i, b, CIVector(x: e.width, y: e.height), t * f.speed, f.k]) ?? i
    }

    /// Película, grano, cinta y vídeo digital. Los valores salen del preajuste salvo los que haya tocado el usuario.
    private func analog(_ i: CIImage, _ d: FXDef, _ f: FXUse, _ t0: Double, _ luz: Double?) -> CIImage {
        func v(_ k: String) -> Double { f.p?[k] ?? d.v[k] ?? 0 }
        func q(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> CIVector { CIVector(x: a, y: b, z: c, w: d) }
        let e = i.extent, sz = CIVector(x: e.width, y: e.height), t = t0 * f.speed, k = f.k, zero = q(0, 0, 0, 0), side = Double(min(e.width, e.height))
        var o = i
        switch d.kind {
        case .tape:
            return run("cinta_vhs", e, [o, o, sz, t, q(k, v("def"), v("sang"), v("halo")), q(v("ruido"), v("wob"), v("seg"), v("cab")), q(v("perd"), v("color"), v("lin"), v("ent"))]) ?? i
        case .dv:
            return run("minidv", e, [o, o, sz, t, q(k, v("blo"), v("nit"), v("color")), zero, zero]) ?? i
        case .vx:
            // Cuadro 4:3, como la cámara: se trabaja solo en ese trozo y el resto queda en negro
            if v("cuatro") > 0.5, abs(e.width * 3 - e.height * 4) > 8 {
                let w = min(e.width, e.height * 4 / 3).rounded(.down), h = (w * 3 / 4).rounded(.down), c = CGRect(x: e.minX + ((e.width - w) / 2).rounded(.down), y: e.minY + ((e.height - h) / 2).rounded(.down), width: w, height: h)
                var g = f; g.p = (f.p ?? [:]).merging(["cuatro": 0]) { $1 }
                let r = analog(i.cropped(to: c).transformed(by: .init(translationX: -c.minX, y: -c.minY)), d, g, t0, luz).transformed(by: .init(translationX: c.minX, y: c.minY))
                // Las franjas van encima: Core Image no recorta la salida del núcleo y se veían los bordes estirados
                var out = r
                let negro = CIImage(color: .black)
                func tapa(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) { if x1 - x0 > 1, y1 - y0 > 1 { out = negro.cropped(to: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)).composited(over: out) } }
                tapa(e.minX, c.maxY - 1, e.maxX, e.maxY); tapa(e.minX, e.minY, e.maxX, c.minY + 1)
                tapa(e.minX, e.minY, c.minX + 1, e.maxY); tapa(c.maxX - 1, e.minY, e.maxX, e.maxY)
                return out.cropped(to: e)
            }
            if v("ojo") > 0.01 || v("esq") > 0.01 { o = run("century", e, [o, sz, v("ojo"), v("esq")]) ?? o }
            var b = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: e.width, height: 1))
            if v("est") > 0.01, let l = run("vx_luz", e, [blurred(o, side * 0.012), sz, 0.985 - 0.25 * max(0, v("est") - 0.4)]) {
                let c = l.applyingFilter("CIColumnAverage", parameters: ["inputExtent": CIVector(cgRect: e)]); b = c.transformed(by: .init(translationX: -c.extent.minX, y: -c.extent.minY))
            }
            // Todo lo demás a unas 540 líneas, como la cinta, y se amplía al final: cuesta lo mismo sea cual sea el tamaño del vídeo
            let lin: Double = min(540 * (0.6 + 0.8 * v("de")), side * 1.5) / side, peq: Double = 135 / side
            func caja(_ k: Double) -> CGRect { CGRect(x: 0, y: 0, width: max(2, (Double(e.width) * k / 2).rounded() * 2), height: max(2, (Double(e.height) * k / 2).rounded() * 2)) }
            func tam(_ r: CGRect) -> CIVector { CIVector(x: r.width, y: r.height) }
            let w = caja(lin), g = caja(peq), wz = tam(w), gz = tam(g), p50 = luz ?? Escena.mide(i)
            guard let s = pasa("vx_chico", w, [o], [sz, wz]), let l0 = pasa("vx_log", g, [s], [wz, gz]), let l1 = pasa("vx_cajah", g, [l0], [gz]), let l2 = pasa("vx_guia", g, [l1], [gz]),
                  let l3 = pasa("vx_cajah", g, [l2], [gz]), let l4 = pasa("vx_cajav", g, [l3], [gz]),
                  let x0 = pasa("vx_ccd", w, [s, l4], [wz, gz, q(p50, v("lz") * 1.5, v("no"), v("dr") * 2), q(v("ca"), v("co"), v("qm"), v("ne"))]),
                  let x1 = pasa("vx_campo", w, [x0], [wz, v("fi"), v("en")]), let x2 = pasa("vx_tinta", w, [x1], [wz, v("sg")]), let x3 = pasa("vx_cinta", w, [x2], [wz, t, q(v("re"), v("ru"), v("no"), 0)]) else { return i }
            return pasa("vx_sube", e, [x3, o, b], [wz, sz, q(k, v("est"), 0, 0)]) ?? i
        case .film:
            let glow = v("hal") > 0.01 || v("bloom") > 0.01
            let b = glow ? blurred(o, side * 0.022) : o
            o = run("cine", e, [o, b, sz, t, q(k, v("tono"), v("suav"), v("hal")), q(v("temb") * k, v("parp"), v("suc"), v("ray")), q(v("vin"), 0, v("desg"), v("bloom"))]) ?? o
        case .medido:
            return medido(o, t, gran: v("gran") * k, tam: v("tam"), cro: v("cro"), agl: v("agl"), zonas: (v("gs"), v("gm"), v("gh")), fps: max(1, v("fps")), integ: v("integ"))
        default: break
        }
        if v("gran") > 0.01 {
            o = run("grano_pro", e, [o, o, sz, t, q(v("gran") * k, max(0.6, v("tam")), v("rug"), v("cro")), q(v("gs"), v("gm"), v("gh"), v("integ") * min(1, k * 1.2)), q(max(1, v("fps")), 0, 0, 0)]) ?? o
        }
        if v("marco") > 0.5, k > 0.02 { o = run("ventanilla", e, [o, o, sz, t, q(v("marco"), v("temb"), 0, 0), zero, zero]) ?? o }
        return o
    }

    /// Grano medido en fotos y pasado a vídeo: cambia en cada fotograma y no toca ni el negro ni el blanco puros
    func medido(_ i: CIImage, _ t: Double, gran: Double, tam: Double, cro: Double, agl: Double, zonas: (Double, Double, Double) = (1, 1, 1), fps: Double = 24, integ: Double = 0.65) -> CIImage {
        guard gran > 0.004 else { return i }
        let e = i.extent, (tile, g) = Losa.shared.get(tam: tam, agl: agl, corto: Double(min(e.width, e.height)))
        return run2("grano_med", e, tile, [i, tile, CIVector(x: e.width, y: e.height), t, CIVector(x: gran, y: cro, z: fps, w: g), CIVector(x: zonas.0, y: zonas.1, z: zonas.2, w: integ * min(1, gran * 8))]) ?? i
    }

    func marco(_ i: CIImage, _ f: MarcoUse, _ t: Double) -> CIImage {
        guard let d = Catalog.marcos.first(where: { $0.id == f.id }) else { return i }
        let e = i.extent, tile = Rotulos.shared.get(d.text ? f.texto : ""), ambar = RGBA(1, 0.62, 0.15)
        let a = CIVector(x: d.st, y: f.grosor, z: f.esquinas, w: f.sombra), g = CIVector(x: f.irr, y: Double(f.semilla), z: f.vivo ? 10 : 0, w: 0)
        return run2("marco", e, tile, [i, tile, CIVector(x: e.width, y: e.height), t, a, g, vec(f.color), vec(ambar)]) ?? i
    }

    /// Color por tonos, tono de piel y tono dividido
    private func tonos(_ i: CIImage, _ a: [String: Double]) -> CIImage {
        func g(_ k: String, _ d: Double = 0) -> Double { a[k] ?? d }
        func v(_ p: String, _ o: Int) -> CIVector { CIVector(x: g("\(p)\(o)"), y: g("\(p)\(o + 1)"), z: g("\(p)\(o + 2)"), w: g("\(p)\(o + 3)")) }
        var zonas = g("piel") != 0
        for p in ["h", "s", "l"] { for o in 0..<8 where g("\(p)\(o)") != 0 { zonas = true } }
        guard zonas || g("shS") > 0 || g("mdS") > 0 || g("hiS") > 0 else { return i }
        let e = i.extent, b = zonas ? blurred(i, Double(max(e.width, e.height)) * 0.005) : i
        let sp = CIVector(x: g("shT", 0.55), y: g("shS"), z: g("hiT", 0.11), w: g("hiS")), md = CIVector(x: g("mdT", 0.08), y: g("mdS"), z: g("piel"), w: g("pielA", 0.5))
        return run("color_tonos", e, [i, b, CIVector(x: e.width, y: e.height), v("h", 0), v("h", 4), v("s", 0), v("s", 4), v("l", 0), v("l", 4), sp, md]) ?? i
    }

    /// Curvas de cinco puntos (cm, cr, cg, cb: cuánto se aparta cada punto de la recta) y rueda global
    private func curvas(_ i: CIImage, _ a: [String: Double]) -> CIImage {
        let ks = ["cm", "cr", "cg", "cb"]
        guard (a["glS"] ?? 0) > 0.001 || ks.contains(where: { k in (0..<5).contains { (a["\(k)\($0)"] ?? 0) != 0 } }) else { return i }
        func y(_ k: String, _ n: Int) -> Double { min(1, max(0, Double(n) / 4 + (a["\(k)\(n)"] ?? 0))) }
        func v(_ k: String) -> CIVector { CIVector(x: y(k, 0), y: y(k, 1), z: y(k, 2), w: y(k, 3)) }
        let e = i.extent, fin = CIVector(x: y("cm", 4), y: y("cr", 4), z: y("cg", 4), w: y("cb", 4))
        return run("curvas", e, [i, CIVector(x: e.width, y: e.height), v("cm"), v("cr"), v("cg"), v("cb"), fin, CIVector(x: a["glT"] ?? 0, y: a["glS"] ?? 0, z: 0, w: 0)]) ?? i
    }

    func adjust(_ i0: CIImage, _ a: [String: Double], _ t: Double) -> CIImage {
        func g(_ k: String) -> Double { a[k] ?? 0 }
        let e = i0.extent
        let i = g("limpia") > 0.004 ? run("limpia", e, [i0, CIVector(x: e.width, y: e.height), g("limpia")]) ?? i0 : i0
        let b = g("claridad") != 0 ? blurred(i, Double(max(e.width, e.height)) * 0.025) : i
        let sz = CIVector(x: e.width, y: e.height)
        let o = run("ajuste", e, [i, b, sz, CIVector(x: g("expo"), y: g("contraste") * 0.7, z: g("luces"), w: g("sombras")),
                                 CIVector(x: g("blancos"), y: g("negros"), z: g("sat"), w: g("viveza")), CIVector(x: g("temp"), y: g("tinte"), z: g("fade"), w: g("vineta")),
                                 CIVector(x: g("nitidez"), y: g("claridad"), z: 0, w: t)]) ?? i
        return medido(curvas(tonos(o, a), a), t, gran: g("grano") * 0.5, tam: 1.4, cro: 0.12, agl: 0)
    }

    // MARK: Filtros
    func filter(_ i: CIImage, _ f: FilterUse, _ t: Double = 0) -> CIImage {
        var o = colorCube(i, f)
        guard let d = Filtros.def(f.id), d.cat == "Recetas" else { return o }
        // Las recetas traen también su halación, su viñeta y su grano
        let e = i.extent, sz = CIVector(x: e.width, y: e.height), z = CIVector(x: 0, y: 0, z: 0, w: 0)
        if d.hal != nil || d.vin != nil {
            let b = d.hal != nil ? blurred(o, Double(min(e.width, e.height)) * 0.022) : o
            o = run("cine", e, [o, b, sz, t, CIVector(x: f.k, y: 0, z: 0, w: d.hal ?? 0), z, CIVector(x: d.vin ?? 0, y: 0, z: 0, w: 0)]) ?? o
        }
        return medido(o, t, gran: (d.gran ?? 0) * f.k, tam: d.tam ?? 1.4, cro: d.cro ?? 0.1, agl: d.agl ?? 0)
    }
    private func colorCube(_ i: CIImage, _ f: FilterUse) -> CIImage {
        guard let data = lut(f) else { return i }
        let n = Int(pow(Double(data.count / 16), 1 / 3.0).rounded())
        let o = i.applyingFilter("CIColorCube", parameters: ["inputCubeDimension": n, "inputCubeData": data])
        if f.k >= 0.995 { return o }
        return o.applyingFilter("CIDissolveTransition", parameters: ["inputTargetImage": i, "inputTime": 1 - f.k]).cropped(to: i.extent)
    }
    static var lutDir: URL { Store.root.appendingPathComponent("LUT", isDirectory: true) }

    func lut(_ f: FilterUse) -> Data? {
        let id = f.id, car = ((f.car ?? 0) * 30).rounded() / 30, cal = ((f.cal ?? 0) * 30).rounded() / 30, luz = ((f.luz ?? 0) * 20).rounded() / 20, key = car == 0 && cal == 0 && luz == 0 ? id : "\(id)|\(car)|\(cal)|\(luz)"
        lock.lock(); defer { lock.unlock() }
        if let d = luts[key] { return d }
        if luts.count > 90 { luts.removeAll() }
        var d: Data? = nil
        if id.hasPrefix("lut:") { d = Self.readCube(Self.lutDir.appendingPathComponent(String(id.dropFirst(4)))) }
        else if Filtros.def(id) != nil { d = Filtros.table(id, car: car, cal: cal, luz: luz) }
        else if let r = Catalog.viejos.first(where: { $0.id == id })?.r { d = Self.bake(r) }
        if let d { luts[key] = d }
        return d
    }
    static func bake(_ r: Catalog.Recipe, n: Int = 25) -> Data {
        var o = [Float](); o.reserveCapacity(n * n * n * 4)
        func st(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
        for bi in 0..<n { for gi in 0..<n { for ri in 0..<n {
            var c = [Double(ri), Double(gi), Double(bi)].map { $0 / Double(n - 1) }
            let mx = c.max()!, mn = c.min()!, ch = mx - mn
            if ch > 1e-5 {
                // Peso por familias de color
                var h = 0.0
                if mx == c[0] { h = (c[1] - c[2]) / ch } else if mx == c[1] { h = 2 + (c[2] - c[0]) / ch } else { h = 4 + (c[0] - c[1]) / ch }
                h = h * 60; if h < 0 { h += 360 }
                func near(_ q: Double, _ w: Double) -> Double { let d = min(abs(h - q), 360 - abs(h - q)); return st(w, 0, d) * min(1, ch * 2) }
                let sk = near(28, 32) * r.skin, gr = near(110, 60) * r.green, bl = near(220, 60) * r.blue
                c[0] += sk * 0.05 + gr * 0.09; c[1] += sk * 0.02 - gr * 0.02 + bl * 0.07; c[2] += -sk * 0.04 - gr * 0.05 - bl * 0.05; c[0] -= bl * 0.03
            }
            c = c.map { max(0, $0) * pow(2, r.exp * 1.4) }
            c[0] += r.temp * 0.16; c[2] -= r.temp * 0.16; c[1] -= r.tint * 0.12; c[0] += r.tint * 0.05; c[2] += r.tint * 0.05
            c = c.map { v in   // contraste en S
                let x = min(1.2, max(0, v)); let s = x < 1 ? x * x * (3 - 2 * x) : x
                return r.con >= 0 ? x + (s - x) * r.con * 2.2 : x + (0.5 - x) * (-r.con)
            }
            if r.soft > 0 { c = c.map { $0 > 0.7 ? $0 - ($0 - 0.7) * r.soft * 0.35 * min(1, ($0 - 0.7) / 0.3) : $0 } }
            var l = 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]
            let sat = r.bw > 0 ? 0 : r.sat
            c = c.map { l + ($0 - l) * sat }
            l = min(1, max(0, l))
            let ws = pow(1 - l, 1.5), wh = pow(l, 1.5)
            c[0] += r.sh.0 * ws + r.hi.0 * wh; c[1] += r.sh.1 * ws + r.hi.1 * wh; c[2] += r.sh.2 * ws + r.hi.2 * wh
            c = c.map { $0 * (1 - r.fade * 0.9) + r.fade * 0.75 }
            for v in c { o.append(Float(min(1, max(0, v)))) }
            o.append(1)
        } } }
        return o.withUnsafeBufferPointer { Data(buffer: $0) }
    }
    static func readCube(_ url: URL) -> Data? {
        guard let s = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        var n = 0, v: [Float] = []
        for line in s.split(whereSeparator: \.isNewline) {
            let p = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let f = p.first else { continue }
            if f == "LUT_3D_SIZE", p.count > 1 { n = Int(p[1]) ?? 0; continue }
            if p.count == 3, let r = Float(p[0]), let g = Float(p[1]), let b = Float(p[2]) { v += [min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b)), 1] }
        }
        guard n > 1, n <= 64, v.count == n * n * n * 4 else { return nil }
        return v.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    func blend(_ a: CIImage, over b: CIImage, _ mode: String, _ R: CGRect) -> CIImage {
        let name = Catalog.blends.first { $0.0 == mode }?.2 ?? "CISourceOverCompositing"
        if name == "CISourceOverCompositing" { return a.composited(over: b).cropped(to: R) }
        return a.cropped(to: R).applyingFilter(name, parameters: ["inputBackgroundImage": b]).cropped(to: R)
    }

    func transitionPreview(_ id: String, _ a: CIImage, _ b: CIImage, _ p: Double) -> CIImage? {
        run("tr_" + id, a.extent, [a, b, CIVector(x: a.extent.width, y: a.extent.height), p])
    }

    func ci(_ c: RGBA) -> CIColor { CIColor(red: c.r, green: c.g, blue: c.b, alpha: c.a) }
    func vec(_ c: RGBA) -> CIVector { CIVector(x: c.r, y: c.g, z: c.b, w: c.a) }

    func cg(_ i: CIImage) -> CGImage? { ctx.createCGImage(i, from: i.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) }
}
