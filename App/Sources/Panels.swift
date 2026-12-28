import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

extension Panel {
    var title: String {
        switch self {
        case .volume: return "Volumen"; case .speed: return "Velocidad"; case .adjust, .layerAdjust: return "Ajustes"; case .filters, .layerFilters: return "Filtros"
        case .effects, .layerEffects: return "Efectos"; case .film, .layerFilm: return "Película y cinta"; case .anim: return "Animación"; case .cutout: return "Quitar fondo"; case .chroma: return "Croma"; case .mask: return "Máscara"
        case .blend: return "Fusión"; case .opacity: return "Opacidad"; case .transition: return "Transición"; case .textEdit: return "Texto"; case .captions: return "Subtítulos automáticos"
        case .captionStyle: return "Subtítulos"; case .voice: return "Grabar voz"; case .voiceFX: return "Efecto de voz"; case .audio: return "Audio"; case .sfx: return "Efectos de sonido"
        case .stickers: return "Stickers"; case .canvas: return "Formato y fondo"; case .beats: return "Ritmo"; case .kfEase: return "Curva del movimiento"; case .slip: return "Deslizar contenido"; case .marco: return "Marco del clip"; case .marcoTodo: return "Marco del vídeo"; case .tts: return "Leer en voz alta"; case .paste: return "Pasar ajustes"; case .looks: return "Mis looks"; case .estab: return "Estabilizar"; case .sonidoVX: return "Sonido VX1000"
        }
    }
    var height: CGFloat {
        switch self {
        case .volume: return 196; case .estab: return 200; case .sonidoVX: return 250; case .opacity, .slip: return 112; case .kfEase, .beats: return 130; case .paste: return 190; case .adjust, .layerAdjust: return 400; case .marco, .marcoTodo: return 330; case .filters, .layerFilters: return 346
        case .effects, .layerEffects, .film, .layerFilm, .transition, .looks: return 366; case .speed: return 430; case .textEdit, .captionStyle: return 330; case .anim, .cutout, .chroma, .mask: return 270; case .captions: return 290
        case .sfx, .stickers, .tts: return 330; default: return 230
        }
    }
    var keepsTimeline: Bool { [.volume, .opacity, .slip, .kfEase, .beats, .paste].contains(self) }
    var showsTransport: Bool { true }
    /// Lo que se toca dentro no cuenta hasta darle al ✓. Los ajustes no: cada cambio queda en el historial
    var conBorrador: Bool { [.speed, .filters, .layerFilters, .effects, .layerEffects, .film, .layerFilm, .looks, .marco, .marcoTodo, .anim, .transition, .cutout, .chroma, .mask, .blend, .estab, .sonidoVX, .voiceFX, .canvas].contains(self) }
}

// MARK: - Piezas

struct Row: View {
    let name: String; let value: Double; var range: ClosedRange<Double> = 0...1; var show: (Double) -> String = { "\(Int(($0 * 100).rounded()))" }; var reset: Double? = nil; var bar = Color.white; let set: (Double) -> Void
    var body: some View {
        HStack(spacing: 12) {
            Text(name).font(.system(size: 13, weight: .medium)).frame(width: 82, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
            Slider(value: Binding(get: { min(range.upperBound, max(range.lowerBound, value)) }, set: { v in
                if let r = reset, abs(v - r) < (range.upperBound - range.lowerBound) * 0.015 { set(r) } else { set(v) }
            }), in: range).tint(bar).accessibilityLabel(name)
            Text(show(value)).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(.gray).frame(width: 46, alignment: .trailing)
                .onTapGesture(count: 2) { if let r = reset { set(r) } }
        }.padding(.horizontal, 16).frame(height: 40)
    }
}
struct Chips<X: Hashable>: View {
    let items: [(X, String)]; let on: X?; let tap: (X) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { ForEach(items, id: \.0) { i in
                Button { tap(i.0) } label: { Text(i.1).font(.system(size: 13, weight: .semibold)).foregroundStyle(on == i.0 ? .black : .white).padding(.horizontal, 13).frame(height: 31).background(on == i.0 ? Color.white : .chip, in: Capsule()) }.buttonStyle(.plain)
            } }.padding(.horizontal, 16)
        }.frame(height: 36)
    }
}
struct Swatches: View {
    let on: RGBA; var clear = false; let set: (RGBA) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if clear { Button { set(.clear) } label: { Image(systemName: "nosign").font(.system(size: 20)).foregroundStyle(on.a < 0.01 ? Color.acc : .gray).frame(width: 28, height: 28) } }
                ColorPicker("", selection: Binding(get: { Color(on) }, set: { c in let u = UIColor(c); var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; u.getRed(&r, green: &g, blue: &b, alpha: &a); set(RGBA(min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b)), a)) })).labelsHidden()
                ForEach(Catalog.colors, id: \.self) { c in
                    Button { set(c) } label: { Circle().fill(Color(c)).frame(width: 28, height: 28).overlay { Circle().stroke(.white.opacity(0.25), lineWidth: 1) }.overlay { if on == c { Circle().stroke(Color.acc, lineWidth: 2.5).padding(-3.5) } } }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 16).padding(.vertical, 5)
        }.frame(height: 40)
    }
}
struct BigButton: View {
    let icon: String, name: String; var on = false; let f: () -> Void
    var body: some View {
        Button(action: f) { VStack(spacing: 7) { Image(systemName: icon).font(.system(size: 21, weight: .semibold)).frame(height: 25); Text(name).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7) }
            .foregroundStyle(on ? .black : .white).frame(maxWidth: .infinity).frame(height: 68).background(on ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 12)) }.buttonStyle(.plain)
    }
}

/// Miniaturas hechas con el fotograma que tienes delante
final class Baker: ObservableObject {
    @Published var img: [String: UIImage] = [:]
    private let q = DispatchQueue(label: "pips.baker", qos: .userInitiated)
    private var base: CIImage?
    private var asked: Set<String> = [], queue: [(String, (CIImage) -> CIImage)] = [], started = false
    @MainActor func setup(_ m: EditorModel, _ panel: Panel) {
        guard !started else { return }; started = true
        // Medir la luz de los clips antes de que elija un VX1000: así entra sin parón
        if panel == .film || panel == .layerFilm { let l = panel == .film ? m.clip.map { [$0] } ?? [] : m.p.main, z = m.dir; DispatchQueue.global(qos: .userInitiated).async { for c in l { _ = Escena.shared.de(c, z) } } }
        let d = m.dir, t = m.time, id = m.sel?.id; var q = m.p; q.texts = []
        // Sin lo que ya lleva puesto de la misma familia: si no, cada miniatura saldría con el efecto dos veces
        func limpia(_ c: inout Clip) {
            guard c.id == id else { return }
            switch panel {
            case .film: c.fx.removeAll { Catalog.analog($0) }
            case .effects: c.fx.removeAll { !Catalog.analog($0) }
            case .filters: c.filter = nil
            case .marco: c.marco = nil
            case .looks: Look.quita(&c)
            default: break
            }
        }
        for i in q.main.indices { limpia(&q.main[i]) }; for i in q.overlays.indices { limpia(&q.overlays[i]) }
        if [.layerFilm, .layerEffects, .layerFilters].contains(panel) { q.layers.removeAll { $0.id == id } } else { q.layers = [] }
        q.marco = nil
        let p = q
        Task {
            let u = await EditorModel.still(p, dir: d, at: t, short: 220)
            self.base = await Task.detached { () -> CIImage in
                guard let cg = u?.cgImage else { return Self.sample(0.6) }
                let f = CIImage(cgImage: cg, options: [.colorSpace: NSNull()]), sq = min(f.extent.width, f.extent.height), k = 200 / sq
                let c = f.cropped(to: CGRect(x: f.extent.midX - sq / 2, y: f.extent.midY - sq / 2 + (f.extent.height - sq) * 0.12, width: sq, height: sq))
                let r = c.transformed(by: .init(translationX: -c.extent.minX, y: -c.extent.minY)).applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k]).cropped(to: CGRect(x: 0, y: 0, width: 200, height: 200))
                return Renderer.shared.cg(r).map { CIImage(cgImage: $0, options: [.colorSpace: NSNull()]) } ?? Self.sample(0.6)
            }.value
            let l = self.queue; self.queue = []; for x in l { self.bake(x.0, x.1) }
        }
    }
    static func sample(_ h: Double) -> CIImage {
        CIFilter(name: "CILinearGradient", parameters: ["inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 200, y: 200), "inputColor0": CIColor(color: UIColor(hue: h, saturation: 0.75, brightness: 0.5, alpha: 1)), "inputColor1": CIColor(color: UIColor(hue: h + 0.12, saturation: 0.45, brightness: 1, alpha: 1))])!.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: 200, height: 200))
    }
    func ask(_ id: String, _ f: @escaping (CIImage) -> CIImage) {
        guard !asked.contains(id) else { return }
        asked.insert(id)
        if base == nil { queue.append((id, f)) } else { bake(id, f) }
    }
    private func bake(_ id: String, _ f: @escaping (CIImage) -> CIImage) {
        guard let b = base else { return }
        q.async { let o = f(b).cropped(to: b.extent); if let c = Renderer.shared.cg(o) { let u = UIImage(cgImage: c); DispatchQueue.main.async { self.img[id] = u } } }
    }
}
struct Thumb: View {
    let image: UIImage?, name: String; let on: Bool; var size: CGFloat? = nil; let f: () -> Void
    var body: some View {
        Button(action: f) {
            VStack(spacing: 6) {
                ZStack { Color.chip; if let image { Image(uiImage: image).resizable().scaledToFill() } else if name == "Ninguno" || name == "Original" { Image(systemName: "nosign").foregroundStyle(.gray) } }
                    .frame(width: size, height: size).aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay { RoundedRectangle(cornerRadius: 9).stroke(on ? .white : .clear, lineWidth: 2.5) }
                Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(on ? .white : .gray).lineLimit(1).minimumScaleFactor(0.75)
            }
        }.buttonStyle(.plain).accessibilityLabel(name)
    }
}

// MARK: - Panel

struct PanelView: View {
    @ObservedObject var m: EditorModel
    let panel: Panel
    @StateObject private var baker = Baker()
    @State private var guarda = false
    @State private var nombre = ""
    private var esAjustes: Bool { panel == .adjust || panel == .layerAdjust }
    var body: some View {
        VStack(spacing: 6) {
            if panel != .speed { ZStack {
                Text(esAjustes ? "" : panel.title).font(.system(size: 14, weight: .bold))
                HStack {
                    if m.borrador != nil { Button { m.descarta() } label: { Image(systemName: "xmark").font(.system(size: 16, weight: .heavy)).frame(width: 40, height: 36) }.accessibilityLabel("Descartar") }
                    if let f = paraTodos { Button { if m.enTodos { m.todos(nil) } else { m.todos(f); if [.film, .looks, .sonidoVX].contains(panel), let v = m.clip?.vxSon { m.sonidoVX(v, todos: true) } } } label: { HStack(spacing: 6) { Image(systemName: m.enTodos ? "checkmark.circle.fill" : "circle"); Text(esAjustes ? "Aplicar a todos" : "En todos") }.font(.system(size: 12, weight: .semibold)).foregroundStyle(m.enTodos ? Color.acc : .gray).fixedSize() }.accessibilityLabel(esAjustes ? "Aplicar a todos" : "En todos").padding(.leading, m.borrador == nil ? 10 : 0) }
                    if esAjustes {
                        Button { nombre = "Ajuste \(Guardados.shared.todos.count + 1)"; guarda = true } label: { HStack(spacing: 6) { Image(systemName: "bookmark"); Text("Guardar ajuste") }.font(.system(size: 12, weight: .semibold)).foregroundStyle(.gray).opacity(m.ajustes.isEmpty ? 0.45 : 1) }.disabled(m.ajustes.isEmpty).padding(.leading, paraTodos == nil ? 10 : 12)
                    }
                    Spacer()
                    Button { m.confirma() } label: { Image(systemName: "checkmark").font(.system(size: 17, weight: .heavy)).frame(width: 44, height: 36) }.accessibilityLabel("Hecho")
                }
            }.padding(.horizontal, 6).padding(.top, 6) }
            content
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .onAppear { baker.setup(m, panel) }
        .alert("Guardar ajuste", isPresented: $guarda) {
            TextField("Nombre", text: $nombre)
            Button("Guardar") { Guardados.shared.todos.insert(.init(name: nombre.isEmpty ? "Ajuste" : nombre, v: m.ajustes), at: 0); m.toast = "Guardado. Lo tienes en la pestaña del marcador" }
            Button("Cancelar", role: .cancel) {}
        }
        .onChange(of: m.p) { _, _ in if m.enTodos, let f = paraTodos { m.reparte(f) } }
    }
    static func analog(_ f: FXUse) -> Bool { Catalog.analog(f) }
    /// Qué pasa del clip elegido a los demás con «En todos», donde tiene sentido
    var paraTodos: ((inout Project) -> Void)? {
        guard let c = m.clip, m.p.main.count > 1, m.p.main.contains(where: { $0.id == c.id }) else { return nil }
        func all(_ f: @escaping (inout Clip) -> Void) -> (inout Project) -> Void { { q in for i in q.main.indices where q.main[i].id != c.id { f(&q.main[i]) } } }
        let peli = panel == .film
        switch panel {
        case .adjust: return all { $0.adjust = c.adjust }
        case .filters: return all { $0.filter = c.filter }
        case .marco: return all { $0.marco = c.marco }
        case .sonidoVX: return all { _ in }        // lo reparte sonidoVX: cada clip necesita su propio sonido tratado
        case .looks: return all { let vx = EditorModel.llevaVX($0); Look("", c).pon(&$0); EditorModel.sinSonido(&$0, antes: vx) }
        case .effects, .film: return all { k in
            // Solo lo de este panel: la película no toca los efectos de los demás, ni al revés
            let mio = c.fx.filter { Self.analog($0) == peli }, suyo = k.fx.filter { Self.analog($0) != peli }
            let vx = EditorModel.llevaVX(k); k.fx = peli ? suyo + mio : mio + suyo; EditorModel.sinSonido(&k, antes: vx)
        }
        case .transition: return { q in for i in q.main.indices.dropLast() { q.main[i].trans = c.trans } }
        case .volume: return all { if $0.kfs.isEmpty { $0.volume = c.volume } }
        case .anim: return all { $0.animIn = c.animIn; $0.animOut = c.animOut; $0.animLoop = c.animLoop }
        default: return nil
        }
    }
    @ViewBuilder var content: some View {
        switch panel {
        case .volume: VolumePanel(m: m)
        case .speed: SpeedPanel(m: m, player: m.player).id(m.sel)
        case .paste: PastePanel(m: m)
        case .looks: LooksPanel(m: m, baker: baker)
        case .estab: EstablePanel(m: m)
        case .sonidoVX: SonidoVXPanel(m: m)
        case .adjust, .layerAdjust: AdjustPanel(m: m)
        case .filters: FilterPanel(baker: baker, on: m.clip?.filter) { f, k in m.editClip(k) { $0.filter = f } }
        case .layerFilters: FilterPanel(baker: baker, on: m.layerFX?.filter) { f, k in
            if m.layerFX != nil { if let f { m.editLayer(k) { $0.filter = f } } else { m.quitaCapa() } } else if let f { m.addLayer(LayerFX(kind: "filtro", filter: f)) } }
        case .effects, .film:
            EffectPanel(baker: baker, film: panel == .film, on: (m.clip?.fx ?? []).filter { Self.analog($0) == (panel == .film) }, son: panel == .film ? m : nil) { f, k in
                let vx = EditorModel.llevaVX(m.clip)
                m.editClip(k) { c in
                    let other = c.fx.filter { Self.analog($0) != (panel == .film) }
                    c.fx = panel == .film ? other + f : f + other      // la película va siempre al final: se «filma» lo que ya hay
                }
                if panel == .film, k == nil { m.sonidoConLook(antes: vx) }
            }.id(panel)
        case .layerEffects, .layerFilm:
            EffectPanel(baker: baker, film: panel == .layerFilm, on: m.layerFX?.fx.map { [$0] } ?? []) { f, k in
                if m.layerFX != nil { if let x = f.last { m.editLayer(k) { $0.fx = x } } else { m.quitaCapa() } } else if let x = f.last { m.addLayer(LayerFX(kind: "efecto", fx: x)) }
            }.id(panel)
        case .transition: TransitionPanel(m: m, baker: baker)
        case .marco: MarcoPanel(baker: baker, on: m.clip?.marco) { f, k in m.editClip(k) { $0.marco = f } }
        case .marcoTodo: MarcoPanel(baker: baker, on: m.p.marco) { f, k in m.edit(k) { $0.marco = f } }
        case .anim: AnimPanel(m: m)
        case .cutout: CutoutPanel(m: m)
        case .chroma: ChromaPanel(m: m)
        case .mask: MaskPanel(m: m)
        case .blend:
            Chips(items: Catalog.blends.map { ($0.0, $0.1) }, on: m.clip?.blend) { b in m.editClip { $0.blend = b } }
            Row(name: "Opacidad", value: m.xf?.opacity ?? 1) { v in if var x = m.xf { x.opacity = v; m.setXf(x, key: "op") } }
            Text(m.p.main.contains { $0.id == m.sel?.id } ? "La fusión se nota al ponerlo como capa sobre otro clip." : " ").font(.footnote).foregroundStyle(.gray)
        case .opacity: Row(name: "Opacidad", value: m.xf?.opacity ?? 1) { v in if var x = m.xf { x.opacity = v; m.setXf(x, key: "op") } }
        case .textEdit, .captionStyle: TextPanel(m: m)
        case .captions: CaptionPanel(m: m)
        case .voice: VoicePanel(m: m)
        case .voiceFX: VoiceFXPanel(m: m)
        case .audio: AudioPanel(m: m)
        case .sfx: SFXPanel(m: m)
        case .stickers: StickerPanel(m: m)
        case .canvas: CanvasPanel(m: m)
        case .beats:
            HStack(spacing: 8) {
                BigButton(icon: "metronome", name: "Ritmo") { m.findBeats(false) }; BigButton(icon: "metronome.fill", name: "Ritmo fino") { m.findBeats(true) }
                BigButton(icon: "plus.diamond", name: "Marcar aquí") { let t = m.localT; m.editAudio { $0.beats = ($0.beats + [$0.srcStart + t * $0.speed]).sorted() } }
                BigButton(icon: "scissors", name: "Cortar al ritmo") { m.cutToBeat() }; BigButton(icon: "xmark", name: "Borrar") { m.editAudio { $0.beats = [] } }
            }.padding(.horizontal, 12)
        case .kfEase:
            let i = max(0, (m.kfs.lastIndex { $0.t <= m.localT + 0.04 }) ?? 0)
            Chips(items: Ease.all.map { ($0.0, $0.1) }, on: m.kfs.indices.contains(i) ? m.kfs[i].ease : nil) { e in
                if m.clip != nil { m.editClip { if $0.kfs.indices.contains(i) { $0.kfs[i].ease = e } } } else { m.editText { if $0.kfs.indices.contains(i) { $0.kfs[i].ease = e } } }
            }
            Text("Cómo se mueve desde este fotograma clave hasta el siguiente").font(.footnote).foregroundStyle(.gray)
        case .slip:
            let c = m.clip
            Row(name: "Contenido", value: c?.srcStart ?? 0, range: 0...max(0.01, (c?.media.duration ?? 0) - (c?.srcDur ?? 0)), show: { clock($0) }) { v in m.editClip("slip") { $0.srcStart = v } }
        case .tts: TTSPanel(m: m)
        }
    }
}

struct VolumePanel: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        let fi = m.clip?.fadeIn ?? m.audio?.fadeIn ?? 0, fo = m.clip?.fadeOut ?? m.audio?.fadeOut ?? 0, d = min(5, (m.selRange?.1 ?? 5) / 2)
        Row(name: "Volumen", value: m.volumeNow, range: 0...2, reset: 1) { m.setVolume($0) }
        Row(name: "Aparece", value: fi, range: 0...max(0.1, d), show: { String(format: "%.1f s", $0) }, reset: 0) { v in if m.clip != nil { m.editClip("fi") { $0.fadeIn = v } } else { m.editAudio("fi") { $0.fadeIn = v } } }
        Row(name: "Se apaga", value: fo, range: 0...max(0.1, d), show: { String(format: "%.1f s", $0) }, reset: 0) { v in if m.clip != nil { m.editClip("fo") { $0.fadeOut = v } } else { m.editAudio("fo") { $0.fadeOut = v } } }
    }
}

/// Como en Edits: la curva ocupa el panel, la línea blanca se arrastra para moverse por el clip y un botón pone o quita puntos
struct SpeedPanel: View {
    @ObservedObject var m: EditorModel
    @ObservedObject var player: Player
    @State private var tab = 0
    @State private var draft: Double?
    @State private var pts: [SpeedPoint]?
    @State private var lista = false        // eligiendo plantilla
    var body: some View {
        let isClip = m.clip != nil, c = m.clip, editing = isClip && tab == 1 && c?.curve != nil && !lista
        VStack(spacing: 10) {
            header(c)
            if editing, let c, let cv = pts ?? c.curve { curva(c, cv) } else {
                if isClip { Picker("", selection: $tab) { Text("Normal").tag(0); Text("Curva").tag(1) }.pickerStyle(.segmented).padding(.horizontal, 60).colorScheme(.dark) }
                if tab == 0 || !isClip { normal(c) } else { plantillas(c) }
            }
        }.onAppear { if m.clip?.curve != nil { tab = 1 } }
    }
    func header(_ c: Clip?) -> some View {
        ZStack {
            if let c, c.media.kind == .video, let cv = pts ?? c.curve {
                HStack(spacing: 7) { Text("Duración: \(seg(c.srcDur))").foregroundStyle(.gray); Image(systemName: "arrow.right").font(.system(size: 10, weight: .heavy)).foregroundStyle(Color.acc); Text(seg(c.srcDur * SpeedMap.meanInverse(cv))) }
            } else if let c { HStack(spacing: 7) { Text("Duración: \(seg(c.srcDur))").foregroundStyle(.gray); Image(systemName: "arrow.right").font(.system(size: 10, weight: .heavy)).foregroundStyle(Color.acc); Text(seg(c.srcDur / max(0.05, draft ?? c.speed))) } }
            else { Text("Velocidad").font(.system(size: 14, weight: .bold)) }
            HStack {
                if m.borrador != nil { Button { m.descarta() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .heavy)).frame(width: 40, height: 40) }.accessibilityLabel("Descartar") }
                Button { play() } label: { Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.system(size: 19, weight: .bold)).frame(width: 48, height: 40) }.accessibilityLabel(player.playing ? "Pausa" : "Reproducir")
                Spacer()
                Button { m.confirma(); if m.clip?.fluidoCorto ?? false { m.fluida(true) } } label: { Image(systemName: "checkmark").font(.system(size: 18, weight: .heavy)).frame(width: 48, height: 40) }.accessibilityLabel("Hecho")
            }
        }.font(.system(size: 13, weight: .semibold).monospacedDigit()).padding(.horizontal, 8).padding(.top, 8)
    }
    func seg(_ d: Double) -> String { String(format: "%.1f s", d).replacingOccurrences(of: ".", with: ",") }
    /// Solo el clip elegido, desde donde esté la línea
    func play() {
        if player.playing { player.pause(); return }
        guard let r = m.selRange else { return }
        let t = player.time; player.play(from: t < r.0 - 0.01 || t > r.0 + r.1 - 0.15 ? r.0 : t, to: r.0 + r.1)
    }

    // MARK: Velocidad fija
    func normal(_ c: Clip?) -> some View {
        let v = draft ?? (c?.speed ?? m.audio?.speed ?? 1), isClip = c != nil
        return VStack(spacing: 14) {
            Text(String(format: v < 10 ? "%.2g×" : "%.0f×", v)).font(.system(size: 34, weight: .heavy).monospacedDigit()).padding(.top, 6)
            Slider(value: Binding(get: { log10(v) }, set: { x in var n = pow(10, x); for s in [0.25, 0.5, 1, 2, 3, 5, 10] where abs(log10(s) - x) < 0.03 { n = s }; if n == 1, draft != 1 { m.haptic.selectionChanged() }; draft = n }), in: -1...(isClip ? 2 : 1)) { e in if !e, let n = draft { set(n); draft = nil } }.padding(.horizontal, 24)
            HStack(spacing: 8) { ForEach([0.3, 0.5, 1, 1.5, 2, 3, 5, 10], id: \.self) { s in Button { set(s) } label: { Text(String(format: "%g×", s)).font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity).frame(height: 36).background(abs(v - s) < 0.01 ? Color.white : .chip, in: Capsule()).foregroundStyle(abs(v - s) < 0.01 ? .black : .white) } } }.padding(.horizontal, 14).buttonStyle(.plain)
            Toggle("Mantener el tono de voz", isOn: Binding(get: { c?.keepPitch ?? m.audio?.keepPitch ?? true }, set: { v in if isClip { m.editClip { $0.keepPitch = v } } else { m.editAudio { $0.keepPitch = v } } })).font(.system(size: 14, weight: .medium)).tint(Color.acc).padding(.horizontal, 20)
            if let c, c.media.kind == .video, v < 0.995 {
                Toggle(isOn: Binding(get: { c.fluido != nil }, set: { m.fluida($0) })) {
                    VStack(alignment: .leading, spacing: 2) { Text("Cámara lenta fluida").font(.system(size: 14, weight: .medium)); Text(c.fluidoCorto ? "Al cerrar se crean los fotogramas que faltan" : "Crea los fotogramas que faltan para que no vaya a saltos").font(.system(size: 11)).foregroundStyle(.gray) }
                }.tint(Color.acc).padding(.horizontal, 20).disabled(draft != nil).accessibilityLabel("Cámara lenta fluida")
            }
        }
    }
    func set(_ s: Double) { if m.clip != nil { m.editClip { $0.speed = s; $0.curve = nil; $0.curveName = nil } } else { m.editAudio { $0.speed = s } } }

    // MARK: Plantillas: solo se ven hasta que eliges una
    func plantillas(_ c: Clip?) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
            chip("Sin curva", nil, c?.curve == nil) { m.editClip { $0.curve = nil; $0.curveName = nil } }
            ForEach(SpeedMap.presets, id: \.0) { p in chip(p.1, p.2, c?.curveName == p.0) { m.editClip { $0.curve = p.2; $0.curveName = p.0 }; pts = nil; lista = false; m.haptic.selectionChanged() } }
        }.padding(.horizontal, 16).padding(.top, 4)
    }
    func chip(_ n: String, _ p: [SpeedPoint]?, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { VStack(spacing: 5) {
            CurveShape(pts: p ?? [.init(x: 0, v: 1), .init(x: 1, v: 1)]).stroke(on ? Color.black : .acc, style: .init(lineWidth: 2.5, lineCap: .round)).padding(9).frame(maxWidth: .infinity).frame(height: 56).background(on ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 10))
            Text(n).font(.system(size: 11, weight: .semibold)).foregroundStyle(on ? .white : .gray).lineLimit(1).minimumScaleFactor(0.8)
        } }.buttonStyle(.plain).accessibilityLabel(n)
    }

    // MARK: Curva
    func cabeza(_ c: Clip) -> Double { min(1, max(0, (SpeedMap.source(c, m.localT) - c.srcStart) / max(0.01, c.srcDur))) }
    func ir(_ c: Clip, _ x: Double) { if let r = m.selRange { player.seek(r.0 + min(max(0, r.1 - 0.02), SpeedMap.out(c, c.srcStart + x * c.srcDur))) } }
    func curva(_ c: Clip, _ cv: [SpeedPoint]) -> some View {
        let h = cabeza(c), cerca = cv.indices.first { abs(cv[$0].x - h) < 0.022 }, punta = cerca == 0 || cerca == cv.count - 1
        return VStack(spacing: 10) {
            CurveEditor(pts: cv, head: h, haptic: { m.haptic.selectionChanged() }, scrub: { ir(c, $0) }, change: { pts = $0 }, commit: { cambia($0, en: $1) }).padding(.horizontal, 30)
            Button {
                var p = cv
                if let i = cerca { p.remove(at: i) } else { p.insert(SpeedPoint(x: h, v: SpeedMap.value(cv, h)), at: p.firstIndex { $0.x > h } ?? p.count) }
                m.haptic.selectionChanged(); cambia(p, en: h)
            } label: { Label(cerca == nil ? "Añadir punto" : "Quitar punto", systemImage: cerca == nil ? "plus" : "minus").font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity).frame(height: 44).background(Color.chip, in: RoundedRectangle(cornerRadius: 12)).opacity(punta ? 0.35 : 1) }.disabled(punta).padding(.horizontal, 20)
            HStack {
                Button { if let p = SpeedMap.presets.first(where: { $0.0 == c.curveName }) ?? SpeedMap.presets.last { cambia(p.2, en: h) } } label: { Label("Restablecer", systemImage: "arrow.counterclockwise") }
                Spacer()
                if c.masLento < 0.995 { Button { m.fluida(c.fluido == nil || c.fluidoCorto) } label: { Label("Fluida", systemImage: c.fluido == nil ? "circle" : c.fluidoCorto ? "arrow.triangle.2.circlepath" : "checkmark.circle.fill").foregroundStyle(c.fluido == nil ? .white : Color.acc) }.accessibilityLabel("Cámara lenta fluida"); Spacer() }
                Button { lista = true } label: { Label("Plantillas", systemImage: "square.grid.2x2") }
            }.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 26).frame(height: 30).padding(.bottom, 6)
        }.buttonStyle(.plain)
    }
    /// Guarda la curva sin perder de vista el fotograma que se estaba mirando
    func cambia(_ p: [SpeedPoint], en x: Double) {
        pts = nil
        m.editClip { $0.curve = p }
        guard let c = m.clip, let r = m.selRange else { return }
        player.time = r.0 + min(max(0, r.1 - 0.02), SpeedMap.out(c, c.srcStart + x * c.srcDur))
    }
}
struct CurveShape: Shape {
    let pts: [SpeedPoint]
    static func y(_ v: Double) -> Double { 0.5 - log10(min(10, max(0.1, v))) / 2 }
    func path(in r: CGRect) -> Path {
        var p = Path()
        for i in 0...90 { let x = Double(i) / 90, q = CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * Self.y(SpeedMap.value(pts, x))); i == 0 ? p.move(to: q) : p.addLine(to: q) }
        return p
    }
}
struct CurveEditor: View {
    let pts: [SpeedPoint], head: Double
    let haptic: () -> Void, scrub: (Double) -> Void, change: ([SpeedPoint]) -> Void, commit: ([SpeedPoint], Double) -> Void
    @State private var held: Int?
    @State private var from: SpeedPoint?       // el punto al cogerlo; nil: se está moviendo la línea
    @State private var head0 = 0.0
    @State private var on = false
    @State private var iman = false
    private func globo(_ y: Double) -> Double { y < 44 ? y + 34 : y - 34 }
    var body: some View {
        GeometryReader { g in
            let W = Double(g.size.width), H = Double(g.size.height)
            ZStack {
                Rectangle().stroke(.white.opacity(0.1), lineWidth: 1.5)
                ForEach([0.25, 0.5, 0.75], id: \.self) { y in
                    Path { p in p.move(to: .init(x: 0, y: H * y)); p.addLine(to: .init(x: W, y: H * y)) }.stroke(.white.opacity(y == 0.5 ? 0.3 : 0.12), style: .init(lineWidth: 1.5, dash: [3, 3]))
                }
                ForEach([10.0, 1, 0.1], id: \.self) { v in
                    Text(String(format: "%g×", v)).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.white.opacity(v == 1 ? 0.55 : 0.35)).frame(width: 40, alignment: .leading).position(x: 28, y: v == 10 ? 13 : v == 1 ? H / 2 - 24 : H - 13)
                }
                CurveShape(pts: pts).stroke(Color.acc, style: .init(lineWidth: 5, lineCap: .round, lineJoin: .round))
                Capsule().fill(.white.opacity(0.85)).frame(width: 4, height: H + 20).position(x: W * head, y: H / 2)
                ForEach(pts.indices, id: \.self) { i in
                    let lleno = held == i || held == nil && abs(pts[i].x - head) < 0.022
                    Circle().fill(lleno ? Color.white : Color.panel).overlay { Circle().strokeBorder(.white, lineWidth: 6) }.frame(width: held == i ? 28 : 23).position(x: W * pts[i].x, y: H * CurveShape.y(pts[i].v))
                }
                if let h = held, pts.indices.contains(h) { Text(String(format: pts[h].v == 1 ? "1×" : "%.2g×", pts[h].v)).font(.system(size: 14, weight: .heavy).monospacedDigit()).foregroundStyle(.black).padding(.horizontal, 9).padding(.vertical, 4).background(iman ? Color.acc : .white, in: Capsule()).position(x: min(W - 24, max(24, W * pts[h].x)), y: globo(H * CurveShape.y(pts[h].v))) }
            }
            .contentShape(Rectangle().inset(by: -26))
            .gesture(DragGesture(minimumDistance: 0).onChanged { e in
                if !on {      // se coge el punto que esté bajo el dedo; si no hay ninguno, se mueve la línea
                    on = true; head0 = head; iman = false
                    let sx = Double(e.startLocation.x), sy = Double(e.startLocation.y)
                    func d(_ i: Int) -> Double { let dx = pts[i].x * W - sx, dy = H * CurveShape.y(pts[i].v) - sy; return (dx * dx + dy * dy).squareRoot() }
                    if let i = pts.indices.min(by: { d($0) < d($1) }), d(i) < 30 { held = i; from = pts[i]; iman = pts[i].v == 1; haptic(); scrub(pts[i].x) } else { held = nil; from = nil }
                }
                guard let i = held, let f = from, pts.indices.contains(i) else {
                    let cerca = abs(Double(e.startLocation.x) - head0 * W) < 34
                    var x: Double = cerca ? head0 + Double(e.translation.width) / W : Double(e.location.x) / W, pega = false
                    x = min(1, max(0, x))
                    if let q = pts.first(where: { abs($0.x - x) * W < 7 }) { x = q.x; pega = true }
                    if pega != iman { iman = pega; if pega { haptic() } }
                    scrub(x); return
                }
                guard hypot(e.translation.width, e.translation.height) > 3 else { return }
                var p = pts
                let dy = Double(e.translation.height) / H * 2, lv: Double = min(1, max(-1, log10(f.v) - dy)), uno = abs(lv) < 0.055     // se ancla al llegar a 1×
                p[i].v = uno ? 1 : pow(10, lv)
                if uno != iman { iman = uno; if uno { haptic() } }
                if i > 0 && i < p.count - 1 { let nx: Double = f.x + Double(e.translation.width) / W; p[i].x = min(p[i + 1].x - 0.03, max(p[i - 1].x + 0.03, nx)) }
                change(p)
            }.onEnded { _ in
                let i = held; held = nil; on = false
                if let i, let f = from, pts.indices.contains(i), pts[i] != f { commit(pts, pts[i].x) }
                from = nil; iman = false
            })
        }
    }
}

/// Elegir de qué clip pasar los ajustes a otros
struct PastePanel: View {
    @ObservedObject var m: EditorModel
    @State private var on: Set<EditorModel.Grupo> = []
    var body: some View {
        let same = m.clip == nil || m.clip?.id == m.copiado?.id
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(EditorModel.Grupo.allCases, id: \.self) { g in
                let s = on.contains(g)
                Button { if s { on.remove(g) } else { on.insert(g) } } label: { HStack(spacing: 5) { if s { Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)) }; Text(g.rawValue) }.font(.system(size: 13, weight: .semibold)).foregroundStyle(s ? .black : .white).padding(.horizontal, 13).frame(height: 32).background(s ? Color.white : .chip, in: Capsule()) }.buttonStyle(.plain)
            } }.padding(.horizontal, 16) }
            HStack(spacing: 10) {
                boton(same ? "Elige otro clip" : "Pegar en este clip", !same && !on.isEmpty, true) { m.paste(on, all: false) }
                boton("Pegar en todos", !on.isEmpty && m.p.main.count > 1, false) { m.paste(on, all: true) }
            }.padding(.horizontal, 16)
            Text(same ? "Ajustes copiados. Toca en la línea el clip al que quieres pasarlos." : "Puedes seguir tocando clips y pegando.").font(.footnote).foregroundStyle(.gray)
        }.onAppear { if let c = m.copiado { on = Set(EditorModel.Grupo.allCases.filter { ![.encuadre, .velocidad, .volumen].contains($0) && $0.tiene(c) }) } }
    }
    func boton(_ n: String, _ ok: Bool, _ claro: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(n).font(.system(size: 15, weight: .bold)).foregroundStyle(claro && ok ? .black : .white).frame(maxWidth: .infinity).frame(height: 44).background(claro && ok ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 12)).opacity(ok ? 1 : 0.45) }.buttonStyle(.plain).disabled(!ok)
    }
}

/// Ajustes guardados por el usuario, para usarlos en cualquier proyecto
final class Guardados: ObservableObject {
    static let shared = Guardados()
    struct Uno: Codable, Hashable, Identifiable { var id = newID(); var name: String; var v: [String: Double] }
    @Published var todos: [Uno] = [] { didSet { if let d = try? JSONEncoder().encode(todos) { try? d.write(to: Self.url, options: .atomic) } } }
    private static var url: URL { Store.root.appendingPathComponent("ajustes.json") }
    init() { if let d = try? Data(contentsOf: Self.url), let t = try? JSONDecoder().decode([Uno].self, from: d) { todos = t } }
}

/// Deslizador del sistema con la pista pintada por nosotros (de color cuando ayuda a entenderlo)
struct Pista: UIViewRepresentable {
    let name: String, value: Double, range: ClosedRange<Double>, set: (Double) -> Void
    final class C: NSObject {
        var set: (Double) -> Void = { _ in }, cero = false
        @objc func ch(_ s: UISlider) {
            var v = Double(s.value); let w = Double(s.maximumValue - s.minimumValue), n = abs(v) < w * 0.018
            if n { v = 0 }; if n, !cero, s.minimumValue < 0 { UISelectionFeedbackGenerator().selectionChanged() }; cero = n; set(v)
        }
    }
    func makeCoordinator() -> C { C() }
    func makeUIView(context: Context) -> UISlider {
        let s = UISlider(); s.minimumTrackTintColor = .clear; s.maximumTrackTintColor = .clear; s.thumbTintColor = .white
        s.addTarget(context.coordinator, action: #selector(C.ch), for: .valueChanged); return s
    }
    func updateUIView(_ s: UISlider, context: Context) {
        context.coordinator.set = set; s.minimumValue = Float(range.lowerBound); s.maximumValue = Float(range.upperBound); s.accessibilityLabel = name
        if !s.isTracking { s.value = Float(min(range.upperBound, max(range.lowerBound, value))) }
    }
}
/// Nombre, número y deslizador a todo el ancho. Tocando el número se escribe; con dos toques en el nombre vuelve a cero
struct Fila: View {
    let name: String, value: Double; var range: ClosedRange<Double> = -1...1; var colors: [Color]? = nil; let set: (Double) -> Void
    @State private var pide = false
    @State private var txt = ""
    var body: some View {
        VStack(spacing: 1) {
            HStack {
                Text(name).font(.system(size: 14, weight: .medium)).contentShape(Rectangle()).onTapGesture(count: 2) { set(0) }
                Spacer()
                Button { txt = "\(Int((value * 100).rounded()))"; pide = true } label: { Text("\(Int((value * 100).rounded()))").font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(value == 0 ? .white.opacity(0.8) : Color.acc).frame(width: 46, height: 25).background(Color.chip.opacity(0.6), in: Capsule()).overlay { Capsule().stroke(.white.opacity(0.2), lineWidth: 1) } }.buttonStyle(.plain).accessibilityLabel("Valor de \(name)")
            }
            ZStack {
                Capsule().fill(LinearGradient(colors: colors ?? [.white.opacity(0.11), .white.opacity(0.11)], startPoint: .leading, endPoint: .trailing)).frame(height: 7).padding(.horizontal, 2)
                Pista(name: name, value: value, range: range, set: set)
            }.frame(height: 32)
        }.padding(.horizontal, 20).frame(height: 66)
        .alert(name, isPresented: $pide) {
            TextField("Valor", text: $txt).keyboardType(.numbersAndPunctuation)
            Button("Poner") { if let v = Double(txt.replacingOccurrences(of: ",", with: ".")) { set(min(range.upperBound, max(range.lowerBound, v / 100))) } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("De \(Int(range.lowerBound * 100)) a \(Int(range.upperBound * 100))") }
    }
}
struct AnchoButton: View {
    let name: String; var icon: String? = nil; let f: () -> Void
    var body: some View { Button(action: f) { HStack(spacing: 9) { if let icon { Image(systemName: icon) }; Text(name) }.font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity).frame(height: 44).background(Color.chip, in: RoundedRectangle(cornerRadius: 12)) }.buttonStyle(.plain).padding(.horizontal, 18) }
}

/// Pestañas como las de Edits. Sirve para un clip y para una capa de ajustes
struct AdjustPanel: View {
    @ObservedObject var m: EditorModel
    @ObservedObject private var libro = Guardados.shared
    @State private var tab = "luz"
    @State private var band = 0
    @State private var zona = 0
    @State private var canal = 0
    init(m: EditorModel) { self.m = m }
    static let tabs = [("luz", "Ajustar"), ("wb", "Equilibrio de blancos"), ("hsl", "Tono, saturación y luminosidad"), ("piel", "Piel"), ("estilo", "Estilo"), ("ruedas", "Ruedas"), ("curvas", "Curvas")]
    var body: some View {
        VStack(spacing: 0) {
            barra
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            switch tab {
            case "ruedas": ruedas
            case "curvas": curvas
            case "libro": guardados
            default:
                ScrollView { VStack(spacing: 4) {
                    if tab == "luz" { AnchoButton(name: "Selección automática", icon: "wand.and.stars") { m.auto(blancos: false) }.padding(.vertical, 6) }
                    if tab == "wb" { AnchoButton(name: "Selección automática", icon: "wand.and.stars") { m.auto(blancos: true) }.padding(.vertical, 6) }
                    filas
                    reset.padding(.top, 8).padding(.bottom, 20)
                }.padding(.top, 8) }.id(tab)
            }
        }
    }
    func val(_ k: String) -> Double { m.ajustes[k] ?? 0 }
    func put(_ k: String, _ v: Double) { m.ajusta([k: v], "aj" + k) }
    func fila(_ k: String, _ n: String, _ bi: Bool = true, _ c: [Color]? = nil) -> some View { Fila(name: n, value: val(k), range: (bi ? -1 : 0)...1, colors: c) { put(k, $0) } }
    var reset: some View { AnchoButton(name: "Restablecer ajustes") { m.ajusta(Dictionary(uniqueKeysWithValues: m.ajustes.keys.map { ($0, 0.0) }), nil) }.opacity(m.ajustes.isEmpty ? 0.4 : 1).disabled(m.ajustes.isEmpty) }
    /// ¿Hay algo tocado en esta pestaña?
    func usada(_ t: String) -> Bool {
        let p: [String] = ["luz": Self.luz, "wb": ["temp", "tinte"], "piel": ["piel"], "estilo": Self.estilo, "ruedas": ["glS", "shS", "mdS", "hiS"]][t] ?? []
        if t == "hsl" { return (0..<8).contains { b in ["h", "s", "l"].contains { val("\($0)\(b)") != 0 } } }
        if t == "curvas" { return ["cm", "cr", "cg", "cb"].contains { k in (0..<5).contains { val("\(k)\($0)") != 0 } } }
        return p.contains { val($0) != 0 }
    }
    static let luz = ["expo", "contraste", "luces", "sombras", "blancos", "negros", "viveza", "sat", "claridad"], estilo = ["nitidez", "limpia", "fade", "vineta", "grano"]
    var barra: some View {
        ScrollViewReader { r in ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 24) {
                Button { tab = "libro" } label: { VStack(spacing: 9) { Image(systemName: tab == "libro" ? "bookmark.fill" : "bookmark").font(.system(size: 16, weight: .semibold)); Rectangle().fill(tab == "libro" ? .white : .clear).frame(height: 2) }.fixedSize().foregroundStyle(tab == "libro" ? .white : .gray) }.accessibilityLabel("Guardados").id("libro")
                ForEach(Self.tabs, id: \.0) { t in
                    Button { tab = t.0; withAnimation { r.scrollTo(t.0, anchor: .center) } } label: {
                        VStack(spacing: 9) { HStack(spacing: 5) { Text(t.1).font(.system(size: 15, weight: .semibold)); if usada(t.0) { Circle().fill(Color.acc).frame(width: 5, height: 5) } }; Rectangle().fill(tab == t.0 ? .white : .clear).frame(height: 2) }.fixedSize().foregroundStyle(tab == t.0 ? .white : .gray)
                    }.accessibilityLabel(t.1).id(t.0)
                }
            }.padding(.horizontal, 20).padding(.top, 6)
        }.buttonStyle(.plain).frame(height: 38) }
    }
    @ViewBuilder var filas: some View {
        switch tab {
        case "wb":
            fila("temp", "Temperatura", true, [Color(red: 0.1, green: 0.2, blue: 1), Color(white: 0.55), Color(red: 1, green: 0.93, blue: 0.25)])
            fila("tinte", "Tinte", true, [Color(red: 0.4, green: 0.95, blue: 0.3), Color(white: 0.55), Color(red: 0.95, green: 0.25, blue: 0.95)])
        case "hsl": tonos
        case "piel":
            fila("piel", "Tono de piel", true, [Color(red: 0.93, green: 0.6, blue: 0.72), Color(red: 0.88, green: 0.68, blue: 0.56), Color(red: 0.87, green: 0.73, blue: 0.42)])
            Fila(name: "Alcance", value: m.ajustes["pielA"] ?? 0.5, range: 0.01...1) { put("pielA", max(0.01, $0)) }
            Text("Gira solo el color de la piel: hacia rosa o hacia dorado").font(.footnote).foregroundStyle(.gray)
        case "estilo": ForEach(Self.estilo, id: \.self) { k in def(k) }
        default: ForEach(Self.luz, id: \.self) { k in def(k) }
        }
    }
    @ViewBuilder func def(_ k: String) -> some View { if let d = Catalog.adjust.first(where: { $0.id == k }) { fila(k, d.name, d.bi) } }

    // MARK: Por tonos
    func color(_ b: Int, _ dh: Double = 0, _ s: Double = 0.85, _ v: Double = 0.95) -> Color { Color(hue: (Catalog.bands[b].1 / 360 + dh + 1).truncatingRemainder(dividingBy: 1), saturation: s, brightness: v) }
    @ViewBuilder var tonos: some View {
        HStack(spacing: 9) { ForEach(0..<8, id: \.self) { b in
            Button { band = b } label: {
                RoundedRectangle(cornerRadius: 9).fill(color(b)).aspectRatio(1, contentMode: .fit).padding(band == b ? 4 : 0).background(band == b ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .bottom) { if ["h", "s", "l"].contains(where: { val("\($0)\(b)") != 0 }) { Circle().fill(.white).frame(width: 5).offset(y: 9) } }
            }.buttonStyle(.plain).accessibilityLabel(Catalog.bands[b].0)
        } }.padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 14)
        fila("h\(band)", "Tono", true, [color(band, -1 / 12.0), color(band), color(band, 1 / 12.0)])
        fila("s\(band)", "Saturación", true, [color(band, 0, 0.02), color(band, 0, 0.5), color(band, 0, 1)])
        fila("l\(band)", "Luminosidad", true, [color(band, 0, 0.9, 0.12), color(band, 0, 0.85, 0.6), color(band, 0, 0.35, 1)])
    }

    // MARK: Ruedas
    static let zonas = [("Global", "glT", "glS"), ("Sombras", "shT", "shS"), ("Medios", "mdT", "mdS"), ("Luces", "hiT", "hiS")]
    var ruedas: some View {
        let z = Self.zonas[zona], s = val(z.2), t = val(z.1)
        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                VStack(spacing: 8) { ForEach(0..<4, id: \.self) { i in
                    let q = Self.zonas[i], on = zona == i
                    Button { zona = i } label: { HStack(spacing: 8) { Circle().fill(val(q.2) > 0 ? Color(hue: val(q.1), saturation: 0.4 + 0.6 * val(q.2), brightness: 1) : Color.gray.opacity(0.5)).frame(width: 13, height: 13); Text(q.0).font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize(); Spacer(minLength: 0) }.padding(.horizontal, 10).foregroundStyle(on ? .black : .white).frame(width: 104, height: 40).background(on ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 11)) }.buttonStyle(.plain).accessibilityLabel(q.0)
                } }
                GeometryReader { g in
                    let cx = Double(g.size.width) / 2, cy = Double(g.size.height) / 2, R = min(cx, cy), C = CGPoint(x: cx, y: cy), an = t * 2 * Double.pi, rr = s * (R - 6)
                    ZStack {
                        Circle().fill(AngularGradient(colors: (0...12).map { Color(hue: Double($0 % 12) / 12, saturation: 1, brightness: 1) }, center: .center))
                            .overlay { Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: R)) }.frame(width: 2 * R, height: 2 * R).position(C)
                        Circle().fill(s > 0 ? Color(hue: t, saturation: s, brightness: 1) : .white).overlay { Circle().stroke(.white, lineWidth: 4) }.frame(width: 26).shadow(color: .black.opacity(0.35), radius: 4).position(x: cx + cos(an) * rr, y: cy + sin(an) * rr)
                    }.contentShape(Circle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { e in
                        let dx = Double(e.location.x) - cx, dy = Double(e.location.y) - cy, q = min(1, (dx * dx + dy * dy).squareRoot() / (R - 6)), k: Double = q < 0.06 ? 0 : q
                        var h = atan2(dy, dx) / (2 * .pi); if h < 0 { h += 1 }
                        if k == 0, s > 0 { m.haptic.selectionChanged() }
                        m.ajusta([z.1: k == 0 ? 0 : max(0.0001, h), z.2: k], "rueda" + z.2)
                    }).accessibilityLabel("Rueda \(z.0)")
                }.padding(.leading, 14)
            }.padding(.horizontal, 18)
            reset
        }.padding(.top, 14).padding(.bottom, 10)
    }

    // MARK: Curvas
    static let canales: [(String, String, Color)] = [("cm", "Todo", .white), ("cr", "Rojo", Color(red: 0.95, green: 0.2, blue: 0.15)), ("cg", "Verde", Color(red: 0.35, green: 0.9, blue: 0.25)), ("cb", "Azul", Color(red: 0.15, green: 0.35, blue: 1))]
    var curvas: some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                VStack(spacing: 0) { ForEach(0..<4, id: \.self) { i in
                    Button { canal = i } label: {
                        ZStack {
                            if canal == i { RoundedRectangle(cornerRadius: 11).fill(.white) }
                            if i == 0 { Circle().fill(AngularGradient(colors: (0...6).map { Color(hue: Double($0 % 6) / 6, saturation: 0.75, brightness: 1) }, center: .center)).overlay { Circle().stroke(canal == 0 ? .black : .white, lineWidth: 3) }.frame(width: 24) }
                            else { Circle().fill(Self.canales[i].2).overlay { Circle().stroke(canal == i ? .black : .white, lineWidth: 3) }.frame(width: 24) }
                        }.frame(width: 42).frame(maxHeight: .infinity).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Curva " + Self.canales[i].1)
                } }.padding(4).background(Color.chip.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
                VStack(spacing: 8) {
                    ToneCurve(v: (0..<5).map { val("\(Self.canales[canal].0)\($0)") }, color: canal == 0 ? .acc : Self.canales[canal].2, haptic: { m.haptic.selectionChanged() }) { i, x in put("\(Self.canales[canal].0)\(i)", x) }.padding(.horizontal, 14).padding(.vertical, 10)
                    HStack { Text("Sombras"); Spacer(); Text("Tonos medios"); Spacer(); Text("Luces") }.font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                }
            }.padding(.horizontal, 18)
            reset
        }.padding(.top, 12).padding(.bottom, 10)
    }

    // MARK: Guardados
    var guardados: some View {
        ScrollView { VStack(spacing: 8) {
            if libro.todos.isEmpty { VStack(spacing: 8) { Image(systemName: "bookmark").font(.system(size: 28)); Text("Aquí salen los ajustes que guardes con «Guardar ajuste». Sirven en cualquier vídeo.").font(.footnote).multilineTextAlignment(.center) }.foregroundStyle(.gray).padding(.horizontal, 40).padding(.top, 50) }
            ForEach(libro.todos) { g in
                let on = m.ajustes == g.v
                HStack {
                    Button { m.ajusta(Dictionary(uniqueKeysWithValues: m.ajustes.keys.map { ($0, 0.0) }).merging(g.v) { $1 }, nil); m.haptic.selectionChanged() } label: { HStack { Text(g.name).font(.system(size: 15, weight: .semibold)); Spacer(); if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)) } }.contentShape(Rectangle()) }
                    Button { libro.todos.removeAll { $0.id == g.id } } label: { Image(systemName: "trash").font(.system(size: 14, weight: .semibold)).foregroundStyle(.gray).frame(width: 40, height: 40) }.accessibilityLabel("Eliminar \(g.name)")
                }.buttonStyle(.plain).padding(.leading, 16).padding(.trailing, 4).frame(height: 48).background(Color.chip, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 18)
            }
        }.padding(.vertical, 14) }
    }
}
/// Cinco puntos que solo suben y bajan
struct ToneCurve: View {
    let v: [Double], color: Color, haptic: () -> Void, set: (Int, Double) -> Void
    @State private var held: Int?
    @State private var from = 0.0
    static func at(_ x: Double, _ y: [Double]) -> Double {      // la misma cuenta que hace el sombreador
        let q = min(1, max(0, x)) * 4, i = min(3, Int(q)), t = q - Double(i), d1 = y[i + 1] - y[i], d0 = i > 0 ? y[i] - y[i - 1] : d1, d2 = i < 3 ? y[i + 2] - y[i + 1] : d1
        let m0 = d0 * d1 <= 0 ? 0 : 2 * d0 * d1 / (d0 + d1), m1 = d1 * d2 <= 0 ? 0 : 2 * d1 * d2 / (d1 + d2), t2 = t * t, t3 = t2 * t
        let a = y[i] * (2 * t3 - 3 * t2 + 1), b = y[i + 1] * (3 * t2 - 2 * t3)
        return a + m0 * (t3 - 2 * t2 + t) + b + m1 * (t3 - t2)
    }
    var body: some View {
        let y = v.enumerated().map { min(1, max(0, Double($0) / 4 + $1)) }
        GeometryReader { g in
            let W = Double(g.size.width), H = Double(g.size.height)
            ZStack {
                ForEach(0..<5, id: \.self) { i in Capsule().fill(.white.opacity(0.07)).frame(width: 7, height: H + 14).position(x: W * Double(i) / 4, y: H / 2) }
                Path { p in for i in 0...60 { let x = Double(i) / 60, q = CGPoint(x: W * x, y: H * (1 - Self.at(x, y))); i == 0 ? p.move(to: q) : p.addLine(to: q) } }.stroke(color, style: .init(lineWidth: 5, lineCap: .round, lineJoin: .round))
                ForEach(0..<5, id: \.self) { i in Circle().fill(.white).frame(width: held == i ? 28 : 23).position(x: W * Double(i) / 4, y: H * (1 - y[i])) }
            }
            .contentShape(Rectangle().inset(by: -20))
            .gesture(DragGesture(minimumDistance: 0).onChanged { e in
                if held == nil { held = min(4, max(0, Int((Double(e.startLocation.x) / W * 4).rounded()))); from = v[held!] }
                guard let i = held else { return }
                let b = Double(i) / 4; var n = min(1 - b, max(-b, from - Double(e.translation.height) / H))
                if abs(n) < 0.018 { n = 0; if v[i] != 0 { haptic() } }
                if n != v[i] { set(i, n) }
            }.onEnded { _ in held = nil })
        }.accessibilityLabel("Curva de color")
    }
}

struct MarcoPanel: View {
    @ObservedObject var baker: Baker
    let on: MarcoUse?; let set: (MarcoUse?, String?) -> Void
    init(baker: Baker, on: MarcoUse?, set: @escaping (MarcoUse?, String?) -> Void) { self.baker = baker; self.on = on; self.set = set }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { LazyHStack(spacing: 9) {
            Thumb(image: nil, name: "Ninguno", on: on == nil, size: 76) { set(nil, nil) }
            ForEach(Catalog.marcos, id: \.id) { d in
                Thumb(image: baker.img["m" + d.id], name: d.name, on: on?.id == d.id, size: 76) { var f = on ?? MarcoUse(id: d.id); f.id = d.id; f.color = d.color; set(f, nil) }
                    .onAppear { baker.ask("m" + d.id) { Renderer.shared.marco($0, MarcoUse(id: d.id, color: d.color), 0) } }
            }
        }.padding(.horizontal, 16) }.frame(height: 102)
        if let f = on, let d = Catalog.marcos.first(where: { $0.id == f.id }) { ScrollView { controls(f, d.st, d.text).padding(.bottom, 10) } }
    }
    func put(_ key: String?, _ f: MarcoUse, _ g: (inout MarcoUse) -> Void) { var x = f; g(&x); set(x, key) }
    @ViewBuilder func controls(_ f: MarcoUse, _ st: Double, _ text: Bool) -> some View {
        VStack(spacing: 2) {
            Swatches(on: f.color) { c in put("mc", f) { $0.color = c } }
            Row(name: "Grosor", value: f.grosor, reset: 0.3) { v in put("mg", f) { $0.grosor = v } }
            Row(name: "Esquinas", value: f.esquinas, reset: 0) { v in put("me", f) { $0.esquinas = v } }
            if st < 9 { Row(name: "Sombra", value: f.sombra, reset: 0) { v in put("ms", f) { $0.sombra = v } } }
            if st >= 6 && st < 9 { Row(name: "Irregular", value: f.irr, reset: 0.5) { v in put("mi", f) { $0.irr = v } } }
            if text {
                TextField("Texto del borde", text: Binding(get: { f.texto }, set: { v in put("mt", f) { $0.texto = String(v.prefix(24)) } }))
                    .font(.system(size: 14, weight: .semibold)).textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.done)
                    .padding(.horizontal, 12).frame(height: 38).background(Color.chip, in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 16).padding(.vertical, 4)
            }
            if st >= 6 {
                HStack(spacing: 8) {
                    BigButton(icon: "dice", name: "Variar") { put(nil, f) { $0.semilla = ($0.semilla + 1) % 60 } }
                    if st < 9 { BigButton(icon: "film.stack", name: "Borde vivo", on: f.vivo) { put(nil, f) { $0.vivo.toggle() } } }
                }.padding(.horizontal, 16).padding(.vertical, 6)
            }
        }
    }
}

struct FilterPanel: View {
    @ObservedObject var baker: Baker
    let on: FilterUse?; let set: (FilterUse?, String?) -> Void
    @State private var cat = ""
    @State private var luts: [String] = []
    init(baker: Baker, on: FilterUse?, set: @escaping (FilterUse?, String?) -> Void) { self.baker = baker; self.on = on; self.set = set }
    var body: some View {
        Chips(items: ([""] + Filtros.cats + ["LUT"]).map { ($0, $0.isEmpty ? "Todos" : $0 == "LUT" ? "Mis LUT" : $0) }, on: cat) { cat = $0 }
        ScrollView(.horizontal, showsIndicators: false) { LazyHStack(spacing: 9) {
            Thumb(image: baker.img["base"], name: "Original", on: on == nil, size: 76) { set(nil, nil) }.onAppear { baker.ask("base") { $0 } }
            if cat == "LUT" {
                Thumb(image: nil, name: "Importar .cube", on: false, size: 76) { Archivos.elegir([UTType(filenameExtension: "cube") ?? .data, .data]) { u in let to = Renderer.lutDir.appendingPathComponent(u.lastPathComponent); try? FileManager.default.removeItem(at: to); try? FileManager.default.copyItem(at: u, to: to); scan() } }.overlay(alignment: .top) { Image(systemName: "plus").font(.title2).padding(.top, 25).allowsHitTesting(false) }
                ForEach(luts, id: \.self) { l in Thumb(image: baker.img[l], name: String(l.dropFirst(4).dropLast(5)), on: on?.id == l, size: 76) { set(FilterUse(id: l), nil) }.onAppear { baker.ask(l) { Renderer.shared.filter($0, FilterUse(id: l)) } } }
            } else {
                ForEach(Filtros.all.filter { cat.isEmpty || $0.cat == cat }) { f in Thumb(image: baker.img[f.id], name: f.name, on: on?.id == f.id, size: 76) { set(FilterUse(id: f.id, luz: f.cat == "Recetas" ? nil : 0.5), nil) }.onAppear { baker.ask(f.id) { Renderer.shared.filter($0, FilterUse(id: f.id)) } } }
            }
        }.padding(.horizontal, 16) }.frame(height: 102)
        .onAppear { scan() }
        if let f = on {
            ScrollView { VStack(spacing: 2) {
                Row(name: "Intensidad", value: f.k) { var x = f; x.k = $0; set(x, "fk") }
                if let d = Filtros.def(f.id) {
                    if d.cat != "Recetas" { Row(name: "Cuidar luces", value: f.luz ?? 0) { var x = f; x.luz = $0; set(x, "fl") } }
                    if d.sub != nil { Row(name: "Carácter", value: f.car ?? 0, range: -1...1, show: { String(format: "%+.1f", $0 * 6) }, reset: 0) { var x = f; x.car = $0; set(x, "fc") } }
                    if d.cal == true { Row(name: "Calidez", value: f.cal ?? 0, range: -1...1, show: { String(format: "%+.1f", $0 * 6) }, reset: 0) { var x = f; x.cal = $0; set(x, "fw") } }
                }
            }.padding(.bottom, 8) }
        }
    }
    func scan() { luts = ((try? FileManager.default.contentsOfDirectory(atPath: Renderer.lutDir.path)) ?? []).filter { $0.lowercased().hasSuffix(".cube") }.sorted().map { "lut:" + $0 } }
}

/// Uno a la vez por familia. «Controles» abre los ajustes finos del elegido.
struct EffectPanel: View {
    @ObservedObject var baker: Baker
    let film: Bool
    let on: [FXUse]; let set: ([FXUse], String?) -> Void
    let son: EditorModel?       // en un clip: para llevar el sonido de la VX1000 en los controles del look
    @State private var cat = ""
    @State private var fine = false
    init(baker: Baker, film: Bool, on: [FXUse], son: EditorModel? = nil, set: @escaping ([FXUse], String?) -> Void) { self.baker = baker; self.film = film; self.on = on; self.son = son; self.set = set }
    var body: some View {
        let cats = film ? Catalog.filmCats : Catalog.fxCats, now = cat.isEmpty ? (on.last.flatMap { Catalog.fxDef($0.id)?.cat }.flatMap { cats.contains($0) ? $0 : nil } ?? cats[0]) : cat
        let def = on.last.flatMap { Catalog.fxDef($0.id) }, params = def.map { Catalog.params($0) } ?? []
        if fine, let f = on.last, let d = def { controls(f, d, params) } else {
            Chips(items: cats.map { ($0, $0) }, on: now) { cat = $0 }
            ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
                Thumb(image: nil, name: "Ninguno", on: on.isEmpty) { set([], nil) }
                ForEach(Catalog.fx.filter { $0.cat == now }) { f in
                    let sel = on.contains { $0.id == f.id }
                    Thumb(image: baker.img[f.id], name: f.name, on: sel) {
                        if sel { if !Catalog.params(f).isEmpty { fine = true } } else { set([FXUse(id: f.id, k: f.kind == .simple ? 0.6 : 1)], nil) }
                    }.onAppear { baker.ask(f.id) { Renderer.shared.effect($0, FXUse(id: f.id, k: f.kind == .simple ? 0.75 : 1), ["destello": 0.04, "golpe": 0.03, "latido": 0.25, "parpadeo": 0.1][f.id] ?? 0.37) } }
                }
            }.padding(.horizontal, 16).padding(.bottom, 10) }
            if let f = on.last {
                HStack(spacing: 0) {
                    Row(name: def?.kind == .simple ? (def?.name ?? "") : "Intensidad", value: f.k) { var x = f; x.k = $0; set([x], "fxk") }
                    if !params.isEmpty { Button { fine = true } label: { Label("Controles", systemImage: "slider.horizontal.3").font(.system(size: 12, weight: .bold)).foregroundStyle(.black).padding(.horizontal, 11).frame(height: 32).background(.white, in: Capsule()) }.padding(.trailing, 14) }
                }
                if def?.kind == .simple { Row(name: "Velocidad", value: f.speed, range: 0.2...3, show: { String(format: "%.1f×", $0) }, reset: 1) { var x = f; x.speed = $0; set([x], "fxv") } }
            }
        }
    }
    func controls(_ f: FXUse, _ d: FXDef, _ ps: [FXParam]) -> some View {
        func val(_ k: String) -> Double { f.p?[k] ?? d.v[k] ?? 0 }
        func put(_ k: String, _ v: Double) { var x = f; var p = x.p ?? [:]; p[k] = v; x.p = p; set([x], "fp" + k) }
        var groups: [String] = []; for p in ps where !groups.contains(p.group) { groups.append(p.group) }
        return VStack(spacing: 4) {
            HStack {
                Button { fine = false } label: { Label("Volver", systemImage: "chevron.left").font(.system(size: 13, weight: .semibold)) }
                Spacer(); Text(d.name).font(.system(size: 13, weight: .bold)); Spacer()
                Button("Restaurar") { var x = f; x.p = nil; x.k = 1; set([x], nil) }.font(.system(size: 13, weight: .semibold)).foregroundStyle(f.p == nil ? .gray : Color.acc)
            }.padding(.horizontal, 16).frame(height: 30)
            ScrollView { VStack(spacing: 2) {
                Row(name: "Intensidad", value: f.k) { var x = f; x.k = $0; set([x], "fxk") }
                if d.kind == .film {
                    head("Tipo de película"); Chips(items: Catalog.stocks, on: val("tono")) { put("tono", $0) }
                    head("Marco"); Chips(items: Catalog.gates, on: val("marco")) { put("marco", $0) }
                }
                if d.kind == .vx, let m = son, let c = m.clip, c.media.kind == .video, c.media.hasAudio {
                    head("Sonido")
                    Toggle("Sonido VX1000", isOn: Binding(get: { m.clip?.vxSon != nil }, set: { m.sonidoVX($0 ? SonidoVX() : nil, todos: m.enTodos) })).font(.system(size: 13, weight: .medium)).tint(Color.acc).padding(.horizontal, 16).frame(height: 40)
                    if c.vxSon != nil { SonidoVXPanel(m: m, soloMandos: true) }
                }
                if d.kind == .vx { head("Cuadro"); Chips(items: [(0.0, "Completo"), (1.0, "4:3")], on: val("cuatro") > 0.5 ? 1.0 : 0.0) { put("cuatro", $0) } }
                ForEach(groups, id: \.self) { g in
                    head(g)
                    ForEach(ps.filter { $0.group == g }, id: \.id) { p in
                        Row(name: p.name, value: val(p.id), range: p.lo...p.hi, show: { p.id == "fps" ? "\(Int($0)) fps" : p.id == "tam" ? String(format: "%.1f", $0) : "\(Int(($0 * 100).rounded()))" }, reset: d.v[p.id] ?? 0) { put(p.id, $0) }
                    }
                }
            }.padding(.bottom, 16) }
        }
    }
    func head(_ s: String) -> some View { Text(s).font(.system(size: 11, weight: .bold)).foregroundStyle(.gray).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 10) }
}

struct TransitionPanel: View {
    @ObservedObject var m: EditorModel
    @ObservedObject var baker: Baker
    @State private var pick = ""
    var body: some View {
        let t = m.clip?.trans, tope = self.tope, cat = pick.isEmpty ? (Catalog.trans.first { $0.id == t?.id }?.cat ?? "Cine") : pick
        Chips(items: Catalog.transCats.map { ($0, $0) }, on: cat) { pick = $0 }
        ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
            Thumb(image: nil, name: "Ninguno", on: t == nil) { m.editClip { $0.trans = nil } }
            ForEach(Catalog.trans.filter { cat.isEmpty || $0.cat == cat }) { f in
                Thumb(image: baker.img["t" + f.id], name: f.name, on: t?.id == f.id) { m.editClip { $0.trans = TransUse(id: f.id, dur: min(tope, f.cat == "Fugas" ? max(1, t?.dur ?? 1) : t?.dur ?? 0.5)) }; play() }
                    .onAppear { baker.ask("t" + f.id) { b in Renderer.shared.transitionPreview(f.id, b, Baker.sample(0.72), f.cat == "Fugas" ? 0.36 : 0.45) ?? b } }
            }
        }.padding(.horizontal, 16).padding(.bottom, 10) }
        if let t { Row(name: "Duración", value: min(t.dur, tope), range: 0.1...tope, show: { String(format: "%.1f s", $0) }) { v in m.player.pause(); m.editClip("td") { $0.trans?.dur = (v * 20).rounded() / 20 }; play() } }
    }
    private var i: Int? { guard case .trans(let id)? = m.sel, let i = m.p.main.firstIndex(where: { $0.id == id }), i + 1 < m.p.main.count else { return nil }; return i }
    /// No puede comerse más de medio clip
    var tope: Double { guard let i else { return 2 }; return max(0.2, min(2, min(m.p.main[i].dur, m.p.main[i + 1].dur) / 2)) }
    /// Enseña la transición en cuanto el montaje esté listo
    func play() {
        m.show { guard m.panel == .transition, let i else { return nil }; let s = max(0, m.p.mainStarts()[i + 1] - 0.5); return (s, s + 1 + m.p.transDur(i)) }
    }
}

struct AnimPanel: View {
    @ObservedObject var m: EditorModel
    @State private var tab = 0
    var use: AnimUse? { let a = [m.clip?.animIn ?? m.text?.animIn, m.clip?.animOut ?? m.text?.animOut, m.clip?.animLoop ?? m.text?.animLoop]; return a[tab] }
    func set(_ u: AnimUse?, _ k: String? = nil) {
        if m.clip != nil { m.editClip(k) { c in if tab == 0 { c.animIn = u } else if tab == 1 { c.animOut = u } else { c.animLoop = u } } }
        else { m.editText(k) { c in if tab == 0 { c.animIn = u } else if tab == 1 { c.animOut = u } else { c.animLoop = u } } }
    }
    var body: some View {
        let isText = m.text != nil, list = tab == 2 ? Anim.loops + (isText ? Anim.textLoops : []) : Anim.inOut + (isText ? Anim.textOnly : [])
        Picker("", selection: $tab) { Text("Entrada").tag(0); Text("Salida").tag(1); Text("Bucle").tag(2) }.pickerStyle(.segmented).padding(.horizontal, 40)
        ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            chip("Ninguna", use == nil) { set(nil) }
            ForEach(list, id: \.0) { a in chip(a.1, use?.id == a.0) { set(AnimUse(id: a.0, dur: use?.dur ?? (tab == 2 ? 1.2 : 0.5))); play() } }
        }.padding(.horizontal, 16) }
        if let u = use { Row(name: tab == 2 ? "Ritmo" : "Duración", value: u.dur, range: 0.1...(tab == 2 ? 4 : max(0.3, min(3, (m.selRange?.1 ?? 3)))), show: { String(format: "%.1f s", $0) }) { set(AnimUse(id: u.id, dur: $0), "ad") } }
    }
    func chip(_ n: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(n).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(on ? .black : .white).frame(maxWidth: .infinity).frame(height: 38).background(on ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 9)) }.buttonStyle(.plain)
    }
    func play() {
        guard let r = m.selRange else { return }
        let s = tab == 1 ? max(r.0, r.0 + r.1 - 1) : r.0
        m.player.play(from: s, to: s + (tab == 2 ? 2 : 1.1))
    }
}

struct CutoutPanel: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        let k = m.clip?.cut, photoCut = m.clip?.media.kind == .photo && m.clip?.reversedFrom != nil, isVideo = m.clip?.media.kind == .video
        HStack(spacing: 8) {
            BigButton(icon: "person.fill", name: "Persona", on: k?.mode == "persona") { m.cutout("persona") }
            BigButton(icon: "wand.and.stars", name: "Automático", on: k?.mode == "objeto") { m.cutout("objeto") }
            if isVideo { BigButton(icon: "hand.tap.fill", name: "Elegir tocando", on: m.tapSubject) { m.tapSubject.toggle() } }
            BigButton(icon: "arrow.uturn.backward", name: "Quitar") { m.removeCutout() }.opacity(k != nil || photoCut ? 1 : 0.35)
        }.padding(.horizontal, 14)
        if let k {
            Chips(items: [("no", "Sin borde"), ("liso", "Pegatina"), ("doble", "Línea"), ("sombra", "Sombra"), ("neon", "Halo")], on: k.stroke) { s in m.editClip { $0.cut?.stroke = s } }
            if k.stroke != "no" {
                Row(name: "Grosor", value: k.strokeW) { v in m.editClip("sw") { $0.cut?.strokeW = v } }
                if k.stroke != "sombra" { Swatches(on: k.strokeColor) { c in m.editClip("sc") { $0.cut?.strokeColor = c } } }
            } else { Toggle("Quitar al sujeto y dejar el fondo", isOn: Binding(get: { k.invert }, set: { v in m.editClip { $0.cut?.invert = v } })).font(.system(size: 13, weight: .medium)).tint(Color.acc).padding(.horizontal, 20) }
        } else { Text("Detrás se verá el clip de debajo o el fondo del lienzo. Se calcula en el iPhone, sin subir nada.").font(.footnote).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.top, 8) }
    }
}
struct ChromaPanel: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        let k = m.clip?.chroma
        HStack(spacing: 8) {
            BigButton(icon: "eyedropper", name: "Elegir color", on: m.picking) { m.picking.toggle() }
            BigButton(icon: "square.fill", name: "Verde") { m.editClip { var c = $0.chroma ?? ChromaUse(); c.color = RGBA(0.1, 0.75, 0.2); $0.chroma = c } }
            BigButton(icon: "square.fill", name: "Azul") { m.editClip { var c = $0.chroma ?? ChromaUse(); c.color = RGBA(0.1, 0.25, 0.85); $0.chroma = c } }
            BigButton(icon: "nosign", name: "Quitar") { m.editClip { $0.chroma = nil }; m.picking = false }
        }.padding(.horizontal, 14)
        if let k {
            HStack { Text("Color quitado").font(.system(size: 13, weight: .medium)); RoundedRectangle(cornerRadius: 6).fill(Color(k.color)).frame(width: 40, height: 22); Spacer() }.padding(.horizontal, 16)
            Row(name: "Alcance", value: k.tol) { v in m.editClip("ct") { $0.chroma?.tol = v } }
            Row(name: "Suavidad", value: k.soft) { v in m.editClip("cs") { $0.chroma?.soft = v } }
            Row(name: "Reflejos", value: k.spill) { v in m.editClip("cp") { $0.chroma?.spill = v } }
        }
    }
}
struct MaskPanel: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        let k = m.clip?.mask
        HStack(spacing: 6) {
            BigButton(icon: "nosign", name: "Ninguna", on: k == nil) { m.editClip { $0.mask = nil } }
            ForEach(Catalog.masks, id: \.0) { x in BigButton(icon: x.2, name: x.1, on: k?.id == x.0) { m.editClip { var n = $0.mask ?? MaskUse(id: x.0); n.id = x.0; if x.0 == "circulo" { n.h = n.w * ($0.aspect) }; $0.mask = n } } }
        }.padding(.horizontal, 10)
        if let k {
            Row(name: "Difuminar", value: k.feather) { v in m.editClip("mf") { $0.mask?.feather = v } }
            if k.id != "linea" { Row(name: k.id == "espejo" ? "Alto" : "Ancho", value: k.id == "espejo" ? k.h : k.w, range: 0.05...2) { v in m.editClip("mw") { if k.id == "espejo" { $0.mask?.h = v } else { $0.mask?.w = v } } } }
            HStack { Toggle("Al revés", isOn: Binding(get: { k.invert }, set: { v in m.editClip { $0.mask?.invert = v } })).font(.system(size: 13, weight: .medium)).tint(Color.acc).fixedSize(); Spacer(); if k.id == "rect" { Slider(value: Binding(get: { k.round }, set: { v in m.editClip("mr") { $0.mask?.round = v } })).frame(width: 130); Text("Esquinas").font(.footnote).foregroundStyle(.gray) } }.padding(.horizontal, 16)
        }
        Text("Muévela, gírala y agrándala con los dedos sobre el vídeo").font(.system(size: 11)).foregroundStyle(.gray)
    }
}

struct TextPanel: View {
    @ObservedObject var m: EditorModel
    @State private var tab = "estilo"
    @State private var fcat = ""
    @FocusState private var focus: Bool
    var body: some View {
        let x = m.text ?? TextItem(), s = x.style
        TextField("Escribe aquí", text: Binding(get: { x.text }, set: { m.setText($0) }), axis: .vertical).lineLimit(1...3).font(.system(size: 16)).focused($focus).padding(.horizontal, 14).padding(.vertical, 9).background(Color.chip, in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 14)
            .onAppear { if m.newTextFocus { m.newTextFocus = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focus = true } }; if x.caption { tab = "sub" } }
            .onChange(of: focus) { _, f in m.typing = f }.onDisappear { m.typing = false }
            .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Hecho") { focus = false }.foregroundStyle(Color.acc) } }
        if !m.typing {
        Chips(items: (x.caption ? [("sub", "Plantillas"), ("marca", "Palabra activa")] : [("estilo", "Estilos")]) + [("fuente", "Fuente"), ("color", "Color"), ("borde", "Contorno"), ("fondo", "Fondo"), ("sombra", "Sombra"), ("espacio", "Espaciado")], on: tab) { tab = $0; focus = false }
        ScrollView { VStack(spacing: 4) { inner(x, s) }.padding(.top, 2) }
        }
    }
    @ViewBuilder func inner(_ x: TextItem, _ s: TextStyle) -> some View {
        switch tab {
        case "estilo", "sub":
            let l = x.caption ? Catalog.captionPresets() : Catalog.textPresets()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) { ForEach(l, id: \.0) { p in
                Button { m.editStyle { let z = $0.size; $0 = p.1; if !x.caption { $0.size = max(z, p.1.size) } } } label: { StyleSample(s: p.1, name: p.0, cap: x.caption) }.buttonStyle(.plain)
            } }.padding(.horizontal, 14)
        case "marca":
            Chips(items: [("no", "Nada"), ("color", "Color"), ("caja", "Caja"), ("salto", "Salto"), ("revelar", "Aparecen"), ("una", "Una a una")], on: s.hl) { v in m.editStyle { $0.hl = v } }
            HStack { Text("Letra").font(.footnote).foregroundStyle(.gray).frame(width: 44); Swatches(on: s.hlText) { c in m.editStyle("hc") { $0.hlText = c } } }.padding(.leading, 12)
            if s.hl == "caja" { HStack { Text("Caja").font(.footnote).foregroundStyle(.gray).frame(width: 44); Swatches(on: s.hlColor) { c in m.editStyle("hb") { $0.hlColor = c } } }.padding(.leading, 12) }
        case "fuente":
            Chips(items: ([""] + Catalog.fontCats).map { ($0, $0.isEmpty ? "Todas" : $0) }, on: fcat) { fcat = $0 }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) { ForEach(Catalog.fonts.filter { fcat.isEmpty || $0.2 == fcat }, id: \.0) { f in
                let on = s.font == f.0
                Button { m.editStyle { $0.font = f.0 } } label: { Text(f.1).font(.custom(f.0, fixedSize: 16)).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 6).foregroundStyle(on ? .black : .white).frame(maxWidth: .infinity).frame(height: 42).background(on ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 9)) }.buttonStyle(.plain)
            } }.padding(.horizontal, 14)
        case "color":
            Swatches(on: s.color) { c in m.editStyle("tc") { $0.color = c } }
            Row(name: "Tamaño", value: s.size, range: 0.02...0.3, show: { "\(Int($0 * 1000))" }) { v in m.editStyle("ts") { $0.size = v } }
            Toggle("Mayúsculas", isOn: Binding(get: { s.upper }, set: { v in m.editStyle { $0.upper = v } })).font(.system(size: 13, weight: .medium)).tint(Color.acc).padding(.horizontal, 16)
        case "borde":
            Row(name: "Grosor", value: s.strokeW) { v in m.editStyle("bw") { $0.strokeW = v } }
            Swatches(on: s.strokeColor) { c in m.editStyle("bc") { $0.strokeColor = c; if $0.strokeW < 0.05 { $0.strokeW = 0.5 } } }
        case "fondo":
            Swatches(on: s.bg, clear: true) { c in m.editStyle("fc") { let a = $0.bg.a; $0.bg = c; if c.a > 0.5, a > 0.02 { $0.bg.a = a } } }
            Row(name: "Opacidad", value: s.bg.a) { v in m.editStyle("fa") { if $0.bg.a < 0.01 { $0.bg = .black }; $0.bg.a = v } }
            Row(name: "Esquinas", value: s.bgRound) { v in m.editStyle("fr") { $0.bgRound = v } }
            Toggle("Ajustar a cada línea", isOn: Binding(get: { s.bgPerLine }, set: { v in m.editStyle { $0.bgPerLine = v } })).font(.system(size: 13, weight: .medium)).tint(Color.acc).padding(.horizontal, 16)
        case "sombra":
            Row(name: "Sombra", value: s.shadow, reset: 0) { v in m.editStyle("ss") { $0.shadow = v } }
            Row(name: "Resplandor", value: s.glow, reset: 0) { v in m.editStyle("sg") { $0.glow = v } }
            Swatches(on: s.shadowColor) { c in m.editStyle("scol") { $0.shadowColor = c } }
        default:
            HStack(spacing: 8) { ForEach([(0, "text.alignleft"), (1, "text.aligncenter"), (2, "text.alignright")], id: \.0) { a in Button { m.editStyle { $0.align = a.0 } } label: { Image(systemName: a.1).foregroundStyle(s.align == a.0 ? .black : .white).frame(maxWidth: .infinity).frame(height: 36).background(s.align == a.0 ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 9)) } } }.padding(.horizontal, 16)
            Row(name: "Letras", value: s.spacing, range: -0.1...0.6, reset: 0) { v in m.editStyle("el") { $0.spacing = v } }
            Row(name: "Líneas", value: s.lineGap, range: 0.6...2, reset: 1) { v in m.editStyle("eg") { $0.lineGap = v } }
            Row(name: "Ancho", value: s.maxW, range: 0.3...1) { v in m.editStyle("ew") { $0.maxW = v } }
        }
    }
}
/// La muestra se pinta con el mismo motor que el vídeo: lo que ves es lo que sale
struct StyleSample: View {
    let s: TextStyle, name: String; var cap = false
    @State private var img: UIImage?
    var body: some View {
        VStack(spacing: 3) {
            ZStack { Color(red: 0.25, green: 0.28, blue: 0.32); if let img { Image(uiImage: img).resizable().scaledToFit().padding(3) } }.frame(height: 48).clipShape(RoundedRectangle(cornerRadius: 9))
            Text(name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.gray)
        }.task {
            guard img == nil else { return }
            var x = TextItem(); x.style = s; x.style.size = min(0.13, max(0.1, s.size * 1.3)); x.text = cap ? "Así se ve" : "Hola"; x.caption = cap; x.dur = 3
            if cap { x.words = [.init(s: "Así", t: 0, d: 0.3), .init(s: "se", t: 0.4, d: 0.2), .init(s: "ve", t: 1.4, d: 0.4)]; if s.hl == "una" { x.style.size = 0.16 } }
            let y = x
            img = await Task.detached { () -> UIImage? in
                let z = CGSize(width: 480, height: 480)
                guard let l = TextRender.shared.layer(y, at: 1.2, canvas: z) else { return nil }
                return Renderer.shared.cg(l.cropped(to: CGRect(x: 30, y: 160, width: 420, height: 160))).map { UIImage(cgImage: $0) }
            }.value
        }
    }
}

struct CaptionPanel: View {
    @ObservedObject var m: EditorModel
    @AppStorage("subIdioma") private var loc = "es-ES"
    @AppStorage("subLargo") private var chars = 22.0
    @State private var style = 1
    @State private var langs: [(String, String)] = []
    var body: some View {
        let ps = Catalog.captionPresets()
        HStack { Text("Idioma").font(.system(size: 13, weight: .medium)); Spacer(); Picker("", selection: $loc) { ForEach(langs, id: \.0) { Text($0.1).tag($0.0) } }.tint(.white) }.padding(.horizontal, 16).onAppear { langs = Media.locales(); if langs.isEmpty { langs = [("es-ES", "Español")] } }
        Row(name: "Por línea", value: chars, range: 8...44, show: { "\(Int($0))" }) { chars = $0.rounded() }
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(ps.indices, id: \.self) { i in Button { style = i } label: { StyleSample(s: ps[i].1, name: ps[i].0, cap: true).frame(width: 106).overlay(alignment: .top) { RoundedRectangle(cornerRadius: 9).stroke(style == i ? Color.white : .clear, lineWidth: 2.5).frame(height: 48) } }.buttonStyle(.plain) } }.padding(.horizontal, 16).padding(.vertical, 3) }.frame(height: 74)
        Button { m.makeCaptions(loc, Int(chars), ps[style].1) } label: { Text(m.p.texts.contains { $0.caption } ? "Volver a crear" : "Crear subtítulos").font(.system(size: 15, weight: .bold)).foregroundStyle(.black).frame(maxWidth: .infinity).frame(height: 44).background(.white, in: RoundedRectangle(cornerRadius: 11)) }.padding(.horizontal, 16)
    }
}

struct VoicePanel: View {
    @ObservedObject var m: EditorModel
    @State private var rec: AVAudioRecorder?
    @State private var t0 = 0.0
    @State private var url: URL?
    @State private var lvl: [CGFloat] = []
    let tick = Timer.publish(every: 0.06, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 2) { ForEach(Array(lvl.suffix(70).enumerated()), id: \.offset) { Capsule().fill(Color.acc).frame(width: 2.5, height: max(3, $1 * 40)) } }.frame(height: 42)
            Button { rec == nil ? start() : stop() } label: { ZStack { Circle().stroke(.white, lineWidth: 4).frame(width: 66); RoundedRectangle(cornerRadius: rec == nil ? 27 : 7).fill(.red).frame(width: rec == nil ? 54 : 28, height: rec == nil ? 54 : 28) } }.animation(.snappy, value: rec == nil).accessibilityLabel(rec == nil ? "Grabar" : "Parar")
            Text(rec == nil ? "Graba mientras se reproduce el vídeo. Mejor con auriculares." : "Grabando…").font(.footnote).foregroundStyle(.gray)
        }.padding(.top, 4)
        .onReceive(tick) { _ in if let r = rec { r.updateMeters(); lvl.append(CGFloat(pow(10, Double(r.averagePower(forChannel: 0)) / 28))); if m.time >= m.p.duration - 0.05, m.p.duration > 0.1, !m.player.playing, r.currentTime > 0.5, t0 < m.p.duration - 0.3 { stop() } } }
        .onDisappear { if rec != nil { stop() } }
    }
    func start() {
        AVAudioApplication.requestRecordPermission { ok in DispatchQueue.main.async {
            guard ok else { m.toast = "Activa el micrófono para PipsVids en Ajustes del iPhone"; return }
            let s = AVAudioSession.sharedInstance(); try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP]); try? s.setActive(true)
            let u = m.dir.appendingPathComponent("grab-" + newID() + ".m4a")
            guard let r = try? AVAudioRecorder(url: u, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 160000]) else { return }
            r.isMeteringEnabled = true; r.record(); rec = r; url = u; t0 = m.time; lvl = []
            if m.time < m.p.duration - 0.3 { m.player.play(recording: true) }
        } }
    }
    func stop() {
        guard let r = rec, let u = url else { return }
        let d = r.currentTime; r.stop(); rec = nil; m.player.pause()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        if d > 0.2 { m.addAudio(file: u.lastPathComponent, name: "Voz", kind: "voz", dur: d, at: t0) }
    }
}
struct VoiceFXPanel: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        let on = m.clip?.voiceFX ?? m.audio?.voiceFX, enh = m.clip?.enhance ?? m.audio?.enhance ?? false
        ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            BigButton(icon: "nosign", name: "Ninguno", on: on == nil) { m.treatVoice(nil, enh) }
            ForEach(Catalog.voices, id: \.0) { v in BigButton(icon: v.2, name: v.1, on: on == v.0) { m.treatVoice(v.0, enh) } }
        }.padding(.horizontal, 14) }
    }
}
/// El sonido se rehace al soltar el control, y suena un trozo para oír el cambio
struct SonidoVXPanel: View {
    @ObservedObject var m: EditorModel
    var soloMandos = false          // dentro de los controles del look, donde ya hay un interruptor
    @State private var b: SonidoVX?
    var body: some View {
        if let v = b ?? m.clip?.vxSon {
            fila(soloMandos ? "Fuerza" : "Intensidad", v.k, 0.2, 1.6) { var x = v; x.k = $0; b = x }
            fila("Golpes", v.golpe, 0, 1) { var x = v; x.golpe = $0; b = x }
            if !soloMandos { BigButton(icon: "nosign", name: "Quitar") { b = nil; m.sonidoVX(nil, todos: m.enTodos) }.padding(.horizontal, 16) }
        } else {
            BigButton(icon: "waveform", name: "Poner el sonido VX1000") { m.sonidoVX(SonidoVX(), todos: m.enTodos) { suena() } }.padding(.horizontal, 16).padding(.top, 6)
            Text("Más cuerpo y los golpes delante, sin subir el volumen. No cambia la imagen.").font(.footnote).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.top, 6)
        }
    }
    func fila(_ n: String, _ v: Double, _ lo: Double, _ hi: Double, _ set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(n).font(.system(size: 13, weight: .medium)).frame(width: 82, alignment: .leading)
            Slider(value: Binding(get: { v }, set: { set($0) }), in: lo...hi) { e in if !e, let x = b { m.sonidoVX(x, todos: m.enTodos) { b = nil; suena() } } }.tint(.white).accessibilityLabel(n)
            Text("\(Int((v * 100).rounded()))").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(.gray).frame(width: 46, alignment: .trailing)
        }.padding(.horizontal, 16).frame(height: 40)
    }
    func suena() { m.show { guard m.panel == .sonidoVX || m.panel == .film, let r = m.selRange else { return nil }; let t = m.time < r.0 || m.time > r.0 + r.1 - 0.5 ? r.0 : m.time; return (t, min(r.0 + r.1, t + 4)) } }
}
struct AudioPanel: View {
    @ObservedObject var m: EditorModel
    @State private var video = false
    var body: some View {
        HStack(spacing: 8) {
            BigButton(icon: "folder.fill", name: "Archivos") { Archivos.elegir([.audio, .movie, .data]) { m.importAudio($0) } }
            BigButton(icon: "film", name: "De un vídeo") { video = true }
            BigButton(icon: "speaker.wave.3.fill", name: "Sonidos") { m.panel = .sfx }
            BigButton(icon: "mic.fill", name: "Grabar voz") { m.panel = .voice }
        }.padding(.horizontal, 14)
        Text("Añade canciones guardadas en Archivos o el sonido de cualquier vídeo de tu galería.").font(.footnote).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.top, 10)
        .fullScreenCover(isPresented: $video) { MediaPicker(limit: 1, images: false) { u in video = false; if let f = u.first { m.importAudio(f) } }.ignoresSafeArea() }
    }
}
struct SFXPanel: View {
    @ObservedObject var m: EditorModel
    @State private var cat = "Analógico"
    @State private var pl: AVAudioPlayer?
    var body: some View {
        Chips(items: Catalog.sfxCats.map { ($0, $0) }, on: cat) { cat = $0 }
        ScrollView { LazyVStack(spacing: 6) { ForEach(Catalog.sfx.filter { $0.2 == cat }, id: \.0) { s in
            HStack(spacing: 12) {
                Button { play(s.0) } label: { HStack(spacing: 12) { Image(systemName: "play.fill").font(.system(size: 13)).frame(width: 36, height: 36).background(Color(K.audio), in: RoundedRectangle(cornerRadius: 8)); Text(s.1).font(.system(size: 14, weight: .semibold)); Spacer() } }
                Button { m.addSFX(s.0, s.1) } label: { Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(.black).frame(width: 34, height: 34).background(.white, in: Circle()) }.accessibilityLabel("Añadir \(s.1)")
            }.padding(.horizontal, 12).frame(height: 50).background(Color.chip, in: RoundedRectangle(cornerRadius: 11))
        } }.padding(.horizontal, 14).buttonStyle(.plain) }
    }
    func play(_ id: String) { try? AVAudioSession.sharedInstance().setCategory(.playback); if let u = Bundle.main.url(forResource: "sfx_" + id, withExtension: "m4a") { pl = try? AVAudioPlayer(contentsOf: u); pl?.play() } }
}
struct StickerPanel: View {
    @ObservedObject var m: EditorModel
    @State private var own = ""
    @State private var pick = false
    static let set = "😂 🥹 😍 🤩 😎 🥳 😭 😱 🤯 😡 🥺 😴 🤔 🙄 😈 💀 👻 🤡 💩 👀 👏 🙌 👍 👎 🤝 🙏 💪 👉 👈 👆 👇 ✌️ 🤟 🫶 ❤️ 🧡 💛 💚 💙 💜 🖤 💔 💯 🔥 ✨ ⭐️ 🌟 💥 💫 💦 🎉 🎊 🎈 🎁 🏆 🥇 ⚽️ 🏀 🎮 🎧 🎵 🎬 📸 💡 💰 💸 📈 📉 🚀 ✈️ 🚗 🏠 🌍 🌴 🌊 🌈 ☀️ 🌙 ⚡️ ❄️ 🌹 🌸 🍕 🍔 🍿 🍦 🍩 ☕️ 🍺 🍷 🐶 🐱 🦊 🐼 🦄 🐸 ✅ ❌ ⚠️ ❓ ❗️ ➡️ ⬅️ ⬆️ ⬇️ 🔴 🟢 🔵 🆕 🔔 📍 🔗 ⏰ 👑 💎".split(separator: " ").map(String.init)
    var body: some View {
        HStack(spacing: 8) {
            TextField("Cualquier emoji", text: $own).padding(.horizontal, 12).frame(height: 38).background(Color.chip, in: RoundedRectangle(cornerRadius: 10)).onSubmit { if !own.isEmpty { m.addSticker(own); own = "" } }
            Button { pick = true } label: { Label("Foto", systemImage: "photo").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 38).background(Color.chip, in: RoundedRectangle(cornerRadius: 10)) }
        }.padding(.horizontal, 14)
        ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 10) { ForEach(Self.set, id: \.self) { e in Button { m.addSticker(e) } label: { Text(e).font(.system(size: 34)) } } }.padding(.horizontal, 12).padding(.top, 4) }
        .fullScreenCover(isPresented: $pick) { MediaPicker(limit: 1, videos: false) { u in pick = false; if !u.isEmpty { m.importURLs(u, overlay: true) } }.ignoresSafeArea() }
    }
}
struct CanvasPanel: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        HStack(spacing: 8) { ForEach(Canvas.ratios, id: \.0) { r in
            let on = m.p.canvas.ratio == r.0, h: CGFloat = r.1 < 1 ? 26 : 26 / min(1.9, r.1)
            Button { m.edit { $0.canvas.ratio = r.0 } } label: { VStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).stroke(lineWidth: 2).frame(width: min(30, h * r.1), height: h).frame(height: 28); Text(r.0).font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7) }.foregroundStyle(on ? .black : .white).frame(maxWidth: .infinity).frame(height: 62).background(on ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 10)) }.buttonStyle(.plain)
        } }.padding(.horizontal, 12)
        Chips(items: [("color", "Fondo de color"), ("borroso", "Fondo borroso")], on: m.p.canvas.bg) { b in m.edit { $0.canvas.bg = b } }.padding(.top, 6)
        if m.p.canvas.bg == "color" { Swatches(on: m.p.canvas.color) { c in m.edit("cc") { $0.canvas.color = c } } } else { Row(name: "Desenfoque", value: m.p.canvas.blur) { v in m.edit("cb") { $0.canvas.blur = v } } }
    }
}
struct TTSPanel: View {
    @ObservedObject var m: EditorModel
    @AppStorage("ttsVoz") private var voice = ""
    @State private var rate = 0.5
    @State private var pitch = 1.0
    @State private var list: [AVSpeechSynthesisVoice] = []
    var body: some View {
        ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) { ForEach(list, id: \.identifier) { v in
            let on = voice == v.identifier
            Button { voice = v.identifier } label: { VStack(spacing: 2) { Text(v.name).font(.system(size: 12, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7); Text(v.language).font(.system(size: 10)).opacity(0.6) }.foregroundStyle(on ? .black : .white).frame(maxWidth: .infinity).frame(height: 44).background(on ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 9)) }.buttonStyle(.plain)
        } }.padding(.horizontal, 14) }.onAppear { list = Media.voices(); if !list.contains(where: { $0.identifier == voice }) { voice = list.first?.identifier ?? "" } }
        Row(name: "Velocidad", value: rate, range: 0.35...0.65, show: { String(format: "%.1f×", $0 / 0.5) }) { rate = $0 }
        Row(name: "Tono", value: pitch, range: 0.5...2, show: { String(format: "%.1f", $0) }) { pitch = $0 }
        Button { if let x = m.text { m.speak(x.text, voice, Float(rate), Float(pitch)) } } label: { Text("Crear voz").font(.system(size: 15, weight: .bold)).foregroundStyle(.black).frame(maxWidth: .infinity).frame(height: 42).background(.white, in: RoundedRectangle(cornerRadius: 11)) }.padding(.horizontal, 16).padding(.bottom, 8)
    }
}
