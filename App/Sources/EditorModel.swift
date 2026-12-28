import SwiftUI
import AVFoundation
import PhotosUI

enum Sel: Hashable { case main(String), overlay(String), text(String), audio(String), layer(String), trans(String)
    var id: String { switch self { case .main(let i), .overlay(let i), .text(let i), .audio(let i), .layer(let i), .trans(let i): return i } }
    var isClip: Bool { switch self { case .main, .overlay: return true; default: return false } }
}

enum Panel: String, Identifiable { var id: String { rawValue }
    case volume, speed, adjust, filters, effects, layerEffects, film, layerFilm, layerFilters, layerAdjust, anim, cutout, chroma, mask, blend, opacity, transition
    case marco, marcoTodo, looks, estab, sonidoVX
    case textEdit, captions, captionStyle, voice, voiceFX, audio, sfx, stickers, canvas, beats, kfEase, slip, tts, paste
}

@MainActor
final class EditorModel: ObservableObject {
    @Published private(set) var p: Project
    @Published var sel: Sel? { didSet { if sel != oldValue, !mudando, let q = panel, q != .captions { _ = q; panel = nil } } }
    @Published var panel: Panel? { didSet { if panel != oldValue { cierra(); if panel?.conBorrador ?? false { borrador = Borrador(p: p, sel: sel, undo: undoStack, redo: redoStack); redoStack = [] } } } }
    /// Cómo estaba todo al abrir el panel. Mientras exista, lo que se toca se ve pero no cuenta ni en el historial ni en lo guardado
    struct Borrador { let p: Project; let sel: Sel?; let undo: [Project]; let redo: [Project] }
    @Published private(set) var borrador: Borrador?
    @Published private(set) var enTodos = false     // «En todos» encendido: lo que se cambie va también a los demás clips
    private var antesTodos: Project?
    private var mudando = false                     // se cambia de elemento sin cerrar el panel
    @Published var papelera: Bool?                  // moviendo un clip: se ve la papelera; true con el dedo encima
    @Published var pps: CGFloat = 60
    @Published var busy: (text: String, k: Double)?
    @Published var toast: String?
    @Published var picking = false              // cuentagotas del croma
    @Published var tapSubject = false           // elegir sujeto tocando
    @Published var guides: (x: Bool, y: Bool) = (false, false)
    @Published var safeZones = false
    @Published var copiado: Clip?               // de dónde salen los ajustes que se van a pegar
    @Published private(set) var undoStack: [Project] = []
    @Published private(set) var redoStack: [Project] = []
    @Published var newTextFocus = false
    @Published var typing = false               // teclado abierto: se deja sitio al vídeo
    let player = Player()
    let dir: URL
    private var lastKey: String?, lastEdit = Date.distantPast
    private var structure = 0
    private var buildTask: Task<Void, Never>?, saveTask: Task<Void, Never>?, settleTask: Task<Void, Never>?
    var job: Task<Void, Never>?
    let haptic = UISelectionFeedbackGenerator()

    init(_ p: Project) { self.p = p; dir = Store.dir(p.id); structure = Self.key(p); rebuild(); rehaceSonido() }

    var time: Double { player.time }
    var previewShort: Double { 720 }

    // MARK: Edición con deshacer
    /// `key` agrupa los cambios seguidos del mismo control en un solo paso de deshacer
    func edit(_ key: String? = nil, _ f: (inout Project) -> Void) {
        var n = p; f(&n)
        guard n != p else { return }
        if key == nil || key != lastKey || Date().timeIntervalSince(lastEdit) > 1.5 { undoStack.append(p); if borrador == nil, undoStack.count > 80 { undoStack.removeFirst() }; redoStack = [] }
        lastKey = key; lastEdit = Date()
        set(anchored(from: p, to: n), wait: key != nil)
    }
    /// `wait`: viene de un control que se está moviendo; se monta cuando el dedo para, no en cada paso
    private func set(_ n: Project, wait: Bool = false) {
        p = n
        let k = Self.key(n)
        if k != structure { structure = k; rebuild(delay: wait ? 0.14 : 0) } else {
            player.refresh(n)
            settleTask?.cancel(); settleTask = Task { try? await Task.sleep(nanoseconds: 350_000_000); if !Task.isCancelled, !player.playing { player.settle() } }
        }
        save()
    }
    /// Lo que está colocado encima de un clip principal se mueve con él
    func anchored(from a: Project, to b: Project) -> Project {
        guard a.main != b.main, !a.main.isEmpty else { return b }
        let s0 = a.mainStarts(), s1 = b.mainStarts()
        var pos: [String: (Double, Clip)] = [:]; for (i, c) in b.main.enumerated() { pos[c.id] = (s1[i], c) }
        /// Dónde queda ahora lo que estaba en t: pegado al mismo momento del vídeo, aunque cambien la velocidad o el recorte
        func shift(_ t: Double, _ e: Double? = nil) -> Double {
            guard let i = s0.lastIndex(where: { $0 <= t + 1e-6 }), t < s0[i] + a.main[i].dur, let (n, c) = pos[a.main[i].id] else { return 0 }
            let o = a.main[i], x = e ?? t, l = x - s0[i]
            if c.media.kind != .video || c.media.file != o.media.file || (c.srcStart == o.srcStart && c.srcDur == o.srcDur && c.speed == o.speed && c.curve == o.curve) { return n - s0[i] }
            if l >= o.dur { return n + c.dur + (l - o.dur) - x }
            return n + SpeedMap.out(c, SpeedMap.source(o, l)) - x
        }
        var n = b
        let ov = Dictionary(a.overlays.map { ($0.id, $0.start) }, uniquingKeysWith: { x, _ in x }), tx = Dictionary(a.texts.map { ($0.id, $0.start) }, uniquingKeysWith: { x, _ in x }), la = Dictionary(a.layers.map { ($0.id, $0.start) }, uniquingKeysWith: { x, _ in x })
        for i in n.overlays.indices where ov[n.overlays[i].id] == n.overlays[i].start { n.overlays[i].start = max(0, n.overlays[i].start + shift(n.overlays[i].start)) }
        for i in n.texts.indices where tx[n.texts[i].id] == n.texts[i].start { n.texts[i].start = max(0, n.texts[i].start + shift(n.texts[i].start)) }
        // Los subtítulos además se estiran o encogen con la voz, y desaparecen si se corta su trozo
        var fuera: Set<String> = []
        for o in a.texts where o.caption {
            guard let i = n.texts.firstIndex(where: { $0.id == o.id }), n.texts[i].text == o.text else { continue }
            let s = o.start + shift(o.start), e = o.start + o.dur + shift(o.start, o.start + o.dur), k = (e - s) / max(0.01, o.dur)
            guard abs(k - 1) > 0.001, abs(n.texts[i].start - max(0, s)) < 0.001 else { continue }
            if e - s < 0.08 { fuera.insert(o.id); continue }
            n.texts[i].dur = e - s; n.texts[i].words = o.words.map { WordT(s: $0.s, t: $0.t * k, d: $0.d * k) }
        }
        if !fuera.isEmpty { n.texts.removeAll { fuera.contains($0.id) } }
        let subs = n.texts.indices.filter { n.texts[$0].caption }.sorted { n.texts[$0].start < n.texts[$1].start }
        for (i, k) in zip(subs, subs.dropFirst()) where n.texts[i].start + n.texts[i].dur > n.texts[k].start { n.texts[i].dur = max(0.08, n.texts[k].start - n.texts[i].start) }     // nunca dos a la vez
        for i in n.layers.indices where la[n.layers[i].id] == n.layers[i].start { n.layers[i].start = max(0, n.layers[i].start + shift(n.layers[i].start)) }
        Self.fixLanes(&n)
        return n
    }
    var puedeDeshacer: Bool { undoStack.count > (borrador?.undo.count ?? 0) }
    func undo() { guard puedeDeshacer, let q = undoStack.popLast() else { return }; enTodos = false; antesTodos = nil; redoStack.append(p); lastKey = nil; set(q); checkSel() }
    func redo() { guard let q = redoStack.popLast() else { return }; enTodos = false; antesTodos = nil; undoStack.append(p); lastKey = nil; set(q); checkSel() }

    // MARK: Paneles con confirmación
    /// Al cerrar un panel lo que se haya hecho dentro queda como un solo paso
    private func cierra() {
        enTodos = false; antesTodos = nil; picking = false; tapSubject = false
        guard let b = borrador else { return }
        borrador = nil; lastKey = nil
        if p == b.p { undoStack = b.undo; redoStack = b.redo } else { undoStack = Array((b.undo + [b.p]).suffix(80)); redoStack = []; save() }
    }
    func confirma() {
        let n = enTodos ? p.main.count : 0
        panel = nil
        if n > 1 { toast = "Puesto en los \(n) clips" }
    }
    /// La equis: todo vuelve a como estaba al abrir el panel
    func descarta() {
        guard let b = borrador else { panel = nil; return }
        job?.cancel(); borrador = nil; undoStack = b.undo; redoStack = b.redo; lastKey = nil
        if p != b.p { set(b.p) }
        sel = b.sel; panel = nil
    }
    /// Tocar fuera no pierde ni aplica nada a medias
    func aMedias() -> Bool { guard borrador != nil else { return false }; toast = "Acepta con ✓ o descarta con ✕"; haptic.selectionChanged(); return true }
    /// Enciende «En todos» con lo que haya que repartir, o lo apaga y los demás clips vuelven a lo suyo
    func todos(_ f: ((inout Project) -> Void)?) {
        haptic.selectionChanged()
        if let f { antesTodos = p; enTodos = true; edit(nil, f); return }
        enTodos = false
        guard let a = antesTodos else { return }
        antesTodos = nil; let d = Dictionary(a.main.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x }), yo = sel?.id
        edit { q in for i in q.main.indices where q.main[i].id != yo { if let o = d[q.main[i].id] { q.main[i] = o } } }
    }
    /// Con «En todos» encendido cada cambio pasa a los demás, dentro del mismo paso de deshacer
    func reparte(_ f: (inout Project) -> Void) {
        guard enTodos else { return }
        var n = p; f(&n); guard n != p else { return }
        set(anchored(from: p, to: n), wait: true)
    }
    private func checkSel() { if let s = sel, !exists(s) { sel = nil } }
    private func exists(_ s: Sel) -> Bool {
        switch s {
        case .main(let i), .trans(let i): return p.main.contains { $0.id == i }
        case .overlay(let i): return p.overlays.contains { $0.id == i }
        case .text(let i): return p.texts.contains { $0.id == i }
        case .audio(let i): return p.audios.contains { $0.id == i }
        case .layer(let i): return p.layers.contains { $0.id == i }
        }
    }
    private static func key(_ p: Project) -> Int {
        var h = Hasher()
        func c(_ c: Clip) {
            h.combine(c.id); h.combine(c.media.file); h.combine(c.srcStart); h.combine(c.srcDur); h.combine(c.start); h.combine(c.lane); h.combine(c.speed); h.combine(c.curve); h.combine(c.keepPitch)
            h.combine(c.volume); h.combine(c.fadeIn); h.combine(c.fadeOut); h.combine(c.audioFile); h.combine(c.cut?.matte); h.combine(c.fluido); h.combine(c.trans?.dur); h.combine(c.kfs.map(\.volume)); if c.kfs.contains(where: { $0.volume != 1 }) { h.combine(c.kfs.map(\.t)) }
        }
        p.main.forEach(c); h.combine(0); p.overlays.forEach(c); h.combine(p.audios); h.combine(p.canvas.ratio); h.combine(p.fps); h.combine(p.muteMain); h.combine(p.duration)
        return h.finalize()
    }
    private(set) var building = false
    private var after: (() -> Void)?
    func rebuild(delay: Double = 0) {
        buildTask?.cancel(); building = true
        buildTask = Task {
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1e9)); if Task.isCancelled { return } }
            let q = p
            let b = await Builder.build(q, dir: dir, size: q.canvasSize(short: previewShort), fps: min(30, q.fps), final: false)
            if Task.isCancelled { return }
            building = false
            // Se vuelve al sitio donde esté el cabezal ahora, no a donde estaba al empezar a montar
            if let b { b.box.plan = b.box.plan.with(p); player.load(b, at: player.time) } else { player.unload() }
            let f = after; after = nil; f?()
        }
    }
    /// Enseña un trozo en cuanto el montaje esté listo
    func show(_ f: @escaping () -> (Double, Double)?) {
        let go = { [self] in if let r = f() { player.play(from: r.0, to: r.1) } }
        if building { after = go } else { go() }
    }
    func save(now: Bool = false) {
        saveTask?.cancel()
        if now { Store.shared.save(borrador?.p ?? p); return }
        saveTask = Task { try? await Task.sleep(nanoseconds: 800_000_000); if !Task.isCancelled { Store.shared.save(borrador?.p ?? p) } }
    }
    func close() {
        if borrador != nil { descarta() }
        player.pause(); job?.cancel(); saveTask?.cancel(); buildTask?.cancel()
        if p.duration < 0.05, undoStack.isEmpty, !Store.shared.projects.contains(where: { $0.id == p.id }) { try? FileManager.default.removeItem(at: dir); player.close(); return }
        save(now: true); Store.shared.clean(p); makeCover(); player.close()
    }
    func makeCover() {
        let q = p, d = dir
        Task.detached {
            guard let i = await Self.still(q, dir: d, at: min(0.5, q.duration / 2), short: 360) else { return }
            await MainActor.run { Store.shared.setCover(q, i) }
        }
    }
    /// Un fotograma acabado, a la resolución que se pida
    nonisolated static func still(_ p: Project, dir: URL, at t: Double, short: Double) async -> UIImage? {
        guard let b = await Builder.build(p, dir: dir, size: p.canvasSize(short: short), fps: 30, final: true) else { return nil }
        let g = AVAssetImageGenerator(asset: b.comp); g.videoComposition = b.video; g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
        guard let r = try? await g.image(at: T(min(t, max(0, p.duration - 0.04)))) else { return nil }
        return UIImage(cgImage: r.image)
    }

    // MARK: Selección
    var mainIndex: Int? { if case .main(let i)? = sel { return p.main.firstIndex { $0.id == i } }; return nil }
    var clip: Clip? {
        switch sel { case .main(let i)?, .trans(let i)?: return p.main.first { $0.id == i }; case .overlay(let i)?: return p.overlays.first { $0.id == i }; default: return nil }
    }
    var text: TextItem? { if case .text(let i)? = sel { return p.texts.first { $0.id == i } }; return nil }
    var audio: AudioItem? { if case .audio(let i)? = sel { return p.audios.first { $0.id == i } }; return nil }
    var layerFX: LayerFX? { if case .layer(let i)? = sel { return p.layers.first { $0.id == i } }; return nil }
    func range(_ s: Sel) -> (Double, Double)? {
        switch s {
        case .main(let i), .trans(let i): guard let k = p.main.firstIndex(where: { $0.id == i }) else { return nil }; return (p.mainStarts()[k], p.main[k].dur)
        case .overlay(let i): return p.overlays.first { $0.id == i }.map { ($0.start, $0.dur) }
        case .text(let i): return p.texts.first { $0.id == i }.map { ($0.start, $0.dur) }
        case .audio(let i): return p.audios.first { $0.id == i }.map { ($0.start, $0.dur) }
        case .layer(let i): return p.layers.first { $0.id == i }.map { ($0.start, $0.dur) }
        }
    }
    var selRange: (Double, Double)? { sel.flatMap(range) }
    var localT: Double { guard let r = selRange else { return 0 }; return min(r.1, max(0, time - r.0)) }

    func editClip(_ key: String? = nil, _ f: (inout Clip) -> Void) {
        let k = key.map { $0 + (sel?.id ?? "") }
        edit(k) { q in
            switch sel {
            case .main(let i)?, .trans(let i)?: if let k = q.main.firstIndex(where: { $0.id == i }) { f(&q.main[k]) }
            case .overlay(let i)?: if let k = q.overlays.firstIndex(where: { $0.id == i }) { f(&q.overlays[k]) }
            default: break
            }
        }
    }
    func editText(_ key: String? = nil, _ f: (inout TextItem) -> Void) {
        guard case .text(let i)? = sel else { return }
        edit(key.map { $0 + i }) { q in if let k = q.texts.firstIndex(where: { $0.id == i }) { f(&q.texts[k]) } }
    }
    /// Estilo del texto elegido; en subtítulos se cambia el de todos a la vez
    func editStyle(_ key: String? = nil, _ f: (inout TextStyle) -> Void) {
        guard let x = text else { return }
        if x.caption { edit(key.map { $0 + "cap" }) { q in for i in q.texts.indices where q.texts[i].caption { f(&q.texts[i].style) } } } else { editText(key) { f(&$0.style) } }
    }
    func setText(_ s: String) {
        editText("texto") { x in
            x.text = s
            guard x.caption, !x.words.isEmpty else { return }
            let w = s.split(whereSeparator: \.isWhitespace).map(String.init)
            if w.count == x.words.count { for i in w.indices { x.words[i].s = w[i] } } else if !w.isEmpty {
                let d = x.dur / Double(w.count); x.words = w.enumerated().map { WordT(s: $1, t: Double($0) * d, d: d) }
            } else { x.words = [] }
        }
    }
    func editAudio(_ key: String? = nil, _ f: (inout AudioItem) -> Void) {
        guard case .audio(let i)? = sel else { return }
        edit(key.map { $0 + i }) { q in if let k = q.audios.firstIndex(where: { $0.id == i }) { f(&q.audios[k]) } }
    }
    func editLayer(_ key: String? = nil, _ f: (inout LayerFX) -> Void) {
        guard case .layer(let i)? = sel else { return }
        edit(key.map { $0 + i }) { q in if let k = q.layers.firstIndex(where: { $0.id == i }) { f(&q.layers[k]) } }
    }

    // MARK: Posición y fotogramas clave
    var xf: Xform? {
        if let c = clip { return c.kfs.isEmpty ? c.xf : kfValue(c.kfs, base: c.xf, at: localT) }
        if let x = text { return x.kfs.isEmpty ? x.xf : kfValue(x.kfs, base: x.xf, at: localT) }
        return nil
    }
    private func put(_ k: inout [Keyframe], _ t: Double, _ v: Xform, _ vol: Double) {
        if let i = k.firstIndex(where: { abs($0.t - t) < 0.04 }) { k[i].v = v; k[i].volume = vol } else { k.append(Keyframe(t: t, v: v, volume: vol)); k.sort { $0.t < $1.t } }
    }
    func setXf(_ v: Xform, key: String = "xf") {
        let t = localT
        if clip != nil { editClip(key) { c in if c.kfs.isEmpty { c.xf = v } else { self.put(&c.kfs, t, v, kfVolume(c.kfs, base: c.volume, at: t)) } } }
        else if let x = text, x.caption, x.kfs.isEmpty { edit(key + "cap") { q in for i in q.texts.indices where q.texts[i].caption && q.texts[i].kfs.isEmpty { q.texts[i].xf = v } } }
        else if text != nil { editText(key) { c in if c.kfs.isEmpty { c.xf = v } else { self.put(&c.kfs, t, v, 1) } } }
    }
    func setVolume(_ v: Double) {
        let t = localT
        if clip != nil { editClip("vol") { c in if c.kfs.isEmpty { c.volume = v } else { let x = kfValue(c.kfs, base: c.xf, at: t); self.put(&c.kfs, t, x, v) } } } else { editAudio("vol") { $0.volume = v } }
    }
    var volumeNow: Double { if let c = clip { return kfVolume(c.kfs, base: c.volume, at: localT) }; return audio?.volume ?? 1 }
    var kfs: [Keyframe] { clip?.kfs ?? text?.kfs ?? [] }
    var kfHere: Int? { let t = localT; return kfs.firstIndex { abs($0.t - t) < 0.04 } }
    var canKf: Bool { (sel?.isClip ?? false) || text != nil }
    func toggleKf() {
        guard canKf, let v = xf else { return }
        let t = localT, h = kfHere; haptic.selectionChanged()
        if clip != nil { editClip { c in
            if let h { c.kfs.remove(at: h); if c.kfs.isEmpty { c.xf = v } } else { self.put(&c.kfs, t, v, c.kfs.isEmpty ? c.volume : kfVolume(c.kfs, base: c.volume, at: t)) } }
        } else { editText { c in if let h { c.kfs.remove(at: h); if c.kfs.isEmpty { c.xf = v } } else { self.put(&c.kfs, t, v, 1) } } }
    }

    // MARK: Pistas
    static func freeLane(_ used: [(Int, Double, Double)], _ s: Double, _ d: Double) -> Int {
        var l = 0
        while used.contains(where: { $0.0 == l && s < $0.1 + $0.2 - 1e-3 && s + d > $0.1 + 1e-3 }) { l += 1 }
        return l
    }
    /// Evita que dos cosas de la misma pista se pisen y quita pistas vacías
    static func fixLanes(_ q: inout Project) {
        func go<X>(_ a: inout [X], _ g: (X) -> (Int, Double, Double), _ s: (inout X, Int) -> Void) {
            let order = a.indices.sorted { g(a[$0]).0 != g(a[$1]).0 ? g(a[$0]).0 < g(a[$1]).0 : g(a[$0]).1 < g(a[$1]).1 }
            var put: [(Int, Double, Double)] = []
            for i in order {
                let x = g(a[i]); var l = max(0, x.0)
                while put.contains(where: { $0.0 == l && x.1 < $0.1 + $0.2 - 1e-3 && x.1 + x.2 > $0.1 + 1e-3 }) { l += 1 }
                put.append((l, x.1, x.2)); s(&a[i], l)
            }
            let used = Array(Set(put.map(\.0))).sorted()
            for i in a.indices { s(&a[i], used.firstIndex(of: g(a[i]).0) ?? 0) }
        }
        go(&q.overlays, { ($0.lane, $0.start, $0.dur) }, { $0.lane = $1 })
        go(&q.texts, { ($0.lane, $0.start, $0.dur) }, { $0.lane = $1 })
        go(&q.audios, { ($0.lane, $0.start, $0.dur) }, { $0.lane = $1 })
        go(&q.layers, { ($0.lane, $0.start, $0.dur) }, { $0.lane = $1 })
    }

    // MARK: Añadir
    func run(_ text: String, _ f: @escaping (@escaping (Double) -> Void) async throws -> Void) {
        player.pause(); busy = (text, 0)
        job?.cancel()
        job = Task {
            do { try await f { k in Task { @MainActor in if self.busy != nil { self.busy?.k = k } } } }
            catch is CancellationError {} catch { toast = error.localizedDescription }
            busy = nil
        }
    }
    func clipFrom(_ m: MediaRef) -> Clip { var c = Clip(media: m); c.srcDur = m.kind == .photo ? 3 : m.duration; return c }

    func addMain(_ refs: [MediaRef], at i: Int? = nil) {
        let c = refs.filter { $0.kind != .audio }.map(clipFrom)
        guard !c.isEmpty else { return }
        var at = i ?? p.main.count
        if i == nil, !p.main.isEmpty {   // en el corte más cercano al cursor
            let s = p.mainStarts(); at = p.main.count
            for k in p.main.indices where time < s[k] + p.main[k].dur / 2 { at = k; break }
            if time >= p.mainDuration - 0.1 { at = p.main.count }
        }
        let first = p.main.isEmpty
        edit { q in
            if first, let m = c.first, q.overlays.isEmpty, q.texts.isEmpty { if m.aspect > 1.2 { q.canvas.ratio = "16:9" } }
            q.main.insert(contentsOf: c, at: min(at, q.main.count))
        }
        sel = nil
    }
    func addOverlay(_ refs: [MediaRef], scale: Double = 0.6, sticker: Bool = false) {
        var last: String?
        edit { q in
            for m in refs where m.kind != .audio {
                var c = clipFrom(m); c.start = min(time, max(0, p.duration - 0.1)); c.xf.scale = scale; c.sticker = sticker
                if !q.main.isEmpty { c.srcDur = min(c.srcDur, max(0.5, max(q.mainDuration - c.start, 1))) }
                c.lane = Self.freeLane(q.overlays.map { ($0.lane, $0.start, $0.dur) }, c.start, c.dur)
                q.overlays.append(c); last = c.id
            }
        }
        if let last { sel = .overlay(last) }
    }
    func importURLs(_ urls: [URL], overlay: Bool, replace: Bool = false) {
        run("Importando…") { [self] pr in
            var r: [MediaRef] = []
            for (i, u) in urls.enumerated() { r.append(try await Media.add(u, to: dir)); pr(Double(i + 1) / Double(urls.count)); if u.path.hasPrefix(FileManager.default.temporaryDirectory.path) { try? FileManager.default.removeItem(at: u) } }
            try Task.checkCancellation()
            if replace, let m = r.first, let c = clip { let d = c.dur
                editClip { c in
                    c.media = m; c.srcStart = 0; c.reversedFrom = nil; c.cut = nil; c.fluido = nil; c.estab = nil; c.audioFile = nil; c.voiceFX = nil; c.enhance = false; c.vxSon = nil; c.curve = nil
                    c.srcDur = m.kind == .photo ? d : min(m.duration, d * c.speed)
                }
            } else if overlay { addOverlay(r) } else { addMain(r) }
        }
    }
    func addAudio(file: String, name: String, kind: String, dur: Double, at t: Double? = nil) {
        var a = AudioItem(file: file, name: name); a.kind = kind; a.start = t ?? min(time, max(0, p.duration - 0.05)); a.fileDur = dur; a.srcDur = dur
        if kind == "musica", t == nil, a.start > p.duration - 0.6 { a.start = 0 }       // con la línea al final, la canción va desde el principio
        if kind == "musica", !p.main.isEmpty { a.srcDur = min(dur, max(0.5, p.duration - a.start)) }
        edit { q in a.lane = Self.freeLane(q.audios.map { ($0.lane, $0.start, $0.dur) }, a.start, a.dur); q.audios.append(a) }
        sel = .audio(a.id)
    }
    func importAudio(_ u: URL) {
        run("Añadiendo audio…") { [self] _ in
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() }; if u.path.hasPrefix(FileManager.default.temporaryDirectory.path) { try? FileManager.default.removeItem(at: u) } }
            guard let i = try? await Media.info(u), i.hasAudio, i.duration.isFinite, i.duration > 0.02 else { throw Fail("El iPhone no puede leer el sonido de «\(u.lastPathComponent)». Prueba con MP3, M4A o WAV.") }
            if i.kind == .video { let r = try await Media.extractAudio(u, dir: dir); addAudio(file: r.0, name: u.deletingPathExtension().lastPathComponent, kind: "musica", dur: r.1) }
            else {
                let n = "aud-" + newID() + "." + u.pathExtension.lowercased(); try FileManager.default.copyItem(at: u, to: dir.appendingPathComponent(n))
                addAudio(file: n, name: u.deletingPathExtension().lastPathComponent, kind: "musica", dur: i.duration)
            }
        }
    }
    func addSFX(_ id: String, _ name: String) {
        guard let u = Bundle.main.url(forResource: "sfx_" + id, withExtension: "m4a") else { return }
        run("Añadiendo…") { [self] _ in
            let n = "sfx_\(id).m4a", to = dir.appendingPathComponent(n)
            if !FileManager.default.fileExists(atPath: to.path) { try FileManager.default.copyItem(at: u, to: to) }
            addAudio(file: n, name: name, kind: "efecto", dur: try await Media.info(to).duration)
        }
    }
    func addText(_ s: TextStyle = TextStyle(), text: String = "Tu texto") {
        var x = TextItem(); x.text = text; x.style = s; x.start = min(time, max(0, p.duration - 0.1))
        edit { q in x.lane = Self.freeLane(q.texts.map { ($0.lane, $0.start, $0.dur) }, x.start, x.dur); q.texts.append(x) }
        sel = .text(x.id); newTextFocus = true; panel = .textEdit
    }
    func addLayer(_ l: LayerFX) {
        var l = l; l.start = min(time, max(0, p.duration - 0.2)); l.dur = max(0.3, min(3, p.duration - l.start))
        // Se quitó con «Ninguno» y se elige otra sin salir del panel: vuelve a su sitio
        if case .layer(let i)? = borrador?.sel, let o = borrador?.p.layers.first(where: { $0.id == i }), !p.layers.contains(where: { $0.id == i }) { l.id = i; l.start = o.start; l.dur = o.dur }
        edit { q in l.lane = Self.freeLane(q.layers.map { ($0.lane, $0.start, $0.dur) }, l.start, l.dur); q.layers.append(l) }
        mudando = true; sel = .layer(l.id); mudando = false
    }
    /// «Ninguno» en una capa: la quita sin cerrar el panel
    func quitaCapa() {
        guard case .layer(let i)? = sel else { return }
        edit { q in q.layers.removeAll { $0.id == i }; Self.fixLanes(&q) }
        mudando = true; sel = nil; mudando = false
    }

    // MARK: Ajustes automáticos
    var ajustes: [String: Double] { clip?.adjust ?? layerFX?.adjust ?? [:] }
    /// Cambia varios controles a la vez en un solo paso de deshacer; a cero se quita
    func ajusta(_ v: [String: Double], _ key: String?) {
        func f(_ a: inout [String: Double]) { for (k, x) in v { a[k] = x == 0 ? nil : x } }
        if clip != nil { editClip(key) { f(&$0.adjust) } } else { editLayer(key) { f(&$0.adjust) } }
    }
    /// Mira el fotograma que hay en pantalla, sin los ajustes puestos, y propone luz o blancos
    func auto(blancos: Bool) {
        guard let base = player.built?.box.plan else { return }
        let (src, _) = PreviewHub.shared.get(); var img: CIImage?
        if let c = clip { if let r = selRange, time >= r.0 - 0.02, time <= r.0 + r.1 + 0.02 { img = Renderer.shared.clipSource(c, base) { src[$0] } } }
        else if let l = layerFX { var q = p; q.layers.removeAll { $0.id == l.id }; q.texts = []; img = Renderer.shared.frame(base.with(q), at: time) { src[$0] } }
        guard let img, img.extent.width > 1 else { toast = "Coloca la línea sobre el clip"; return }
        let W = 96, H = 96, s = img.transformed(by: .init(translationX: -img.extent.minX, y: -img.extent.minY)).transformed(by: .init(scaleX: 192 / img.extent.width, y: 192 / img.extent.height), highQualityDownsample: true).insertingIntermediate().transformed(by: .init(scaleX: 0.5, y: 0.5))
        var px = [UInt8](repeating: 0, count: W * H * 4)
        Renderer.shared.ctx.render(s, toBitmap: &px, rowBytes: W * 4, bounds: CGRect(x: 0, y: 0, width: W, height: H), format: .RGBA8, colorSpace: nil)
        haptic.selectionChanged()
        ajusta(blancos ? Self.blancos(px) : Self.luz(px), nil)
    }
    nonisolated static func luz(_ px: [UInt8]) -> [String: Double] {
        var l: [Double] = []; l.reserveCapacity(px.count / 4)
        for i in stride(from: 0, to: px.count - 3, by: 4) where px[i + 3] > 128 { l.append((0.299 * Double(px[i]) + 0.587 * Double(px[i + 1]) + 0.114 * Double(px[i + 2])) / 255) }
        guard l.count > 50 else { return [:] }
        l.sort(); func q(_ k: Double) -> Double { l[min(l.count - 1, Int(Double(l.count) * k))] }
        func lim(_ v: Double, _ a: Double, _ b: Double) -> Double { (min(b, max(a, v)) * 100).rounded() / 100 }
        // A medio camino del brillo ideal: una noche tiene que seguir siendo noche
        let med = max(0.03, q(0.5)), alto = max(0.1, q(0.985))
        let ev = min(log2(0.46 / med) * 0.45, max(0, log2(0.98 / alto)) + 0.35), ex = lim(ev / 1.6, -0.08, 0.4), g = pow(2, ex * 1.6)
        let claros = Double(l.filter { $0 * g > 0.88 }.count) / Double(l.count), oscuros = Double(l.filter { $0 * g < 0.16 }.count) / Double(l.count)
        return ["expo": ex, "blancos": lim((0.96 - alto * g) / 0.22 * 0.7, -0.4, 0.5), "negros": lim((0.03 - q(0.01) * g) / 0.2 * 0.8, -0.6, 0),
                "luces": lim(-claros * 1.6, -0.5, 0), "sombras": lim(oscuros * 0.7 - 0.08, 0, 0.35), "contraste": lim((0.24 - (q(0.84) - q(0.16)) * g / 2) * 0.8 + max(0, q(0.01) * g - 0.1) * 1.2, 0, 0.35), "viveza": 0.12]
    }
    nonisolated static func blancos(_ px: [UInt8]) -> [String: Double] {
        // Lo casi gris de la imagen es lo que debería quedar neutro
        var s = [0.0, 0.0, 0.0], n = 0.0
        for i in stride(from: 0, to: px.count - 3, by: 4) where px[i + 3] > 128 {
            let c = [Double(px[i]) / 255, Double(px[i + 1]) / 255, Double(px[i + 2]) / 255], mx = max(c[0], c[1], c[2]), mn = min(c[0], c[1], c[2])
            guard mx > 0.18, mx < 0.97 else { continue }
            let w = pow(max(0, 1 - (mx - mn) / mx / 0.55), 2); for k in 0..<3 { s[k] += c[k] * w }; n += w
        }
        guard n > 20 else { return ["temp": 0, "tinte": 0] }
        let r = s[0] / n, g = s[1] / n, b = s[2] / n
        func lim(_ v: Double) -> Double { (min(0.6, max(-0.6, v * 0.8)) * 100).rounded() / 100 }
        return ["temp": lim((b - r) / 0.26), "tinte": lim((g - (r + b) / 2) / 0.13)]
    }

    // MARK: Pasar ajustes de un clip a otro
    enum Grupo: String, CaseIterable {
        case color = "Color", filtro = "Filtro", pelicula = "Película", efectos = "Efectos", marco = "Marco", encuadre = "Tamaño y sitio", animacion = "Animación", velocidad = "Velocidad", volumen = "Volumen"
        func tiene(_ c: Clip) -> Bool {
            switch self {
            case .color: return !c.adjust.isEmpty
            case .filtro: return c.filter != nil
            case .pelicula: return c.fx.contains { Catalog.analog($0) }
            case .efectos: return c.fx.contains { !Catalog.analog($0) }
            case .marco: return c.marco != nil
            case .encuadre: return c.xf != Xform() || c.fill || c.blend != "normal"
            case .animacion: return c.animIn != nil || c.animOut != nil || c.animLoop != nil
            case .velocidad: return c.curve != nil || abs(c.speed - 1) > 0.001
            case .volumen: return c.volume != 1 || c.fadeIn > 0 || c.fadeOut > 0
            }
        }
        func pasa(_ s: Clip, _ c: inout Clip) {
            switch self {
            case .color: c.adjust = s.adjust
            case .filtro: c.filter = s.filter
            case .pelicula: let vx = EditorModel.llevaVX(c); c.fx = c.fx.filter { !Catalog.analog($0) } + s.fx.filter { Catalog.analog($0) }; EditorModel.sinSonido(&c, antes: vx)
            case .efectos: c.fx = s.fx.filter { !Catalog.analog($0) } + c.fx.filter { Catalog.analog($0) }
            case .marco: c.marco = s.marco
            case .encuadre: c.fill = s.fill; c.blend = s.blend; if c.kfs.isEmpty { c.xf = s.xf }
            case .animacion: c.animIn = s.animIn; c.animOut = s.animOut; c.animLoop = s.animLoop
            case .velocidad: if c.media.kind == .video, s.media.kind == .video { c.speed = s.speed; c.curve = s.curve; c.curveName = s.curveName; c.keepPitch = s.keepPitch }
            case .volumen: c.fadeIn = s.fadeIn; c.fadeOut = s.fadeOut; if c.kfs.isEmpty { c.volume = s.volume }
            }
        }
    }
    func paste(_ g: Set<Grupo>, all: Bool) {
        guard let s = copiado, !g.isEmpty else { return }
        haptic.selectionChanged()
        let one = sel?.id
        edit { q in
            for i in q.main.indices where q.main[i].id != s.id && (all || q.main[i].id == one) { for x in Grupo.allCases where g.contains(x) { x.pasa(s, &q.main[i]) } }
            if !all { for i in q.overlays.indices where q.overlays[i].id == one && one != s.id { for x in Grupo.allCases where g.contains(x) { x.pasa(s, &q.overlays[i]) } } }
        }
        toast = all ? "Ajustes puestos en todos los clips" : "Ajustes puestos"
        if g.contains(.pelicula), let v = s.vxSon { sonidoVX(v, todos: all) }
    }

    // MARK: Herramientas de clip
    func cutClip(_ c: Clip, at t: Double) -> (Clip, Clip)? {
        guard t > 0.05, t < c.dur - 0.05 else { return nil }
        var a = c, b = c; b.id = newID()
        if c.media.kind == .photo { a.srcDur = t; b.srcDur = c.srcDur - t } else {
            let s = SpeedMap.source(c, t), k = (s - c.srcStart) / c.srcDur
            a.srcDur = s - c.srcStart; b.srcStart = s; b.srcDur = c.srcStart + c.srcDur - s
            if let cv = c.curve {
                a.curve = SpeedMap.crop(cv, 0, k); b.curve = SpeedMap.crop(cv, k, 1)
            }
        }
        if !c.kfs.isEmpty {
            let m = Keyframe(t: t, v: kfValue(c.kfs, base: c.xf, at: t), volume: kfVolume(c.kfs, base: c.volume, at: t))
            a.kfs = c.kfs.filter { $0.t < t - 0.02 } + [m]
            var m0 = m; m0.t = 0; b.kfs = [m0] + c.kfs.filter { $0.t > t + 0.02 }.map { var k = $0; k.t -= t; return k }
        }
        a.trans = nil; a.animOut = nil; a.fadeOut = 0; b.animIn = nil; b.fadeIn = 0; b.start = c.start + t
        return (a, b)
    }
    func split() {
        haptic.selectionChanged()
        let t = time
        var target = sel
        if target == nil || { if case .trans? = target { return true }; return false }() {
            let s = p.mainStarts(); if let i = p.main.indices.last(where: { s[$0] < t }) { target = .main(p.main[i].id) }
        }
        guard let target, let r = range(target), t > r.0 + 0.05, t < r.0 + r.1 - 0.05 else { toast = "Coloca la línea sobre el clip"; return }
        let l = t - r.0
        edit { q in
            switch target {
            case .main(let i): if let k = q.main.firstIndex(where: { $0.id == i }), let (a, b) = cutClip(q.main[k], at: l) { q.main.replaceSubrange(k...k, with: [a, b]) }
            case .overlay(let i): if let k = q.overlays.firstIndex(where: { $0.id == i }), let (a, b) = cutClip(q.overlays[k], at: l) { q.overlays.replaceSubrange(k...k, with: [a, b]) }
            case .text(let i): if let k = q.texts.firstIndex(where: { $0.id == i }) {
                var a = q.texts[k], b = a; b.id = newID(); b.start = t; b.dur = a.dur - l; a.dur = l; a.animOut = nil; b.animIn = nil
                b.kfs = b.kfs.filter { $0.t >= l }.map { var k = $0; k.t -= l; return k }
                if a.caption, !a.words.isEmpty { b.words = a.words.filter { $0.t >= l }.map { WordT(s: $0.s, t: $0.t - l, d: $0.d) }; a.words = a.words.filter { $0.t < l }; if !a.words.isEmpty && !b.words.isEmpty { a.text = a.words.map(\.s).joined(separator: " "); b.text = b.words.map(\.s).joined(separator: " ") } }
                q.texts.replaceSubrange(k...k, with: [a, b]) }
            case .audio(let i): if let k = q.audios.firstIndex(where: { $0.id == i }) {
                var a = q.audios[k], b = a; b.id = newID(); b.start = t; b.srcStart = a.srcStart + l * a.speed; b.srcDur = a.srcDur - l * a.speed; a.srcDur = l * a.speed; a.fadeOut = 0; b.fadeIn = 0
                q.audios.replaceSubrange(k...k, with: [a, b]) }
            case .layer(let i): if let k = q.layers.firstIndex(where: { $0.id == i }) { var a = q.layers[k], b = a; b.id = newID(); b.start = t; b.dur = a.dur - l; a.dur = l; q.layers.replaceSubrange(k...k, with: [a, b]) }
            case .trans: break
            }
        }
    }
    func delete() {
        guard let s = sel else { return }
        haptic.selectionChanged()
        edit { q in
            switch s {
            case .main(let i): q.main.removeAll { $0.id == i }
            case .overlay(let i): q.overlays.removeAll { $0.id == i }
            case .text(let i): q.texts.removeAll { $0.id == i }
            case .audio(let i): q.audios.removeAll { $0.id == i }
            case .layer(let i): q.layers.removeAll { $0.id == i }
            case .trans(let i): if let k = q.main.firstIndex(where: { $0.id == i }) { q.main[k].trans = nil }
            }
            Self.fixLanes(&q)
        }
        sel = nil
    }
    func duplicate() {
        guard let s = sel else { return }
        var n: Sel?
        edit { q in
            switch s {
            case .main(let i): if let k = q.main.firstIndex(where: { $0.id == i }) { var c = q.main[k]; c.id = newID(); q.main.insert(c, at: k + 1); n = .main(c.id) }
            case .overlay(let i): if let k = q.overlays.firstIndex(where: { $0.id == i }) { var c = q.overlays[k]; c.id = newID(); c.lane = Self.freeLane(q.overlays.map { ($0.lane, $0.start, $0.dur) }, c.start, c.dur); if c.kfs.isEmpty { c.xf.x += 0.05; c.xf.y += 0.04 }; q.overlays.append(c); n = .overlay(c.id) }
            case .text(let i): if let k = q.texts.firstIndex(where: { $0.id == i }) { var c = q.texts[k]; c.id = newID(); c.lane = Self.freeLane(q.texts.map { ($0.lane, $0.start, $0.dur) }, c.start, c.dur); if c.kfs.isEmpty { c.xf.y += 0.06 }; q.texts.append(c); n = .text(c.id) }
            case .audio(let i): if let k = q.audios.firstIndex(where: { $0.id == i }) { var c = q.audios[k]; c.id = newID(); c.start += c.dur; c.lane = Self.freeLane(q.audios.map { ($0.lane, $0.start, $0.dur) }, c.start, c.dur); q.audios.append(c); n = .audio(c.id) }
            case .layer(let i): if let k = q.layers.firstIndex(where: { $0.id == i }) { var c = q.layers[k]; c.id = newID(); c.start += c.dur; c.lane = Self.freeLane(q.layers.map { ($0.lane, $0.start, $0.dur) }, c.start, c.dur); q.layers.append(c); n = .layer(c.id) }
            case .trans: break
            }
        }
        if let n { sel = n }
    }
    /// Pasa un clip de la pista principal a capa, o al revés
    func swapTrack() {
        guard let c = clip, let r = selRange else { return }
        var c2 = c, n: Sel?
        edit { q in
            if case .main = sel! {
                q.main.removeAll { $0.id == c.id }; c2.start = r.0; c2.trans = nil; c2.lane = Self.freeLane(q.overlays.map { ($0.lane, $0.start, $0.dur) }, c2.start, c2.dur); q.overlays.append(c2); n = .overlay(c.id)
            } else {
                q.overlays.removeAll { $0.id == c.id }; c2.start = 0; c2.lane = 0
                let s = q.mainStarts(); let at = q.main.indices.first { r.0 < s[$0] + q.main[$0].dur / 2 } ?? q.main.count
                q.main.insert(c2, at: at); n = .main(c.id); Self.fixLanes(&q)
            }
        }
        if let n { sel = n }
    }
    func freeze() {
        guard let c = clip, c.media.kind == .video, let s = sel else { return }
        let l = localT, src = SpeedMap.source(c, l), u = dir.appendingPathComponent(c.media.file)
        run("Congelando…") { [self] _ in
            guard let i = await Media.still(u, min(src, c.media.duration - 0.03)) else { throw Fail("No se pudo sacar el fotograma") }
            // Si el clip está estabilizado, la foto tiene que salir en el mismo sitio
            var foto = i; if c.estab != nil, let cg = i.cgImage, let q = Renderer.shared.cg(Estable.shared.aplica(CIImage(cgImage: cg, options: [.colorSpace: NSNull()]), c, l, dir)) { foto = UIImage(cgImage: q) }
            let m = try Media.save(foto, to: dir, png: false)
            var f = c; f.id = newID(); f.media = m; f.srcStart = 0; f.srcDur = 2; f.speed = 1; f.curve = nil; f.cut = nil; f.fluido = nil; f.estab = nil; f.kfs = []; f.xf = kfValue(c.kfs, base: c.xf, at: l); f.trans = nil; f.animIn = nil; f.animOut = nil; f.reversedFrom = nil; f.audioFile = nil
            edit { q in
                switch s {
                case .main(let i): if let k = q.main.firstIndex(where: { $0.id == i }) { if let (a, b) = cutClip(q.main[k], at: l) { q.main.replaceSubrange(k...k, with: [a, f, b]) } else { q.main.insert(f, at: l < 0.1 ? k : k + 1) } }
                case .overlay(let i): if let k = q.overlays.firstIndex(where: { $0.id == i }) { if let (a, b) = cutClip(q.overlays[k], at: l) { var b2 = b; f.start = c.start + l; b2.start += f.dur; q.overlays.replaceSubrange(k...k, with: [a, f, b2]) } }
                default: break
                }
                Self.fixLanes(&q)
            }
        }
    }
    func reverse() {
        guard let c = clip, c.media.kind == .video else { return }
        if let o = c.reversedFrom { editClip { $0.media = o.media; $0.srcStart = o.srcStart; $0.srcDur = o.srcDur; $0.reversedFrom = nil; $0.cut = nil; $0.fluido = nil; $0.estab = nil; $0.audioFile = nil }; if c.audioFile != nil { run("Rehaciendo el sonido…") { [self] _ in try await rehaceSonido() } }; return }
        run("Invirtiendo…") { [self] pr in
            let m = try await Media.reverse(c, dir: dir, progress: pr)
            editClip { $0.reversedFrom = OriginalMedia(media: c.media, srcStart: c.srcStart, srcDur: c.srcDur); $0.media = m; $0.srcStart = 0; $0.srcDur = m.duration; $0.cut = nil; $0.fluido = nil; $0.estab = nil; $0.audioFile = nil }
            try await rehaceSonido()
        }
    }
    /// Crea (o quita) los fotogramas que faltan para que lo lento vaya fluido
    func fluida(_ on: Bool) {
        guard let c = clip, c.media.kind == .video, let id = sel else { return }
        if !on { editClip { $0.fluido = nil }; return }
        run("Creando los fotogramas que faltan…") { [self] pr in
            let f = try await Fluido.crea(c, dir: dir, fps: Double(max(30, p.fps)), progress: pr)
            if sel == id { editClip { $0.fluido = f }; toast = "Cámara lenta fluida lista. Si algo se deforma, quítala en Velocidad" }
        }
    }
    /// Mide cómo se movió la cámara y pone el estabilizado (o lo quita)
    func estabiliza(_ on: Bool) {
        guard let c = clip, c.media.kind == .video, let id = sel else { return }
        if !on { editClip { $0.estab = nil }; return }
        run("Mirando cómo se mueve la cámara…") { [self] pr in
            var e = try await Estable.mide(c, dir: dir, progress: pr); e.k = c.estab?.k ?? 0.4
            if sel == id { editClip { $0.estab = e } }
        }
    }
    func cutout(_ mode: String, point: CGPoint? = nil) {
        guard let c = clip else { return }
        let id = sel
        run(mode == "persona" ? "Recortando a la persona…" : "Recortando el sujeto…") { [self] pr in
            if c.media.kind == .photo {
                let m = try Media.cutPhoto(dir.appendingPathComponent((c.reversedFrom?.media ?? c.media).file), dir: dir, mode: mode)
                if sel == id { editClip { $0.reversedFrom = $0.reversedFrom ?? OriginalMedia(media: c.media, srcStart: 0, srcDur: c.srcDur); $0.media = m } }
            } else {
                let (f, from) = try await Media.matte(c, dir: dir, mode: mode, point: point, progress: pr)
                if sel == id { editClip { var k = $0.cut ?? CutUse(); k.mode = mode; k.matte = f; k.from = from; $0.cut = k } }
            }
        }
    }
    func removeCutout() {
        editClip { c in c.cut = nil; if c.media.kind == .photo, let o = c.reversedFrom { c.media = o.media; c.reversedFrom = nil } }
    }
    func treatVoice(_ voice: String?, _ enh: Bool) {
        if let c = clip {
            if voice == nil && !enh && c.vxSon == nil { editClip { $0.voiceFX = nil; $0.enhance = false; $0.audioFile = nil }; return }
            run(enh && voice == nil ? "Limpiando la voz…" : "Aplicando la voz…") { [self] _ in
                let f = try await Task.detached { [dir] in try await Media.treat(dir.appendingPathComponent(c.media.file), dir: dir, voice: voice, enhance: enh, vx: c.vxSon) }.value
                editClip { $0.voiceFX = voice; $0.enhance = enh; $0.audioFile = f }
            }
        } else if let a = audio {
            if voice == nil && !enh { editAudio { $0.voiceFX = nil; $0.enhance = false; $0.audioFile = nil }; return }
            run(enh && voice == nil ? "Limpiando la voz…" : "Aplicando la voz…") { [self] _ in
                let f = try await Task.detached { [dir] in try await Media.treat(dir.appendingPathComponent(a.file), dir: dir, voice: voice, enhance: enh) }.value
                editAudio { $0.voiceFX = voice; $0.enhance = enh; $0.audioFile = f }
            }
        }
    }
    /// Pone, cambia o quita el sonido VX1000 en el clip elegido o en todos los de la pista principal
    func sonidoVX(_ v: SonidoVX?, todos: Bool = false, _ luego: @escaping () -> Void = {}) {
        let l = (todos ? p.main : clip.map { [$0] } ?? []).filter { $0.media.kind == .video && $0.media.hasAudio && $0.vxSon != v }
        guard !l.isEmpty else { if !todos, !(clip?.media.hasAudio ?? false) { toast = "Este clip no tiene sonido" }; return }
        if v == nil, !l.contains(where: { $0.voiceFX != nil || $0.enhance }) {       // no hay nada que calcular
            let ids = Set(l.map(\.id)); edit { q in for i in q.main.indices where ids.contains(q.main[i].id) { q.main[i].vxSon = nil; q.main[i].audioFile = nil }; for i in q.overlays.indices where ids.contains(q.overlays[i].id) { q.overlays[i].vxSon = nil; q.overlays[i].audioFile = nil } }
            luego(); return
        }
        run(v == nil ? "Quitando el sonido VX1000…" : "Poniendo el sonido VX1000…") { [self] pr in
            var f: [String: String] = [:]
            for (i, c) in l.enumerated() where v != nil || c.voiceFX != nil || c.enhance {
                try Task.checkCancellation(); f[c.id] = try await Task.detached { [dir] in try await Media.treat(dir.appendingPathComponent(c.media.file), dir: dir, voice: c.voiceFX, enhance: c.enhance, vx: v) }.value; pr(Double(i + 1) / Double(l.count))
            }
            let ids = Set(l.map(\.id))
            edit { q in
                for i in q.main.indices where ids.contains(q.main[i].id) { q.main[i].vxSon = v; q.main[i].audioFile = f[q.main[i].id] }
                for i in q.overlays.indices where ids.contains(q.overlays[i].id) { q.overlays[i].vxSon = v; q.overlays[i].audioFile = f[q.overlays[i].id] }
            }
            luego()
        }
    }
    /// El sonido VX1000 se rehízo en la 0.9.2 y en la 0.9.3: los clips que lleven el viejo se actualizan al abrir el proyecto, sin contar en el historial
    private func rehaceSonido() {
        let l = (p.main + p.overlays).filter { $0.vxSon != nil && $0.vxSon?.ver != SonidoVX.actual && $0.media.hasAudio }
        guard !l.isEmpty else { return }
        run("Actualizando el sonido VX1000…") { [self] pr in
            var f: [String: String] = [:]
            for (i, c) in l.enumerated() {
                try Task.checkCancellation(); f[c.id] = try await Task.detached { [dir] in try await Media.treat(dir.appendingPathComponent(c.media.file), dir: dir, voice: c.voiceFX, enhance: c.enhance, vx: SonidoVX()) }.value; pr(Double(i + 1) / Double(l.count))
            }
            var n = p
            for i in n.main.indices { if let x = f[n.main[i].id] { n.main[i].vxSon = SonidoVX(); n.main[i].audioFile = x } }
            for i in n.overlays.indices { if let x = f[n.overlays[i].id] { n.overlays[i].vxSon = SonidoVX(); n.overlays[i].audioFile = x } }
            set(n); save()
        }
    }
    /// El sonido va con el look: entra al poner un VX1000 y se va al quitarlo. Si se apaga en Controles, cambiar de un VX1000 a otro no lo vuelve a encender
    nonisolated static func llevaVX(_ c: Clip?) -> Bool { c?.fx.contains { Catalog.fxDef($0.id)?.kind == .vx } ?? false }
    /// Al pasar a otro clip una película que ya no es VX1000, que no se le quede puesto el sonido
    nonisolated static func sinSonido(_ c: inout Clip, antes: Bool) { if antes, !llevaVX(c), c.vxSon != nil, c.voiceFX == nil, !c.enhance { c.vxSon = nil; c.audioFile = nil } }
    func sonidoConLook(antes: Bool) {
        guard let c = clip, c.media.kind == .video, c.media.hasAudio else { return }
        let ahora = Self.llevaVX(c)
        if ahora, !antes, c.vxSon == nil { sonidoVX(SonidoVX(), todos: enTodos) } else if antes, !ahora, c.vxSon != nil { sonidoVX(nil, todos: enTodos) }
    }
    /// Al cambiar el archivo de un clip (invertir), su sonido tratado hay que rehacerlo con el nuevo
    private func rehaceSonido() async throws {
        guard let c = clip, c.media.hasAudio, c.voiceFX != nil || c.enhance || c.vxSon != nil else { return }
        let f = try await Task.detached { [dir] in try await Media.treat(dir.appendingPathComponent(c.media.file), dir: dir, voice: c.voiceFX, enhance: c.enhance, vx: c.vxSon) }.value
        editClip("sonido") { $0.audioFile = f }
    }
    func extractAudio() {
        guard let c = clip, let r = selRange else { return }
        run("Separando el sonido…") { [self] _ in
            let q = try await Media.extractAudio(dir.appendingPathComponent(c.audioFile ?? c.media.file), dir: dir)
            var a = AudioItem(file: q.0, name: "Sonido del clip"); a.kind = "voz"; a.start = r.0; a.srcStart = c.srcStart; a.srcDur = min(c.srcDur, q.1 - c.srcStart); a.fileDur = q.1; a.speed = c.curve == nil ? c.speed : 1; a.volume = c.volume
            editClip { $0.volume = 0; for i in $0.kfs.indices { $0.kfs[i].volume = 0 } }
            edit { p in a.lane = Self.freeLane(p.audios.map { ($0.lane, $0.start, $0.dur) }, a.start, a.dur); p.audios.append(a) }
            sel = .audio(a.id)
        }
    }
    func cutSilences() {
        guard let i = mainIndex else { toast = "Funciona con los clips de la pista principal"; return }
        let c = p.main[i]
        guard c.media.kind == .video, c.media.hasAudio, c.curve == nil else { toast = "Este clip no tiene sonido"; return }
        run("Buscando silencios…") { [self] _ in
            let r = await Media.speech(dir.appendingPathComponent(c.audioFile ?? c.media.file), from: c.srcStart, dur: c.srcDur)
            guard !r.isEmpty, r.count > 1 || r[0].1 - r[0].0 < c.srcDur - 0.4 else { throw Fail("No hay silencios que quitar") }
            let parts = r.map { a in var n = c; n.id = newID(); n.srcStart = a.0; n.srcDur = a.1 - a.0; n.trans = nil; n.kfs = []; return n }
            let saved = c.srcDur - parts.reduce(0) { $0 + $1.srcDur }
            edit { q in if let k = q.main.firstIndex(where: { $0.id == c.id }) { q.main.replaceSubrange(k...k, with: parts) } }
            sel = nil; toast = String(format: "Quitados %.1f s de silencio en %d cortes", saved, max(1, parts.count - 1))
        }
    }
    func findBeats(_ fine: Bool) {
        guard let a = audio else { return }
        run("Buscando el ritmo…") { [self] _ in
            let u = dir.appendingPathComponent(a.file); let b = await Task.detached { await Media.beats(u, fine: fine) }.value
            guard !b.isEmpty else { throw Fail("No se encuentra un ritmo claro") }
            editAudio { $0.beats = b }
        }
    }
    func beatTimes(_ a: AudioItem) -> [Double] { a.beats.filter { $0 >= a.srcStart && $0 <= a.srcStart + a.srcDur }.map { a.start + ($0 - a.srcStart) / a.speed } }
    /// Ajusta la duración de los clips principales para que cada corte caiga en un golpe de la música
    func cutToBeat() {
        guard let a = audio, a.beats.count > 1 else { toast = "Primero busca el ritmo"; return }
        let b = beatTimes(a)
        edit { q in
            var t = 0.0, k = 0
            for i in q.main.indices {
                q.main[i].trans = nil
                while k < b.count, b[k] < t + 0.3 { k += 1 }
                guard k < b.count else { break }
                let want = b[k] - t
                if q.main[i].media.kind == .photo { q.main[i].srcDur = want } else if q.main[i].curve == nil {
                    let m = q.main[i].media.duration - q.main[i].srcStart
                    q.main[i].srcDur = min(m, want * q.main[i].speed)
                }
                t += q.main[i].dur
            }
        }
        toast = "Cortes al ritmo"
    }
    func makeCaptions(_ locale: String, _ chars: Int, _ style: TextStyle) {
        run("Escuchando…") { [self] _ in
            let w = try await Media.transcribe(p, dir: dir, locale: locale) { s in Task { @MainActor in self.busy?.text = s } }
            let c = Media.captions(w, maxChars: chars, style: style)
            edit { q in
                q.texts.removeAll { $0.caption }
                for i in q.texts.indices { q.texts[i].lane += 1 }
                q.texts += c; Self.fixLanes(&q)
            }
            panel = nil; if let f = c.first { sel = .text(f.id); panel = .captionStyle }
        }
    }
    func speak(_ s: String, _ voice: String, _ rate: Float, _ pitch: Float) {
        run("Creando la voz…") { [self] _ in let r = try await Media.speak(s, voice: voice, rate: rate, pitch: pitch, dir: dir); addAudio(file: r.0, name: String(s.prefix(24)), kind: "voz", dur: r.1, at: text?.start) }
    }
    func addSticker(_ e: String) { if let m = try? Media.emoji(e, dir: dir) { addOverlay([m], scale: 0.3, sticker: true) } }

    /// Color del vídeo bajo el dedo, sin el croma puesto
    func pick(_ u: CGPoint) {
        guard let c = clip else { return }
        var q = p; let id = c.id
        for i in q.main.indices where q.main[i].id == id { q.main[i].chroma = nil; q.main[i].filter = nil; q.main[i].adjust = [:] }
        for i in q.overlays.indices where q.overlays[i].id == id { q.overlays[i].chroma = nil; q.overlays[i].filter = nil; q.overlays[i].adjust = [:] }
        guard let plan = player.built?.box.plan.with(q) else { return }
        let (src, _) = PreviewHub.shared.get()
        let img = Renderer.shared.frame(plan, at: time) { src[$0] }
        let r = CGRect(x: u.x * plan.size.width - 4, y: (1 - u.y) * plan.size.height - 4, width: 9, height: 9).integral
        var px = [UInt8](repeating: 0, count: Int(r.width * r.height) * 4)
        Renderer.shared.ctx.render(img, toBitmap: &px, rowBytes: Int(r.width) * 4, bounds: r, format: .RGBA8, colorSpace: nil)
        var s = [0.0, 0.0, 0.0]; let n = px.count / 4
        for i in 0..<n { for k in 0..<3 { s[k] += Double(px[i * 4 + k]) } }
        let col = RGBA(s[0] / Double(n) / 255, s[1] / Double(n) / 255, s[2] / Double(n) / 255)
        editClip("croma") { var k = $0.chroma ?? ChromaUse(); k.color = col; $0.chroma = k }
        picking = false; haptic.selectionChanged()
    }
    /// Marco del elemento en el lienzo: centro (fracción), tamaño (fracción) y giro
    func frame(_ s: Sel, at t: Double? = nil) -> (CGPoint, CGSize, Double)? {
        let W = 1000.0, H = W / p.canvas.aspect
        guard let r = range(s) else { return nil }
        let l = min(r.1, max(0, (t ?? time) - r.0))
        switch s {
        case .main(let i), .overlay(let i):
            guard let c = (p.main + p.overlays).first(where: { $0.id == i }) else { return nil }
            let v = c.kfs.isEmpty ? c.xf : kfValue(c.kfs, base: c.xf, at: l), a = c.aspect, ca = p.canvas.aspect
            var w = 1.0, h = 1.0
            if (a > ca) != c.fill { h = ca / a } else { w = a / ca }
            return (CGPoint(x: 0.5 + v.x, y: 0.5 + v.y), CGSize(width: w * v.scale, height: h * v.scale), v.rot)
        case .text(let i):
            guard let x = p.texts.first(where: { $0.id == i }) else { return nil }
            let v = x.kfs.isEmpty ? x.xf : kfValue(x.kfs, base: x.xf, at: l), z = TextRender.shared.size(x, canvas: CGSize(width: W, height: H))
            return (CGPoint(x: 0.5 + v.x, y: 0.5 + v.y), CGSize(width: z.width / W * v.scale, height: z.height / H * v.scale), v.rot)
        default: return nil
        }
    }
    func hit(_ u: CGPoint) -> Sel? {
        let t = time, ca = p.canvas.aspect
        func inside(_ s: Sel) -> Bool {
            guard let r = range(s), t >= r.0 - 1e-3, t <= r.0 + r.1 + 1e-3, let f = frame(s) else { return false }
            let dx = (u.x - f.0.x) * ca, dy = u.y - f.0.y, a = -f.2 * .pi / 180
            let x = dx * cos(a) - dy * sin(a), y = dx * sin(a) + dy * cos(a)
            return abs(x) <= f.1.width * ca / 2 + 0.01 && abs(y) <= f.1.height / 2 + 0.01
        }
        for x in p.texts.sorted(by: { $0.lane > $1.lane }) where !(x.caption && p.hideCaptions) && inside(.text(x.id)) { return .text(x.id) }
        for c in p.overlays.sorted(by: { $0.lane > $1.lane }) where inside(.overlay(c.id)) { return .overlay(c.id) }
        for c in p.main where inside(.main(c.id)) { return .main(c.id) }
        return nil
    }
}
