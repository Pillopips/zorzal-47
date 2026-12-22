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
        case .stickers: return "Stickers"; case .canvas: return "Formato y fondo"; case .beats: return "Ritmo"; case .kfEase: return "Curva del movimiento"; case .slip: return "Deslizar contenido"; case .marco: return "Marco del clip"; case .marcoTodo: return "Marco del vídeo"; case .tts: return "Leer en voz alta"
        }
    }
    var height: CGFloat {
        switch self {
        case .volume: return 196; case .opacity, .slip: return 112; case .kfEase, .beats: return 130; case .adjust, .layerAdjust: return 284; case .marco, .marcoTodo: return 330; case .filters, .layerFilters: return 346
        case .effects, .layerEffects, .film, .layerFilm, .transition: return 366; case .speed: return 330; case .textEdit, .captionStyle: return 330; case .anim, .cutout, .chroma, .mask: return 270; case .captions: return 290
        case .sfx, .stickers, .tts: return 330; default: return 230
        }
    }
    var keepsTimeline: Bool { [.volume, .opacity, .slip, .kfEase, .beats].contains(self) }
    var showsTransport: Bool { true }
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
    @MainActor func setup(_ m: EditorModel) {
        guard !started else { return }; started = true
        let p = m.p, d = m.dir, t = m.time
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
    @State private var allOn = false
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Text(panel.title).font(.system(size: 14, weight: .bold))
                HStack {
                    if let f = applyAll { Button { f(); allOn = true; m.haptic.selectionChanged() } label: { HStack(spacing: 6) { Image(systemName: allOn ? "checkmark.circle.fill" : "circle"); Text("En todos") }.font(.system(size: 12, weight: .medium)).foregroundStyle(.gray) } }
                    Spacer()
                    Button { m.panel = nil; m.picking = false; m.tapSubject = false } label: { Image(systemName: "checkmark").font(.system(size: 17, weight: .heavy)).frame(width: 44, height: 36) }.accessibilityLabel("Hecho")
                }
            }.padding(.leading, 16).padding(.trailing, 6).padding(.top, 6)
            content
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .onAppear { baker.setup(m) }
        .onChange(of: m.p) { _, _ in if allOn { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { allOn = false } } }
    }
    static func analog(_ f: FXUse) -> Bool { Catalog.fxDef(f.id).map { Catalog.filmCats.contains($0.cat) } ?? false }
    /// «Aplicar a todos los clips» donde tiene sentido
    var applyAll: (() -> Void)? {
        guard let c = m.clip, m.p.main.count > 1, case .overlay? = m.sel else {
            guard let c = m.clip, m.p.main.count > 1 else { return nil }
            func all(_ f: @escaping (inout Clip) -> Void) -> () -> Void { { m.edit { q in for i in q.main.indices { f(&q.main[i]) } } } }
            switch panel {
            case .adjust: return all { $0.adjust = c.adjust }
            case .filters: return all { $0.filter = c.filter }
            case .marco: return all { $0.marco = c.marco }
            case .effects, .film: return all { $0.fx = c.fx }
            case .transition: return { m.edit { q in for i in q.main.indices.dropLast() { q.main[i].trans = c.trans } } }
            case .volume: return all { if $0.kfs.isEmpty { $0.volume = c.volume } }
            case .anim: return all { $0.animIn = c.animIn; $0.animOut = c.animOut; $0.animLoop = c.animLoop }
            default: return nil
            }
        }
        _ = c; return nil
    }
    @ViewBuilder var content: some View {
        switch panel {
        case .volume: VolumePanel(m: m)
        case .speed: SpeedPanel(m: m)
        case .adjust: AdjustPanel(values: m.clip?.adjust ?? [:]) { k, v in m.editClip("aj" + k) { if v == 0 { $0.adjust[k] = nil } else { $0.adjust[k] = v } } } reset: { m.editClip { $0.adjust = [:] } }
        case .layerAdjust: AdjustPanel(values: m.layerFX?.adjust ?? [:]) { k, v in m.editLayer("aj" + k) { if v == 0 { $0.adjust[k] = nil } else { $0.adjust[k] = v } } } reset: { m.editLayer { $0.adjust = [:] } }
        case .filters: FilterPanel(baker: baker, on: m.clip?.filter) { f, k in m.editClip(k) { $0.filter = f } }
        case .layerFilters: FilterPanel(baker: baker, on: m.layerFX?.filter) { f, k in
            if m.layerFX != nil { if let f { m.editLayer(k) { $0.filter = f } } else { m.delete() } } else if let f { m.addLayer(LayerFX(kind: "filtro", filter: f)) } }
        case .effects, .film:
            EffectPanel(baker: baker, film: panel == .film, on: (m.clip?.fx ?? []).filter { Self.analog($0) == (panel == .film) }) { f, k in
                m.editClip(k) { c in
                    let other = c.fx.filter { Self.analog($0) != (panel == .film) }
                    c.fx = panel == .film ? other + f : f + other      // la película va siempre al final: se «filma» lo que ya hay
                }
            }.id(panel)
        case .layerEffects, .layerFilm:
            EffectPanel(baker: baker, film: panel == .layerFilm, on: m.layerFX?.fx.map { [$0] } ?? []) { f, k in
                if m.layerFX != nil { if let x = f.last { m.editLayer(k) { $0.fx = x } } else { m.delete() } } else if let x = f.last { m.addLayer(LayerFX(kind: "efecto", fx: x)) }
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

struct SpeedPanel: View {
    @ObservedObject var m: EditorModel
    @State private var tab = 0
    @State private var draft: Double?
    @State private var pts: [SpeedPoint]?
    var body: some View {
        let isClip = m.clip != nil, c = m.clip, v = draft ?? (c?.speed ?? m.audio?.speed ?? 1)
        VStack(spacing: 10) {
            if isClip { Picker("", selection: $tab) { Text("Normal").tag(0); Text("Curva").tag(1) }.pickerStyle(.segmented).padding(.horizontal, 60).colorScheme(.dark) }
            if tab == 0 || !isClip {
                Text(String(format: v < 10 ? "%.2g×" : "%.0f×", v)).font(.system(size: 30, weight: .heavy).monospacedDigit())
                Slider(value: Binding(get: { log10(v) }, set: { x in var n = pow(10, x); for s in [0.25, 0.5, 1, 2, 3, 5, 10] where abs(log10(s) - x) < 0.03 { n = s }; draft = n }), in: -1...(isClip ? 2 : 1)) { e in if !e, let n = draft { set(n); draft = nil } }.padding(.horizontal, 24)
                HStack(spacing: 8) { ForEach([0.3, 0.5, 1, 1.5, 2, 3, 5, 10], id: \.self) { s in Button { set(s) } label: { Text(String(format: "%g×", s)).font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity).frame(height: 34).background(abs(v - s) < 0.01 ? Color.white : .chip, in: Capsule()).foregroundStyle(abs(v - s) < 0.01 ? .black : .white) } } }.padding(.horizontal, 14).buttonStyle(.plain)
                Toggle("Mantener el tono de voz", isOn: Binding(get: { c?.keepPitch ?? m.audio?.keepPitch ?? true }, set: { v in if isClip { m.editClip { $0.keepPitch = v } } else { m.editAudio { $0.keepPitch = v } } })).font(.system(size: 13, weight: .medium)).tint(Color.acc).padding(.horizontal, 20)
                if let r = m.selRange { Text("Dura \(String(format: "%.1f", r.1)) s").font(.footnote).foregroundStyle(.gray) }
            } else {
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) {
                    curveChip("Sin curva", nil, c?.curve == nil) { m.editClip { $0.curve = nil; $0.curveName = nil } }
                    ForEach(SpeedMap.presets, id: \.0) { p in curveChip(p.1, p.2, c?.curveName == p.0) { m.editClip { $0.curve = p.2; $0.curveName = p.0 } } }
                }.padding(.horizontal, 14) }.frame(height: 72)
                if let cv = pts ?? c?.curve {
                    CurveEditor(pts: cv, head: head(c), change: { pts = $0 }, commit: { p in m.editClip { $0.curve = p }; pts = nil }).frame(height: 128).padding(.horizontal, 16)
                } else { Text("Elige una curva y mueve sus puntos").font(.footnote).foregroundStyle(.gray).frame(height: 100) }
            }
        }.onAppear { if m.clip?.curve != nil { tab = 1 } }
    }
    func head(_ c: Clip?) -> Double { guard let c else { return 0 }; return (SpeedMap.source(c, m.localT) - c.srcStart) / max(0.01, c.srcDur) }
    func set(_ s: Double) { if m.clip != nil { m.editClip { $0.speed = s; $0.curve = nil; $0.curveName = nil } } else { m.editAudio { $0.speed = s } } }
    func curveChip(_ n: String, _ p: [SpeedPoint]?, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { VStack(spacing: 4) {
            CurveShape(pts: p ?? [.init(x: 0, v: 1), .init(x: 1, v: 1)]).stroke(on ? Color.black : .acc, style: .init(lineWidth: 2, lineCap: .round)).padding(7).frame(width: 62, height: 44).background(on ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 9))
            Text(n).font(.system(size: 10, weight: .semibold)).foregroundStyle(on ? .white : .gray)
        } }.buttonStyle(.plain)
    }
}
struct CurveShape: Shape {
    let pts: [SpeedPoint]
    static func y(_ v: Double) -> Double { 0.5 - log10(min(10, max(0.1, v))) / 2 }
    func path(in r: CGRect) -> Path {
        var p = Path()
        for i in 0...60 { let x = Double(i) / 60, q = CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * Self.y(SpeedMap.value(pts, x))); i == 0 ? p.move(to: q) : p.addLine(to: q) }
        return p
    }
}
struct CurveEditor: View {
    let pts: [SpeedPoint], head: Double; let change: ([SpeedPoint]) -> Void, commit: ([SpeedPoint]) -> Void
    @State private var held: Int?
    var body: some View {
        GeometryReader { g in
            let s = g.size
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.ebg)
                ForEach([10.0, 1, 0.1], id: \.self) { v in
                    Path { p in let y = s.height * CurveShape.y(v); p.move(to: .init(x: 0, y: y)); p.addLine(to: .init(x: s.width, y: y)) }.stroke(.white.opacity(v == 1 ? 0.25 : 0.08), style: .init(lineWidth: 1, dash: [4, 4]))
                    Text(String(format: "%g×", v)).font(.system(size: 9, weight: .semibold)).foregroundStyle(.gray).position(x: 16, y: min(s.height - 8, max(8, s.height * CurveShape.y(v) + (v == 0.1 ? -8 : 8))))
                }
                CurveShape(pts: pts).stroke(Color.acc, style: .init(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                Rectangle().fill(.white.opacity(0.7)).frame(width: 1.5).position(x: s.width * head, y: s.height / 2)
                ForEach(pts.indices, id: \.self) { i in
                    Circle().fill(held == i ? Color.acc : .white).frame(width: held == i ? 20 : 14).position(x: s.width * pts[i].x, y: s.height * CurveShape.y(pts[i].v))
                }
                if let h = held, pts.indices.contains(h) { Text(String(format: "%.1f×", pts[h].v)).font(.system(size: 13, weight: .heavy)).padding(5).background(.black.opacity(0.7), in: Capsule()).position(x: s.width / 2, y: 14) }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { e in
                var p = pts
                if held == nil {
                    let i = p.indices.min { abs(p[$0].x * s.width - e.startLocation.x) < abs(p[$1].x * s.width - e.startLocation.x) }!
                    if abs(p[i].x * s.width - e.startLocation.x) < 24 { held = i } else {   // en un hueco: punto nuevo
                        let x = e.startLocation.x / s.width; let n = SpeedPoint(x: x, v: SpeedMap.value(p, x)); let k = p.firstIndex { $0.x > x } ?? p.count; p.insert(n, at: k); held = k
                    }
                }
                guard let i = held, p.indices.contains(i) else { return }
                p[i].v = min(10, max(0.1, pow(10, (0.5 - e.location.y / s.height) * 2)))
                if i > 0 && i < p.count - 1 { p[i].x = min(p[i + 1].x - 0.03, max(p[i - 1].x + 0.03, e.location.x / s.width)) }
                change(p)
            }.onEnded { e in
                var p = pts
                if let i = held, i > 0, i < p.count - 1, e.location.y < -30 || e.location.y > s.height + 30 { p.remove(at: i) }   // sacarlo fuera lo borra
                held = nil; commit(p)
            })
        }
    }
}

struct AdjustPanel: View {
    let values: [String: Double]; let set: (String, Double) -> Void, reset: () -> Void
    @State private var id = "expo"
    @State private var tab = 0
    @State private var band = 1
    @State private var zona = 0
    init(values: [String: Double], set: @escaping (String, Double) -> Void, reset: @escaping () -> Void) { self.values = values; self.set = set; self.reset = reset }
    var body: some View {
        Chips(items: [(0, "Luz y color"), (1, "Por tonos"), (2, "Piel"), (3, "Dividido")], on: tab) { tab = $0 }
        switch tab {
        case 1: tones
        case 2: skin
        case 3: split
        default: basic
        }
    }
    func val(_ k: String, _ d: Double = 0) -> Double { values[k] ?? d }
    @ViewBuilder var skin: some View {
        HueRow(name: "Tono de piel", value: val("piel"), range: -1...1, colors: [Color(red: 0.93, green: 0.6, blue: 0.72), Color(red: 0.88, green: 0.68, blue: 0.56), Color(red: 0.87, green: 0.73, blue: 0.42)], reset: 0) { set("piel", $0) }.padding(.top, 10)
        Row(name: "Alcance", value: val("pielA", 0.5), range: 0.01...1, reset: 0.5) { set("pielA", $0) }
        Text("Gira solo el color de la piel: hacia rosa o hacia dorado").font(.footnote).foregroundStyle(.gray).padding(.top, 6)
    }
    func zoneColor(_ i: Int) -> Color { let q = Catalog.split[i]; return val(q.2) > 0 ? Color(hue: val(q.1, q.3), saturation: 0.85, brightness: 0.95) : Color.gray.opacity(0.5) }
    @ViewBuilder var split: some View {
        let z = Catalog.split[zona]
        HStack(spacing: 8) { ForEach(0..<3, id: \.self) { i in
            Button { zona = i } label: {
                HStack(spacing: 7) { Circle().fill(zoneColor(i)).frame(width: 11, height: 11); Text(Catalog.split[i].0) }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(zona == i ? .black : .white).frame(maxWidth: .infinity).frame(height: 36)
                    .background(zona == i ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
        } }.padding(.horizontal, 16).padding(.top, 8)
        HueRow(name: "Tono", value: val(z.1, z.3), range: 0.002...0.998, colors: (0...12).map { Color(hue: Double($0) / 12, saturation: 0.85, brightness: 0.95) }, show: { "\(Int($0 * 360))°" }) { set(z.1, $0) }
        Row(name: "Intensidad", value: val(z.2), reset: 0) { set(z.2, $0) }
    }
    func dot(_ i: Int) -> some View {
        let c = Color(hue: Catalog.bands[i].1 / 360, saturation: 0.8, brightness: 0.95), used = val("h\(i)") != 0 || val("s\(i)") != 0 || val("l\(i)") != 0
        return Button { band = i } label: {
            VStack(spacing: 5) {
                Circle().fill(c).frame(width: 28, height: 28).overlay { if band == i { Circle().stroke(.white, lineWidth: 2.5).padding(-4) } }
                Circle().fill(used ? Color.white : .clear).frame(width: 4, height: 4)
            }.frame(maxWidth: .infinity).frame(height: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(Catalog.bands[i].0)
    }
    @ViewBuilder var tones: some View {
        HStack(spacing: 0) { ForEach(0..<8, id: \.self) { dot($0) } }.padding(.horizontal, 10)
        let h = Catalog.bands[band].1 / 360 + 1
        HueRow(name: "Matiz", value: val("h\(band)"), range: -1...1, colors: [-1.0, 0, 1].map { Color(hue: (h + $0 / 12).truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 0.95) }, reset: 0) { set("h\(band)", $0) }
        Row(name: "Saturación", value: val("s\(band)"), range: -1...1, reset: 0) { set("s\(band)", $0) }
        Row(name: "Luminosidad", value: val("l\(band)"), range: -1...1, reset: 0) { set("l\(band)", $0) }
    }
    @ViewBuilder var basic: some View {
        let d = Catalog.adjust.first { $0.id == id }!, v = values[id] ?? 0
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 4) {
            Button(action: reset) { VStack(spacing: 6) { Image(systemName: "arrow.counterclockwise").font(.system(size: 17)).frame(width: 46, height: 46); Text("Quitar").font(.system(size: 10, weight: .medium)) } }.frame(width: 66)
            ForEach(Catalog.adjust, id: \.id) { a in
                let on = a.id == id, x = values[a.id] ?? 0
                Button { id = a.id } label: { VStack(spacing: 6) {
                    ZStack { Circle().fill(on ? Color.white : .chip); if x != 0 { Text("\(Int((x * 100).rounded()))").font(.system(size: 13, weight: .bold).monospacedDigit()) } else { Image(systemName: a.icon).font(.system(size: 17, weight: .medium)) } }.foregroundStyle(on ? .black : x != 0 ? Color.acc : .white).frame(width: 46, height: 46)
                    Text(a.name).font(.system(size: 10, weight: .medium)).foregroundStyle(on ? .white : .gray)
                } }.frame(width: 70)
            }
        }.padding(.horizontal, 8).buttonStyle(.plain) }.frame(height: 74)
        Row(name: d.name, value: v, range: (d.bi ? -1 : 0)...1, reset: 0) { set(id, $0) }.padding(.top, 8)
    }
}

/// Deslizador con la banda de colores detrás
struct HueRow: View {
    let name: String; let value: Double; let range: ClosedRange<Double>; let colors: [Color]; var show: (Double) -> String = { "\(Int(($0 * 100).rounded()))" }; var reset: Double? = nil; let set: (Double) -> Void
    var body: some View {
        ZStack {
            HStack(spacing: 12) {
                Color.clear.frame(width: 82, height: 1)
                LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing).frame(height: 5).clipShape(Capsule())
                Color.clear.frame(width: 46, height: 1)
            }.padding(.horizontal, 16)
            Row(name: name, value: value, range: range, show: show, reset: reset, bar: .clear, set: set)
        }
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
    @State private var importing = false
    @State private var luts: [String] = []
    init(baker: Baker, on: FilterUse?, set: @escaping (FilterUse?, String?) -> Void) { self.baker = baker; self.on = on; self.set = set }
    var body: some View {
        Chips(items: ([""] + Filtros.cats + ["LUT"]).map { ($0, $0.isEmpty ? "Todos" : $0 == "LUT" ? "Mis LUT" : $0) }, on: cat) { cat = $0 }
        ScrollView(.horizontal, showsIndicators: false) { LazyHStack(spacing: 9) {
            Thumb(image: baker.img["base"], name: "Original", on: on == nil, size: 76) { set(nil, nil) }.onAppear { baker.ask("base") { $0 } }
            if cat == "LUT" {
                Thumb(image: nil, name: "Importar .cube", on: false, size: 76) { importing = true }.overlay(alignment: .top) { Image(systemName: "plus").font(.title2).padding(.top, 25).allowsHitTesting(false) }
                ForEach(luts, id: \.self) { l in Thumb(image: baker.img[l], name: String(l.dropFirst(4).dropLast(5)), on: on?.id == l, size: 76) { set(FilterUse(id: l), nil) }.onAppear { baker.ask(l) { Renderer.shared.filter($0, FilterUse(id: l)) } } }
            } else {
                ForEach(Filtros.all.filter { cat.isEmpty || $0.cat == cat }) { f in Thumb(image: baker.img[f.id], name: f.name, on: on?.id == f.id, size: 76) { set(FilterUse(id: f.id, luz: f.cat == "Recetas" ? nil : 0.5), nil) }.onAppear { baker.ask(f.id) { Renderer.shared.filter($0, FilterUse(id: f.id)) } } }
            }
        }.padding(.horizontal, 16) }.frame(height: 102)
        .onAppear { scan() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "cube") ?? .data, .data]) { r in
            guard case .success(let u) = r else { return }
            let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
            let to = Renderer.lutDir.appendingPathComponent(u.lastPathComponent); try? FileManager.default.removeItem(at: to); try? FileManager.default.copyItem(at: u, to: to); scan()
        }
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
    @State private var cat = ""
    @State private var fine = false
    init(baker: Baker, film: Bool, on: [FXUse], set: @escaping ([FXUse], String?) -> Void) { self.baker = baker; self.film = film; self.on = on; self.set = set }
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
        let t = m.clip?.trans, cat = pick.isEmpty ? (Catalog.trans.first { $0.id == t?.id }?.cat ?? "Cine") : pick
        Chips(items: Catalog.transCats.map { ($0, $0) }, on: cat) { pick = $0 }
        ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
            Thumb(image: nil, name: "Ninguno", on: t == nil) { m.editClip { $0.trans = nil } }
            ForEach(Catalog.trans.filter { cat.isEmpty || $0.cat == cat }) { f in
                Thumb(image: baker.img["t" + f.id], name: f.name, on: t?.id == f.id) { m.editClip { $0.trans = TransUse(id: f.id, dur: f.cat == "Fugas" ? max(1, t?.dur ?? 1) : t?.dur ?? 0.5) }; play() }
                    .onAppear { baker.ask("t" + f.id) { b in Renderer.shared.transitionPreview(f.id, b, Baker.sample(0.72), f.cat == "Fugas" ? 0.36 : 0.45) ?? b } }
            }
        }.padding(.horizontal, 16).padding(.bottom, 10) }
        if let t { Row(name: "Duración", value: t.dur, range: 0.1...2, show: { String(format: "%.1f s", $0) }) { v in m.editClip("td") { $0.trans?.dur = v } } }
    }
    /// Enseña la transición recién elegida
    func play() {
        guard case .trans(let id)? = m.sel, let i = m.p.main.firstIndex(where: { $0.id == id }), i + 1 < m.p.main.count else { return }
        let s = max(0, m.p.mainStarts()[i + 1] - 0.5), e = s + 1 + m.p.transDur(i)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { m.player.seek(s); m.player.play(); DispatchQueue.main.asyncAfter(deadline: .now() + (e - s)) { if m.panel == .transition { m.player.pause() } } }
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
        m.player.seek(s); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { m.player.play(); DispatchQueue.main.asyncAfter(deadline: .now() + (tab == 2 ? 2 : 1.1)) { if m.panel == .anim { m.player.pause() } } }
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
struct AudioPanel: View {
    @ObservedObject var m: EditorModel
    @State private var file = false
    @State private var video = false
    var body: some View {
        HStack(spacing: 8) {
            BigButton(icon: "folder.fill", name: "Archivos") { file = true }
            BigButton(icon: "film", name: "De un vídeo") { video = true }
            BigButton(icon: "speaker.wave.3.fill", name: "Sonidos") { m.panel = .sfx }
            BigButton(icon: "mic.fill", name: "Grabar voz") { m.panel = .voice }
        }.padding(.horizontal, 14)
        Text("Añade canciones guardadas en Archivos o el sonido de cualquier vídeo de tu galería.").font(.footnote).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.top, 10)
        .fileImporter(isPresented: $file, allowedContentTypes: [.audio, .movie]) { if case .success(let u) = $0 { m.importAudio(u) } }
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
