#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
import UIKit
import AVFoundation
import CoreImage

/// Pruebas automáticas en el simulador de GitHub. No va dentro del IPA.
enum Prueba {
    static let base = env["MAC"].map { URL(fileURLWithPath: $0 + "/media") } ?? Store.root.appendingPathComponent("prueba")
    static let out = env["MAC"].map { URL(fileURLWithPath: $0 + "/salida-mac") } ?? Store.root.appendingPathComponent("salida")
    static var env: [String: String] { ProcessInfo.processInfo.environment }
    static func log(_ s: String) {
        print("PRUEBA " + s)
        let u = out.appendingPathComponent("registro.txt"), d = (s + "\n").data(using: .utf8)!
        if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(d); try? h.close() } else { try? d.write(to: u) }
    }
    static func start() {
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        Task {
            if env["PRUEBA"] == "copia2" {
                // Una copia vuelta a comprimir en un ordenador también tiene que servir
                let s: String; do { let r = try await Copia.trae(f("re.zip")) { _ in }; s = "copia recomprimida: \(r.frase)" } catch { s = "FALLO copia recomprimida: \(error.localizedDescription)" }
                try? s.data(using: .utf8)?.write(to: out.appendingPathComponent("copia2.txt")); return
            }
            if env["PRUEBA"] == "motor" { await motor(); try? Data().write(to: out.appendingPathComponent("fin")) }
            else if let p = await demo() { await MainActor.run { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if env["PRUEBA"] == "ui" { NotificationCenter.default.post(name: .init("abrir"), object: p) } } } }
        }
    }
    @MainActor static func hook(_ m: EditorModel) {
        guard env["PRUEBA"] == "ui" else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            m.player.seek(Double(env["T"] ?? "") ?? 1.2)
            switch env["SEL"] ?? "" {
            case "main": m.sel = .main(m.p.main[Int(env["N"] ?? "0")!].id)
            case "overlay": m.sel = m.p.overlays.first.map { .overlay($0.id) }
            case "text": m.sel = m.p.texts.first { !$0.caption }.map { .text($0.id) }
            case "cap": m.sel = m.p.texts.first { $0.caption }.map { .text($0.id) }
            case "audio": m.sel = m.p.audios.first.map { .audio($0.id) }
            case "trans": m.sel = .trans(m.p.main[0].id)
            default: break
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if let q = env["PANEL"], let p = Panel(rawValue: q) { m.panel = p }; if env["PLAY"] != nil { m.player.play() }; if let e = env["PAPELERA"] { m.papelera = e == "1" } }
        }
    }
    /// Si algo se queda colgado, se anota y se sigue
    static func limit<X>(_ s: Double, _ f: @escaping () async throws -> X) async throws -> X {
        try await withCheckedThrowingContinuation { c in
            let l = NSLock(); var done = false
            func end(_ r: Result<X, Error>) { l.lock(); defer { l.unlock() }; if !done { done = true; c.resume(with: r) } }
            Task.detached { do { end(.success(try await f())) } catch { end(.failure(error)) } }
            Task.detached { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)); end(.failure(Fail("colgado más de \(Int(s)) s"))) }
        }
    }
    static func files() -> [URL] { ((try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent } }
    static func f(_ n: String) -> URL { base.appendingPathComponent(n) }

    static func demo() async -> Project? {
        var p = Project(); p.id = "demo"; p.name = "Viaje a la costa"
        try? FileManager.default.removeItem(at: Store.dir(p.id)); let d = Store.dir(p.id)
        do {
            func clip(_ n: String, _ s: Double, _ l: Double) async throws -> Clip { var c = Clip(media: try await Media.add(f(n), to: d)); c.srcStart = s; c.srcDur = c.media.kind == .photo ? l : min(l, c.media.duration - s); return c }
            var a = try await clip("v1.mp4", 0.5, 4), b = try await clip("v2.mp4", 0, 5), c = try await clip("v3.mov", 0, 4), e = try await clip("f1.jpg", 0, 2.5)
            a.trans = TransUse(id: "proyector", dur: 0.6); a.fill = true; a.filter = FilterUse(id: "v:KP4", k: 0.9, car: 0.3); a.fx = [FXUse(id: "mmedio", k: 1)]; a.adjust = ["h4": -0.4, "shS": 0.25]; b.curve = SpeedMap.presets[1].2; b.curveName = "heroe"; b.fill = true; b.trans = TransUse(id: "fugafranja", dur: 0.7)
            c.filter = FilterUse(id: "r:CineStill 800T", k: 0.9); c.kfs = [Keyframe(t: 0, v: Xform()), Keyframe(t: 1.5, v: Xform(scale: 1.6, rot: 8))]; c.trans = TransUse(id: "cinta", dur: 0.5); b.fx = [FXUse(id: "f35t", k: 1)]
            e.fill = true; e.animLoop = AnimUse(id: "respirar", dur: 2)
            p.main = [a, b, c, e]
            var o = try await clip("f2.jpg", 0, 2.5); o.start = 0.8; o.xf = Xform(x: 0.2, y: -0.24, scale: 0.42, rot: 6); o.marco = MarcoUse(id: "polaroid", color: RGBA(0.957, 0.941, 0.92), sombra: 0.2); o.animIn = AnimUse(id: "pop", dur: 0.5); p.overlays = [o]
            var x = TextItem(); x.text = "Un día en la costa"; x.start = 0.4; x.dur = 2.6; x.xf.y = -0.05; x.style = Catalog.textPresets()[10].1; x.animIn = AnimUse(id: "letras", dur: 0.7); p.texts = [x]
            let w = ["Hoy", "nos", "vamos", "a", "la", "playa", "con", "la", "cámara", "nueva.", "Y", "mira", "qué", "luz", "tan", "bonita", "hay."]
            p.texts += Media.captions(w.enumerated().map { WordT(s: $1, t: 0.2 + Double($0) * 0.42, d: 0.36) }, maxChars: 20, style: Catalog.captionPresets()[4].1); for i in p.texts.indices.dropFirst() { p.texts[i].lane = 0 }; p.texts[0].lane = 1
            let m = try await Media.info(f("musica.m4a")); try FileManager.default.copyItem(at: f("musica.m4a"), to: d.appendingPathComponent("musica.m4a"))
            var au = AudioItem(file: "musica.m4a", name: "Olas de verano"); au.fileDur = m.duration; au.srcDur = min(m.duration, p.mainDuration); au.volume = 0.8; au.fadeOut = 1; au.beats = await Media.beats(f("musica.m4a"), fine: false); p.audios = [au]
            var l = LayerFX(); l.fx = FXUse(id: "s8", k: 1); l.start = 4; l.dur = 2.5; p.layers = [l]
            Store.shared.save(p)
            if let i = await EditorModel.still(p, dir: d, at: 1.6, short: 360) { await MainActor.run { Store.shared.setCover(p, i) } }
            return p
        } catch { log("FALLO demo: \(error)"); return nil }
    }

    static func sheet(_ name: String, _ items: [(String, CIImage?)], _ cols: Int, _ size: CGSize) {
        let rows = (items.count + cols - 1) / cols, cell = CGSize(width: size.width + 6, height: size.height + 20)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let im = UIGraphicsImageRenderer(size: CGSize(width: cell.width * CGFloat(cols), height: cell.height * CGFloat(rows)), format: f).image { c in
            UIColor.black.setFill(); c.fill(CGRect(x: 0, y: 0, width: 9999, height: 9999))
            for (i, x) in items.enumerated() {
                let p = CGPoint(x: CGFloat(i % cols) * cell.width + 3, y: CGFloat(i / cols) * cell.height)
                if let g = x.1, let cg = Renderer.shared.cg(g.cropped(to: CGRect(origin: .zero, size: size))) { UIImage(cgImage: cg).draw(in: CGRect(origin: CGPoint(x: p.x, y: p.y + 17), size: size)) }
                (x.0 as NSString).draw(at: CGPoint(x: p.x + 2, y: p.y + 2), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 11), .foregroundColor: x.1 == nil ? UIColor.red : .white])
            }
        }
        try? im.jpegData(compressionQuality: 0.85)?.write(to: out.appendingPathComponent(name + ".jpg"))
    }
    static func small(_ n: String, _ s: CGSize) -> CIImage {
        guard let i = Renderer.shared.photo(f(n)) else { return CIImage(color: .red).cropped(to: CGRect(origin: .zero, size: s)) }
        let k = max(s.width / i.extent.width, s.height / i.extent.height), q = i.transformed(by: .init(scaleX: k, y: k))
        let r = q.transformed(by: .init(translationX: -(q.extent.width - s.width) / 2, y: -(q.extent.height - s.height) / 2)).cropped(to: CGRect(origin: .zero, size: s))
        return Renderer.shared.cg(r).map { CIImage(cgImage: $0, options: [.colorSpace: NSNull()]) } ?? r
    }

    /// Recortar un clip con curva: lo que queda tiene que ir a la misma velocidad que antes
    static func curvas() {
        var peor = 0.0, dur = 0.0
        for pr in SpeedMap.presets { for left in [true, false] { for q in [0.2, 0.7, 1.6] {
            var c = Clip(media: MediaRef(file: "", kind: .video, duration: 20)); c.srcStart = 4; c.srcDur = 8; c.curve = pr.2
            var n = c; SpeedMap.trim(&n, left: left, left ? q : -q); dur = max(dur, abs((c.dur - n.dur) - min(q, c.dur - 0.1)))
            for i in 1..<20 { let t = n.dur * Double(i) / 20, a = SpeedMap.source(n, t), b = SpeedMap.source(c, left ? t + c.dur - n.dur : t); peor = max(peor, abs(a - b)) }
            var x = c; SpeedMap.trim(&x, left: left, left ? -q : q); if x.dur <= c.dur || x.srcStart < -0.001 || x.srcStart + x.srcDur > 20.001 { log("FALLO alargar \(pr.0)") }
            for i in 0...10 { let s = c.srcStart + c.srcDur * Double(i) / 10; if abs(SpeedMap.source(c, SpeedMap.out(c, s)) - s) > 0.01 { log("FALLO ida y vuelta \(pr.0)") } }
        } } }
        log(String(format: "recortar con curva: se desvía %.2f s del original como mucho, duración ±%.3f", peor, dur))
        var c = Clip(media: MediaRef(file: "", kind: .video, duration: 20)); c.srcDur = 10; c.kfs = [Keyframe(t: 0, v: Xform()), Keyframe(t: 4, v: Xform(scale: 3), ease: "lineal")]
        var p = Project(); p.main = [c]; TimelineUIView.trim(&p, .main(c.id), true, 2) { _ in }
        log(String(format: "recortar por la izquierda: empieza en %.2f, dura %.2f, claves %@", p.main[0].srcStart, p.main[0].dur, p.main[0].kfs.map { String(format: "%.1f→%.2f", $0.t, $0.v.scale) }.joined(separator: " ")))
    }
    /// Milisegundos por fotograma con todo puesto: como estaba, y con la vista previa nueva (dos a la vez y tamaño a medida)
    static func rendimiento(_ p0: Project, _ d: URL) async -> String {
        let sz = p0.canvasSize(short: 720), src = CIImage(cgImage: Renderer.shared.cg(small("f1.jpg", CGSize(width: 1080, height: 1920)))!, options: [.colorSpace: NSNull()]), R = Renderer.shared
        let pbs = (0..<3).compactMap { _ -> CVPixelBuffer? in var pb: CVPixelBuffer?; CVPixelBufferCreate(nil, Int(sz.width), Int(sz.height), kCVPixelFormatType_32BGRA, [kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &pb); return pb }
        guard pbs.count == 3 else { return "sin memoria" }
        func plan(_ f: (inout Clip, inout [LayerFX]) -> Void, _ k: Double = 1) -> RenderPlan {
            var p = p0; p.main = [p0.main[0]]; p.overlays = []; p.layers = []; p.main[0].trans = nil; p.main[0].fx = []; p.main[0].filter = nil; p.main[0].adjust = [:]; p.texts = []
            f(&p.main[0], &p.layers); var q = RenderPlan(project: p, size: sz, dir: d, final: false); if k < 1 { q = q.scaled(k) }; q.sueltas = [p.main[0].id: src]; return q
        }
        func todo(_ c: inout Clip, _ l: inout [LayerFX]) { c.fx = [FXUse(id: "glitch"), FXUse(id: "vhs", k: 1)]; c.filter = FilterUse(id: "v:KP4", k: 1, luz: 0.5); c.adjust = ["contraste": 0.2, "h4": -0.4, "cm1": -0.05]; var x = LayerFX(); x.fx = FXUse(id: "g16", k: 1); x.dur = 10; l = [x] }
        func tarea(_ q: RenderPlan, _ c: CIContext, _ i: Int) -> CIRenderTask? { let g = R.frame(q, at: Double(i) / 30) { _ in nil }, o = CIRenderDestination(pixelBuffer: pbs[i % 3]); o.colorSpace = nil; return try? c.startTask(toRender: g, from: CGRect(origin: .zero, size: q.size), to: o, at: .zero) }
        var cpu = 0.0
        /// uno detrás de otro, o con dos en marcha
        func mide(_ q: RenderPlan, _ c: CIContext, doble: Bool) -> Double {
            for i in 0..<4 { autoreleasepool { _ = try? tarea(q, c, i)?.waitUntilCompleted() } }
            let t = Date(); var antes: CIRenderTask?; cpu = 0
            for i in 4..<34 { autoreleasepool {
                let t1 = Date(), n = tarea(q, c, i); cpu += Date().timeIntervalSince(t1) / 30 * 1000
                if doble { _ = try? antes?.waitUntilCompleted(); antes = n } else { _ = try? n?.waitUntilCompleted() }
            } }
            _ = try? antes?.waitUntilCompleted(); return Date().timeIntervalSince(t) / 30 * 1000
        }
        var s: [String] = []
        for (n, f) in [("nada", { _, _ in }), ("glitch", { c, _ in c.fx = [FXUse(id: "glitch")] }), ("vhs", { c, _ in c.fx = [FXUse(id: "vhs", k: 1)] }), ("filtro", { c, _ in c.filter = FilterUse(id: "v:KP4", k: 1, luz: 0.5) }), ("ajustes", { c, _ in c.adjust = ["contraste": 0.2, "h4": -0.4, "cm1": -0.05] }), ("grano 16", { c, _ in c.fx = [FXUse(id: "g16", k: 1)] }), ("grano foto", { c, _ in c.fx = [FXUse(id: "mmedio", k: 1)] }), ("VX1000", { c, _ in c.fx = [FXUse(id: "vx1000", k: 1)] }), ("VX1000 ojo de pez", { c, _ in c.fx = [FXUse(id: "vx1000f", k: 1)] }), ("35 mm", { c, _ in c.fx = [FXUse(id: "f35", k: 1)] })] as [(String, (inout Clip, inout [LayerFX]) -> Void)] { let v = { () -> Double in let q = plan(f); return mide(q, R.vista(q), doble: false) }(); s.append(String(format: "%@ %.1f (cpu %.1f)", n, v, cpu)) }
        log("  por separado: " + s.joined(separator: " · "))
        let a = mide(plan(todo), R.ctx, doble: false), b = mide(plan(todo), R.ligero, doble: true), c7 = mide(plan(todo, 0.7), R.ligero, doble: true), c5 = mide(plan(todo, 0.48), R.ligero, doble: true)
        return String(format: "todo junto: antes %.1f ms · ahora %.1f ms · al 70 %% %.1f ms · al 48 %% %.1f ms (cpu %.1f)", a, b, c7, c5, cpu)
    }

    /// Exporta y mide cuánto tiembla lo exportado (cambios bruscos de movimiento, en milésimas del ancho)
    static func exporta(_ q: Project, _ d: URL, _ n: String) async throws -> Double {
        let u = try await Exporter().run(q, dir: d, res: 540, fps: 30, quality: 1) { _ in }, to = out.appendingPathComponent(n)
        try? FileManager.default.removeItem(at: to); try FileManager.default.copyItem(at: u, to: to)
        let m = try await Media.add(u, to: d); var c = Clip(media: m); c.srcDur = m.duration
        let e = try await Estable.mide(c, dir: d) { _ in }, x = try JSONDecoder().decode(Estable.Medida.self, from: Data(contentsOf: d.appendingPathComponent(e.file))); var s = 0.0
        for i in 2..<x.t.count { s += hypot(Double(x.mov[i * 4] - x.mov[i * 4 - 4]), Double(x.mov[i * 4 + 1] - x.mov[i * 4 - 3])) }
        return s / Double(max(1, x.t.count - 2)) * 1000
    }

    /// Lo que decide el ✓, la ✕, «En todos» y el sonido que va con el look
    @MainActor static func paneles(_ p0: Project) async throws -> String {
        var mal: [String] = []; func ve(_ n: String, _ b: Bool) { if !b { mal.append(n) } }
        var p = p0; p.id = "paneles"; let dp = Store.dir(p.id); try? FileManager.default.removeItem(at: dp); try FileManager.default.copyItem(at: Store.dir(p0.id), to: dp)
        for i in p.main.indices { p.main[i].fx = []; p.main[i].filter = nil }
        let m = EditorModel(p), a = p.main[0].id, vistas = PanelView(m: m, panel: .film), filtros = PanelView(m: m, panel: .filters)
        func espera() async { for _ in 0..<300 where m.busy != nil { try? await Task.sleep(nanoseconds: 100_000_000) } }
        func pon(_ id: String?) { let vx = EditorModel.llevaVX(m.clip); m.editClip { $0.fx = id.map { [FXUse(id: $0, k: 1)] } ?? [] }; m.sonidoConLook(antes: vx) }
        m.sel = .main(a); m.panel = .filters
        m.editClip { $0.filter = FilterUse(id: "v:KP4", k: 1) }; m.editClip("x") { $0.filter?.k = 0.4 }; ve("se ve antes de aceptar", m.clip?.filter?.k == 0.4); ve("deshacer dentro", m.puedeDeshacer)
        m.descarta(); ve("descartar", m.p == p && m.undoStack.isEmpty && m.panel == nil && m.sel == .main(a))
        m.panel = .filters; m.editClip { $0.filter = FilterUse(id: "v:KP4", k: 1) }; m.editClip { $0.filter?.k = 0.4 }; m.undo(); ve("un paso atrás dentro", m.clip?.filter?.k == 1); m.undo(); m.undo(); ve("no pasa de donde se abrió", m.p == p && m.panel == .filters)
        m.editClip { $0.filter = FilterUse(id: "v:KP4", k: 1) }; m.todos(filtros.paraTodos); ve("en todos al encender", m.p.main.allSatisfy { $0.filter?.k == 1 })
        m.editClip("x") { $0.filter?.k = 0.3 }; if let f = filtros.paraTodos { m.reparte(f) }; ve("en todos lo que se mueve después", m.p.main.allSatisfy { $0.filter?.k == 0.3 })
        m.todos(nil); ve("apagar en todos", m.p.main.dropFirst().allSatisfy { $0.filter == nil } && m.clip?.filter?.k == 0.3); m.todos(filtros.paraTodos)
        m.confirma(); ve("un solo paso en el historial", m.undoStack == [p] && m.p.main.allSatisfy { $0.filter?.k == 0.3 }); m.undo(); ve("deshacer lo aceptado", m.p == p)
        m.panel = .adjust; m.ajusta(["exposicion": 0.2], nil); m.ajusta(["contraste": 0.2], nil); m.confirma(); ve("ajustes paso a paso", m.undoStack.count == 2); m.undo(); m.undo()
        // El sonido entra y sale con el look, y «En todos» lo lleva a cada clip que tenga sonido
        let con = m.p.main.filter { $0.media.kind == .video && $0.media.hasAudio }.count; ve("hay clips con sonido", con > 1 && m.clip?.media.hasAudio == true)
        m.panel = .film; m.todos(vistas.paraTodos); pon("vx1000t"); if let f = vistas.paraTodos { m.reparte(f) }; await espera()
        ve("look en todos", m.p.main.allSatisfy { EditorModel.llevaVX($0) }); ve("sonido en todos", m.p.main.filter { $0.vxSon != nil && $0.audioFile != nil }.count == con); ve("cada uno el suyo", Set(m.p.main.compactMap(\.audioFile)).count == con)
        m.confirma(); ve("película y sonido, un paso", m.undoStack == [p])
        m.panel = .film; m.sonidoVX(nil); pon("vx1000n"); await espera(); ve("apagado se queda apagado", m.clip?.vxSon == nil && EditorModel.llevaVX(m.clip)); m.descarta(); ve("descartar devuelve el sonido", m.clip?.vxSon != nil)
        m.panel = .film; m.todos(vistas.paraTodos); pon(nil); if let f = vistas.paraTodos { m.reparte(f) }; await espera(); m.confirma(); ve("al quitar el look se va el sonido", m.p.main.allSatisfy { $0.vxSon == nil && $0.audioFile == nil && $0.fx.isEmpty })
        // Una capa: «Ninguno» no cierra el panel ni pierde su sitio
        m.sel = nil; m.panel = .layerFilm; m.addLayer(LayerFX(kind: "efecto", fx: FXUse(id: "vhs", k: 1))); ve("capa nueva sin cerrar", m.panel == .layerFilm && m.layerFX != nil); let antes = m.undoStack.count; m.descarta(); ve("descartar capa", m.sel == nil && m.p.layers.count == p.layers.count && m.undoStack.count < antes)
        // Un proyecto de la 0.9 con el sonido viejo se actualiza solo al abrirlo
        var q = p; q.main[0].vxSon = try JSONDecoder().decode(SonidoVX.self, from: Data("{\"k\":1,\"golpe\":0.5,\"ruido\":0.5}".utf8)); q.main[0].audioFile = "voz-vieja.caf"; ve("el viejo se reconoce", q.main[0].vxSon?.ver == nil)
        q.main[1].vxSon = try JSONDecoder().decode(SonidoVX.self, from: Data("{\"k\":1.2,\"golpe\":0.5,\"ruido\":0.5,\"tipo\":1,\"ver\":2}".utf8)); q.main[1].audioFile = "voz-vieja2.caf"       // y uno de la 0.9.2
        let m2 = EditorModel(q); for _ in 0..<300 where m2.busy != nil { try? await Task.sleep(nanoseconds: 100_000_000) }
        ve("sonido viejo rehecho", m2.p.main[0].vxSon == SonidoVX() && m2.p.main[0].audioFile != "voz-vieja.caf" && m2.p.main[1].vxSon == SonidoVX() && m2.p.main[1].audioFile != "voz-vieja2.caf" && m2.undoStack.isEmpty); m2.close()
        m.close(); try? FileManager.default.removeItem(at: Store.dir(p.id)); Store.shared.projects.removeAll { $0.id == "paneles" }
        return mal.isEmpty ? "bien" : "FALLO: " + mal.joined(separator: ", ")
    }

    static func motor() async {
        let R = Renderer.shared
        log(out.path); log("núcleos \(R.kernelCount) de \(Catalog.fx.filter { $0.kind == .simple }.count + Catalog.trans.count + 28)")
        let S = CGSize(width: 180, height: 320), a = small("f1.jpg", S), b = small("f2.jpg", S), full = CGSize(width: 540, height: 960), A = small("f2.jpg", full)
        func down(_ i: CIImage) -> CIImage { R.cg(i.cropped(to: CGRect(origin: .zero, size: full))).map { CIImage(cgImage: $0, options: [.colorSpace: NSNull()]).applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": 1 / 3.0]) } ?? i }
        sheet("efectos", Catalog.fx.map { ($0.name, down(R.effect(A, FXUse(id: $0.id, k: $0.kind == .simple ? 0.75 : 1), 0.37))) }, 11, S)
        sheet("transiciones", Catalog.trans.map { ($0.name, R.transitionPreview($0.id, a, b, 0.42)) }, 10, S)
        sheet("filtros", [("Original", b)] + Filtros.all.map { ($0.name, R.filter(b, FilterUse(id: $0.id, luz: $0.cat == "Recetas" ? nil : 0.5))) }, 12, S)
        sheet("caracter", Filtros.all.filter { $0.sub != nil }.prefix(5).flatMap { d -> [(String, CIImage)] in
            [("−car", -1.0, 0.0), ("+car", 1.0, 0.0), ("−cal", 0.0, -1.0), ("+cal", 0.0, 1.0)].map { x in (d.name + x.0, R.filter(b, FilterUse(id: d.id, car: x.1, cal: x.2))) } }, 10, S)
        sheet("tonos", (0..<8).flatMap { i -> [(String, CIImage)] in [(Catalog.bands[i].0 + " matiz", R.adjust(b, ["h\(i)": 1], 0)), (Catalog.bands[i].0 + " sat", R.adjust(b, ["s\(i)": -1], 0))] }
              + [("piel −", R.adjust(b, ["piel": -1], 0)), ("piel +", R.adjust(b, ["piel": 1], 0)), ("dividido", R.adjust(b, ["shS": 0.6, "hiS": 0.7], 0))], 10, S)
        sheet("marcos", Catalog.marcos.flatMap { d -> [(String, CIImage)] in [(d.name, down(R.marco(A, MarcoUse(id: d.id, color: d.color), 0))), (d.name + " 3", down(R.marco(A, MarcoUse(id: d.id, color: .white, semilla: 3), 0)))] }, 7, S)
        sheet("fugas", Catalog.trans.filter { $0.cat == "Fugas" }.flatMap { d -> [(String, CIImage?)] in [0.2, 0.36, 0.5, 0.64, 0.8].map { k in ("\(d.name) \(k)", R.transitionPreview(d.id, a, b, k)) } }, 10, S)
        sheet("color", [("original", b), ("curva S", R.adjust(b, ["cm1": -0.08, "cm3": 0.08], 0)), ("rojo +", R.adjust(b, ["cr2": 0.15], 0)), ("azul", R.adjust(b, ["cb0": 0.12, "cb4": -0.12], 0)), ("lavado", R.adjust(b, ["cm0": 0.15, "cm4": -0.1], 0)), ("global", R.adjust(b, ["glT": 0.55, "glS": 0.7], 0)), ("ruedas", R.adjust(b, ["shT": 0.6, "shS": 0.6, "hiT": 0.1, "hiS": 0.6], 0)), ("ruido 80", R.adjust(b, ["limpia": 0.8], 0))], 8, S)
        for v in ["vx1000", "vx1000t", "vx1000n", "vx1000f", "vx1000c", "vx1000a"] { let g = small("f1.jpg", CGSize(width: 1080, height: 1920)); if let cg = R.cg(R.effect(g, FXUse(id: v, k: 1), 0.5)) { try? UIImage(cgImage: cg).jpegData(compressionQuality: 0.9)?.write(to: out.appendingPathComponent("look-\(v).jpg")) } }
        // Para compararlo con el prototipo, y que la vista previa (8 bits, y más pequeña si hace falta) se vea como lo exportado
        do {
            func px(_ i: CIImage, _ c: CIContext) -> [UInt8] { let w = Int(i.extent.width), h = Int(i.extent.height); var p = [UInt8](repeating: 0, count: w * h * 4); c.render(i, toBitmap: &p, rowBytes: w * 4, bounds: i.extent, format: .RGBA8, colorSpace: nil); return p }
            func dif(_ a: [UInt8], _ b: [UInt8]) -> Double { zip(a, b).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(max(1, a.count)) }
            func mini(_ i: CIImage) -> CIImage { let z = CGAffineTransform(scaleX: 60 / i.extent.width, y: 106 / i.extent.height); return i.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: ["inputRadius": i.extent.width / 60]).transformed(by: z).cropped(to: CGRect(x: 0, y: 0, width: 60, height: 106)) }
            for n in ["f1", "f2", "f3"] { let g = small(n + ".jpg", CGSize(width: 1080, height: 1920)), l = Escena.mide(g)
                for v in ["vx1000", "vx1000n"] {
                    let u = FXUse(id: v, k: 1), a = R.effect(g, u, 0, luz: l); if let cg = R.cg(a) { try? UIImage(cgImage: cg).pngData()?.write(to: out.appendingPathComponent("proto-\(v)-\(n).png")) }
                    let p = R.effect(small(n + ".jpg", CGSize(width: 346, height: 615)), u, 0, luz: l)
                    var c = Clip(media: MediaRef(file: n + ".jpg", kind: .photo, width: 1080, height: 1920)); c.fx = [u]; var q = Project(); q.main = [c]; let pl = RenderPlan(project: q, size: CGSize(width: 1080, height: 1920), dir: base, final: false), fr = R.frame(pl, at: 0) { _ in nil }
                    let d1 = dif(px(fr, R.vista(pl)), px(a, R.ctx)), d2 = dif(px(mini(p), R.ctx), px(mini(a), R.ctx))
                    log(String(format: "\(v) en \(n): luz %.3f · vista previa contra exportado %.2f · en pequeño %.2f", l, d1, d2) + (d1 < 1 && d2 < 2 ? "" : " · FALLA"))
                }
            }
            // Un proyecto con los mandos de antes: solo cuentan los que siguen existiendo
            let g = small("f2.jpg", CGSize(width: 540, height: 960)), s = dif(px(R.effect(g, FXUse(id: "vx1000", k: 1, p: ["cal": 1.4, "def": 0.9, "quem": 1, "ruido": 1.5, "ojo": 0.3]), 0, luz: 0.6), R.ctx), px(R.effect(g, FXUse(id: "vx1000", k: 1, p: ["ojo": 0.3]), 0, luz: 0.6), R.ctx)); log(String(format: "mandos de la 0.9.2: diferencia %.2f \(s < 0.01 ? "bien" : "FALLA")", s))
        }
        // Las franjas del 4:3 tienen que ser negras de verdad
        do { let im = R.effect(small("f1.jpg", CGSize(width: 1080, height: 1920)), FXUse(id: "vx1000c", k: 1), 0.5)
            for y in [40.0, 1780.0] { if let d = R.cg(im.cropped(to: CGRect(x: 0, y: y, width: 1080, height: 100)))?.dataProvider?.data as Data? { var mx = 0; for (n, b) in d.enumerated() where n % 4 != 3 { mx = max(mx, Int(b)) }; log("franja 4:3 en \(Int(y)): máximo \(mx) \(mx < 4 ? "bien" : "FALLA")") } } }
        curvas()
        do { let t0 = Date(); _ = Losa.shared.get(tam: 1.3, agl: 0.2, corto: 1080); log(String(format: "losa de grano: %.0f ms", Date().timeIntervalSince(t0) * 1000)) }
        sheet("ajustes", Catalog.adjust.flatMap { d in [-0.8, 0.8].map { v in ("\(d.name) \(v)", R.adjust(b, [d.id: d.bi ? v : abs(v)], 0)) } }, 10, S)
        func txt(_ s: TextStyle, _ cap: Bool, _ f: (inout TextItem) -> Void = { _ in }) -> CIImage {
            var x = TextItem(); x.text = cap ? "Mira qué luz tan bonita" : "Un día en\nla costa"; x.style = s; x.caption = cap; x.dur = 3
            if cap { x.words = ["Mira", "qué", "luz", "tan", "bonita"].enumerated().map { WordT(s: $1, t: Double($0) * 0.3, d: 0.3) } }
            f(&x); return (TextRender.shared.layer(x, at: 0.72, canvas: S) ?? .empty()).composited(over: a)
        }
        sheet("textos", Catalog.textPresets().map { ($0.0, txt($0.1, false)) } + Catalog.captionPresets().map { ($0.0, txt($0.1, true)) } + [("máquina", txt(TextStyle(), false) { $0.animIn = AnimUse(id: "maquina", dur: 1.4) }), ("letras", txt(TextStyle(), false) { $0.animIn = AnimUse(id: "letras", dur: 1.2) }), ("ola", txt(TextStyle(), false) { $0.animLoop = AnimUse(id: "ola", dur: 1) })] + Catalog.fonts.map { d in (d.1, { var s = TextStyle(); s.font = d.0; return txt(s, false) }()) }, 12, S)
        for d in Catalog.fonts where UIFont(name: d.0, size: 10) == nil { log("FALTA fuente \(d.0)") }
        // Capas: máscaras, croma y fusiones
        let dir = base, plan = RenderPlan(project: Project(), size: S, dir: dir, final: true)
        func lay(_ n: String, _ f: (inout Clip) -> Void) -> CIImage { var c = Clip(media: MediaRef(file: n, kind: .photo, width: 1080, height: 1920)); f(&c); let s = R.photo(base.appendingPathComponent(n)) ?? b; return R.layer(c, s, 0.4, plan, { _ in nil }).map { R.blend($0, over: a, c.blend, CGRect(origin: .zero, size: S)) } ?? a }
        sheet("capas", Catalog.masks.map { m in (m.1, lay("f2.jpg") { $0.mask = MaskUse(id: m.0, w: 0.7, h: 0.4, rot: 10) }) } + Catalog.blends.map { m in (m.1, lay("f2.jpg") { $0.blend = m.0 }) }
              + [("croma", lay("verde.jpg") { $0.chroma = ChromaUse(color: RGBA(0.1, 0.75, 0.2)) }), ("girada", lay("f2.jpg") { $0.xf = Xform(x: 0.2, y: -0.2, scale: 0.5, rot: 20) }), ("recorte", lay("f2.jpg") { $0.crop = CropRect(x: 0, y: 0, w: 0.5, h: 0.5) })], 12, S)

        // Montaje completo y exportación
        guard let p = await demo() else { return }
        let d = Store.dir(p.id); log(String(format: "proyecto: %.2f s, %d golpes", p.duration, p.audios[0].beats.count))
        let mac = env["MAC"] != nil
        for (r, n) in (mac ? [(1080, "export1080")] : [(Int, String)]()) {
            let t = Date()
            do {
                log("· exportar"); let ex = Exporter(); var last = 0.0
                let u = try await limit(240) { try await ex.run(p, dir: d, res: r, fps: 30, quality: 0.6) { k in if k > last + 0.1 { last = k; log(String(format: "  %.0f %% %.1f s", k * 100, Date().timeIntervalSince(t))) } } }
                let i = try await Media.info(u); let sz = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
                log(String(format: "%@: %.0fx%.0f %.2f s audio=%@ %.1f MB en %.1f s", n, i.width, i.height, i.duration, "\(i.hasAudio)", Double(sz) / 1e6, Date().timeIntervalSince(t)))
                try? FileManager.default.removeItem(at: out.appendingPathComponent(n + ".mp4")); try FileManager.default.moveItem(at: u, to: out.appendingPathComponent(n + ".mp4"))
            } catch { log("FALLO exportar: \(error)") }
        }
        // Herramientas
        func test(_ n: String, _ f: @escaping () async throws -> String) async { let t = Date(); log("· \(n)"); do { let r = try await limit(mac ? 500 : 90, f); log(String(format: "%@: %@ (%.1f s)", n, r, Date().timeIntervalSince(t))) } catch { log("FALLO \(n): \(error.localizedDescription) \(error)") } }
        if mac {
        await test("invertir") { let m = try await Media.reverse(p.main[0], dir: d) { _ in }; try? FileManager.default.copyItem(at: d.appendingPathComponent(m.file), to: out.appendingPathComponent("invertido.mov")); return String(format: "%.2f s de %.2f", m.duration, p.main[0].srcDur) }
        await test("recorte foto") { let m = try Media.cutPhoto(f("f2.jpg"), dir: d, mode: "objeto"); try? FileManager.default.copyItem(at: d.appendingPathComponent(m.file), to: out.appendingPathComponent("recorte.png")); return m.file }
        }
        for v in Catalog.voices { await test("voz " + v.0) { let n = try await Media.treat(f("voz.m4a"), dir: d, voice: v.0, enhance: false); let x = try await Media.pcm(d.appendingPathComponent(n)); return String(format: "%.2f s pico %.2f", Double(x.count) / 44100, x.map(abs).max() ?? 0) } }
        await test("voz limpia") { let n = try await Media.treat(f("voz.m4a"), dir: d, voice: nil, enhance: true); try? FileManager.default.copyItem(at: d.appendingPathComponent(n), to: out.appendingPathComponent("limpia.caf")); return n }
        await test("silencios") { "\(await Media.speech(f("voz.m4a"), from: 0, dur: 6).map { String(format: "%.2f-%.2f", $0.0, $0.1) })" }
        await test("ritmo") { "\(await Media.beats(f("musica.m4a"), fine: false).prefix(10).map { String(format: "%.2f", $0) })" }
        await test("leer") { let v = Media.voices(); let r = try await Media.speak("Hola, esto es una prueba", voice: v.first?.identifier ?? "", rate: 0.5, pitch: 1, dir: d); return "\(v.count) voces, \(r.1) s" }
        await test("copia") {
            let u = try await Copia.saca([p], todo: true) { _ in }, a = try await Copia.trae(u) { _ in }
            await MainActor.run { Store.shared.save(p) }        // cambia la fecha: ya no es el mismo
            let b = try await Copia.trae(u) { _ in }
            var mal = 0; if let n = b.nuevos.first { for x in Store.usados(p) where (try? Data(contentsOf: Store.dir(p.id).appendingPathComponent(x)))?.count != (try? Data(contentsOf: Store.dir(n.id).appendingPathComponent(x)))?.count && x != "proyecto.json" { mal += 1 }; await MainActor.run { Store.shared.delete(n) } }
            // Un trozo de menos tiene que notarse
            var roto = "no se ha notado"; if let d = try? Data(contentsOf: u) { let z = out.appendingPathComponent("rota.zip"); var x = d; x[x.count / 2] ^= 255; try? x.write(to: z); do { let r = try await Copia.trae(z) { _ in }; roto = r.malos.isEmpty ? "FALLA: no se ha notado" : "avisa" } catch { roto = "avisa" }; try? FileManager.default.removeItem(at: z) }
            try? FileManager.default.removeItem(at: out.appendingPathComponent("copia.zip")); try FileManager.default.moveItem(at: u, to: out.appendingPathComponent("copia.zip"))
            return "igual: \(a.frase) · cambiada: \(b.frase) · archivos distintos \(mal) · dañada: \(roto)"
        }
        await test("paneles y sonido con el look") { try await paneles(p) }
        log("versiones: " + [("0.10", "0.9"), ("0.9", "0.10"), ("0.8", "0.7.1"), ("0.8", "0.8"), ("1", "0.9.9")].map { "\($0.0)>\($0.1) \(Version.mayor($0.0, $0.1))" }.joined(separator: " · "))
        await test("sonido VX1000") {
            var x = try await Media.pcm(f("voz.m4a")); let y = x; let t = Date()
            x.withUnsafeMutableBufferPointer { pv_sonido_vx($0.baseAddress, Int32($0.count), 1, 44100, 1, 0.5) }
            func e(_ v: [Float]) -> Double { 10 * log10(v.reduce(0.0) { $0 + Double($1 * $1) } / Double(max(1, v.count)) + 1e-12) }
            return String(format: "%.1f s en %.0f ms, de %.1f a %.1f dB, pico %.2f", Double(x.count) / 44100, Date().timeIntervalSince(t) * 1000, e(y), e(x), x.map(abs).max() ?? 0)
        }
        await test("sonido VX1000 en estéreo") {
            // Izquierda y derecha distintas: los graves van al centro (con una voz el prototipo da 0,8 a 0,9), pero no puede quedar en mono
            let y = try await Media.pcm(f("voz.m4a")); var s = [Float](repeating: 0, count: y.count * 2); for i in y.indices { s[2 * i] = y[i]; s[2 * i + 1] = y[i] * 0.4 }
            let u = d.appendingPathComponent("estereo.caf"); try? FileManager.default.removeItem(at: u); try Media.write(s, u, canales: 2)
            let n = d.appendingPathComponent(try await Media.treat(u, dir: d, voice: nil, enhance: false, vx: SonidoVX())), x = try await Media.pcm(n, canales: 2)
            var l = 0.0, r = 0.0; for i in stride(from: 0, to: x.count - 1, by: 2) { l += Double(x[i] * x[i]); r += Double(x[i + 1] * x[i + 1]) }
            let q = (r / l).squareRoot(), bien = await Media.canales(n) == 2 && q > 0.45 && q < 0.95 && abs(x.count - s.count) < 200
            return String(format: "canales %d, derecha/izquierda %.2f, muestras %d de %d", await Media.canales(n), q, x.count, s.count) + (bien ? "" : " · FALLO")
        }
        await test("sonido VX1000 en un truco") {       // se compara luego con el prototipo
            let n = try await Media.treat(f("truco240.mov"), dir: d, voice: nil, enhance: false, vx: SonidoVX()), to = out.appendingPathComponent("truco-vx.caf")
            try? FileManager.default.removeItem(at: to); try FileManager.default.copyItem(at: d.appendingPathComponent(n), to: to); return n
        }
        await test("estabilizar") {
            // El mismo vídeo quieto con un temblor conocido: al estabilizarlo tiene que volver a estar quieto
            var c = Clip(media: try await Media.add(f("tiembla.mp4"), to: d)); c.srcStart = 0.41; c.srcDur = 2; c.fill = true
            var q = Project(); q.main = [c]; let a = try await exporta(q, d, "tiembla-no.mp4"), t = Date(); c.estab = try await Estable.mide(c, dir: d) { _ in }
            let s = Date().timeIntervalSince(t); q.main = [c]; let b = try await exporta(q, d, "tiembla-si.mp4")
            return String(format: "medido en %.2f s, amplía %.3f · temblor antes %.2f, después %.2f milésimas del ancho", s, Estable.shared.zoom(c.estab!, d), a, b)
        }
        await test("fotogramas inventados") {
            // Tres intermedios de un kickflip real, para compararlos con los que grabó el iPhone a 240
            let (rd, o, _) = try await Media.reader(f("truco.mp4"), TR(0, 1), CGSize(width: 1920, height: 1080)); rd.startReading()
            var pb: [CVPixelBuffer] = []; while let s = o.copyNextSampleBuffer(), pb.count < 18 { if let b = CMSampleBufferGetImageBuffer(s) { pb.append(b) } }
            guard pb.count > 16 else { return "faltan fotogramas" }
            let t0 = Date(), fl = try Fluido(), t1 = Date(), a = try fl.foto(pb[14]), b = try fl.foto(pb[15])
            for k in [2, 4, 6] {
                var x: CVPixelBuffer?; CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true] as CFDictionary, &x)
                guard let x else { return "sin memoria" }
                try fl.entre(a, b, Double(k) / 8, x); if let c = Renderer.shared.cg(CIImage(cvPixelBuffer: x)) { try? UIImage(cgImage: c).jpegData(compressionQuality: 0.92)?.write(to: out.appendingPathComponent("inventado-\(112 + k).jpg")) }
            }
            for (n, q) in [(112, pb[14]), (120, pb[15])] { if let c = Renderer.shared.cg(CIImage(cvPixelBuffer: q)) { try? UIImage(cgImage: c).jpegData(compressionQuality: 0.92)?.write(to: out.appendingPathComponent("inventado-\(n).jpg")) } }
            return String(format: "cargar %.1f s, tres fotogramas en %.1f s, corte %@", t1.timeIntervalSince(t0), Date().timeIntervalSince(t1), "\(Fluido.corte(a, b))")
        }
        if mac {
        await test("cámara lenta") {
            var c = Clip(media: try await Media.add(f("truco.mp4"), to: d)); c.srcStart = 0.25; c.srcDur = 0.45; c.speed = 0.25; c.fill = true
            var q = Project(); q.main = [c]; q.canvas.ratio = "16:9"
            func exporta(_ n: String) async throws { let u = try await Exporter().run(q, dir: d, res: 720, fps: 30, quality: 1) { _ in }; try? FileManager.default.removeItem(at: out.appendingPathComponent(n)); try FileManager.default.moveItem(at: u, to: out.appendingPathComponent(n)) }
            try await exporta("lento-no.mp4")
            let t = Date(), x = try await Fluido.crea(c, dir: d, fps: 30) { _ in }, s = Date().timeIntervalSince(t); c.fluido = x; q.main = [c]
            try await exporta("lento-si.mp4"); try? FileManager.default.copyItem(at: d.appendingPathComponent(x.file), to: out.appendingPathComponent("fluido.mov"))
            var l = c; l.speed = 0.1; var g = c; g.srcDur = 1.5
            return String(format: "pasos %@, %.2f s desde %.2f, creado en %.1f s · corto: igual %@, más lento %@, más largo %@", x.pasos, x.dur, x.from, s, "\(c.fluidoCorto)", "\(l.fluidoCorto)", "\(g.fluidoCorto)")
        }
        }
        await test("rendimiento") { await rendimiento(p, d) }
        await test("reproducir") {
            guard let bl = await Builder.build(p, dir: d, size: p.canvasSize(short: 720), fps: 30, final: false) else { return "no" }
            let pl = await MainActor.run { () -> Player in let q = Player(); q.load(bl, at: 0); q.play(); return q }
            try await Task.sleep(nanoseconds: 3_000_000_000)
            return await MainActor.run { let t = pl.time; pl.close(); return String(format: "a los 3 s va por %.2f", t) }
        }
        if mac {
        let corto: Clip = { var c = p.main[2]; c.srcDur = 0.8; return c }()
        for mode in ["persona", "objeto"] { await test("silueta " + mode) { let r = try await Media.matte(corto, dir: d, mode: mode) { _ in }; try? FileManager.default.copyItem(at: d.appendingPathComponent(r.0), to: out.appendingPathComponent("silueta-\(mode).mov")); return r.0 } }
        await test("fotograma recortado") {
            var q = p; let r = try await Media.matte(corto, dir: d, mode: "persona") { _ in }
            for (i, s) in ["liso", "sombra", "no"].enumerated() { var c = corto; c.kfs = []; c.filter = nil; var k = CutUse(); k.matte = r.0; k.from = r.1; k.stroke = s; c.cut = k; q.main = [c]; q.overlays = []; q.texts = []; q.layers = []; q.canvas.color = RGBA(0.75, 0.2, 0.15)
                if let u = await EditorModel.still(q, dir: d, at: 0.4, short: 540) { try? u.jpegData(compressionQuality: 0.85)?.write(to: out.appendingPathComponent("fondo\(i).jpg")) }
                q = p
            }
            return "ok"
        }
        await test("elegir tocando") { let r = try await Media.matte(corto, dir: d, mode: "objeto", point: CGPoint(x: 0.5, y: 0.5)) { _ in }; return r.0 }
        }
        log("terminado"); if mac { try? Data().write(to: out.appendingPathComponent("fin")); exit(0) }
    }
}
#endif
