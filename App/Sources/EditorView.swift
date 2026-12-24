import SwiftUI
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers

extension Color {
    static let ebg = Color(K.bg), panel = Color(red: 0.102, green: 0.118, blue: 0.137), chip = Color(red: 0.16, green: 0.18, blue: 0.2), acc = Color(K.yellow)
    init(_ c: RGBA) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a) }
}
func clock(_ t: Double, _ frames: Int? = nil) -> String {
    let s = max(0, t), i = Int(s + 1e-6)
    if let f = frames { return String(format: "%02d:%02d", i, Int(((s - Double(i)) * Double(f)).rounded(.down))) }
    return String(format: "%02d:%02d", i / 60, i % 60)
}

// MARK: - Selector de Fotos (no pide permiso)

struct MediaPicker: UIViewControllerRepresentable {
    var limit = 0, images = true, videos = true
    var done: ([URL]) -> Void
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var c = PHPickerConfiguration(photoLibrary: .shared())
        c.selectionLimit = limit; c.selection = limit == 1 ? .default : .ordered; c.preferredAssetRepresentationMode = .current
        c.filter = .any(of: (images ? [.images] : []) + (videos ? [.videos] : []))
        let v = PHPickerViewController(configuration: c); v.delegate = context.coordinator; v.overrideUserInterfaceStyle = .dark; return v
    }
    func updateUIViewController(_ v: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> C { C(done) }
    final class C: NSObject, PHPickerViewControllerDelegate {
        let done: ([URL]) -> Void; init(_ d: @escaping ([URL]) -> Void) { done = d }
        func picker(_ p: PHPickerViewController, didFinishPicking r: [PHPickerResult]) {
            p.isEditing = false
            guard !r.isEmpty else { done([]); return }
            let hud = UIActivityIndicatorView(style: .large); hud.color = .white; hud.backgroundColor = UIColor.black.withAlphaComponent(0.5); hud.frame = p.view.bounds; hud.startAnimating(); p.view.addSubview(hud)
            Task {
                var o: [URL] = []
                for x in r { if let u = await Self.load(x.itemProvider) { o.append(u) } }
                await MainActor.run { self.done(o) }
            }
        }
        static func load(_ i: NSItemProvider) async -> URL? {
            let t = i.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .movie) ?? false } ?? i.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) ?? false }
            guard let t else { return nil }
            return await withCheckedContinuation { c in
                _ = i.loadFileRepresentation(forTypeIdentifier: t) { u, _ in
                    guard let u else { c.resume(returning: nil); return }
                    let to = FileManager.default.temporaryDirectory.appendingPathComponent(newID() + "." + u.pathExtension)
                    do { try FileManager.default.moveItem(at: u, to: to); c.resume(returning: to) } catch { do { try FileManager.default.copyItem(at: u, to: to); c.resume(returning: to) } catch { c.resume(returning: nil) } }
                }
            }
        }
    }
}

// MARK: - Selector de Archivos

/// El del sistema, pidiendo una copia: funciona igual con la app instalada por Sideloadly y baja de iCloud lo que haga falta
final class Archivos: NSObject, UIDocumentPickerDelegate {
    private static var vivo: Archivos?
    private let f: (URL?) -> Void
    private init(_ f: @escaping (URL?) -> Void) { self.f = f }
    @MainActor static func elegir(_ t: [UTType], _ f: @escaping (URL) -> Void) { ensena(UIDocumentPickerViewController(forOpeningContentTypes: t, asCopy: true)) { if let u = $0 { f(u) } } }
    /// Mueve un archivo ya hecho a donde se elija. `f` dice si se ha guardado
    @MainActor static func guardar(_ u: URL, _ f: @escaping (Bool) -> Void) { ensena(UIDocumentPickerViewController(forExporting: [u], asCopy: false)) { f($0 != nil) } }
    @MainActor private static func ensena(_ v: UIDocumentPickerViewController, _ f: @escaping (URL?) -> Void) {
        let d = Archivos(f)
        vivo = d; v.delegate = d; v.allowsMultipleSelection = false; v.shouldShowFileExtensions = true; v.overrideUserInterfaceStyle = .dark
        let w = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        var top = (w.first { $0.isKeyWindow } ?? w.first)?.rootViewController
        while let n = top?.presentedViewController, !n.isBeingDismissed { top = n }
        top?.present(v, animated: true)
    }
    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt u: [URL]) { Self.vivo = nil; f(u.first) }
    func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { Self.vivo = nil; f(nil) }
}

// MARK: - Vista previa con gestos

struct Preview: UIViewRepresentable {
    let m: EditorModel
    func makeUIView(context: Context) -> PreviewUIView { PreviewUIView(m) }
    func updateUIView(_ v: PreviewUIView, context: Context) {}
}
final class PreviewUIView: UIView, UIGestureRecognizerDelegate {
    let m: EditorModel
    private var x0 = Xform(), mask0 = MaskUse(id: ""), acc = Xform(), active = 0
    init(_ m: EditorModel) {
        self.m = m; super.init(frame: .zero); layer.addSublayer(m.player.layer); clipsToBounds = true
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned)), pin = UIPinchGestureRecognizer(target: self, action: #selector(pinched)), rot = UIRotationGestureRecognizer(target: self, action: #selector(rotated))
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped)), dbl = UITapGestureRecognizer(target: self, action: #selector(doubled)); dbl.numberOfTapsRequired = 2
        for g in [pan, pin, rot, tap, dbl] as [UIGestureRecognizer] { g.delegate = self; addGestureRecognizer(g) }
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() { super.layoutSubviews(); CATransaction.begin(); CATransaction.setDisableActions(true); m.player.layer.frame = bounds; CATransaction.commit() }
    func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { !(a is UITapGestureRecognizer) && !(b is UITapGestureRecognizer) }
    private var onMask: Bool { m.panel == .mask && m.clip?.mask != nil }
    private func begin(_ g: UIGestureRecognizer) {
        if active == 0 {
            m.player.pause()
            if m.xf == nil, m.borrador == nil, let h = m.hit(uv(g)) { m.sel = h }
            x0 = m.xf ?? Xform(); acc = Xform(); mask0 = m.clip?.mask ?? MaskUse(id: "")
        }
        active += 1
    }
    private func end() { active = max(0, active - 1); if active == 0 { m.guides = (false, false) } }
    private func uv(_ g: UIGestureRecognizer) -> CGPoint { let p = g.location(in: self); return CGPoint(x: p.x / max(1, bounds.width), y: p.y / max(1, bounds.height)) }
    private func apply() {
        if onMask {
            m.editClip("mascara") { c in
                guard var k = c.mask, let f = self.m.sel.flatMap({ self.m.frame($0) }) else { return }
                k.x = self.mask0.x + self.acc.x / max(0.05, f.1.width); k.y = self.mask0.y + self.acc.y / max(0.05, f.1.height)
                k.w = min(4, max(0.03, self.mask0.w * self.acc.scale)); k.h = min(4, max(0.03, self.mask0.h * self.acc.scale)); k.rot = self.mask0.rot + self.acc.rot
                c.mask = k
            }
            return
        }
        guard m.xf != nil else { return }
        var v = x0; v.x += acc.x; v.y += acc.y; v.scale = min(20, max(0.03, x0.scale * acc.scale)); v.rot += acc.rot
        var gx = false, gy = false
        if abs(v.x) < 0.015 { v.x = 0; gx = true }
        if abs(v.y) < 0.01 { v.y = 0; gy = true }
        let q = (v.rot / 45).rounded() * 45; if abs(q - v.rot) < 2.5 { v.rot = q }
        if gx != m.guides.x || gy != m.guides.y { if gx || gy { m.haptic.selectionChanged() }; m.guides = (gx && acc.x != 0, gy && acc.y != 0) }
        m.setXf(v)
    }
    @objc private func panned(_ g: UIPanGestureRecognizer) {
        if g.state == .began { begin(g) }
        if g.state == .changed { let t = g.translation(in: self); acc.x = t.x / max(1, bounds.width); acc.y = t.y / max(1, bounds.height); apply() }
        if g.state.rawValue >= 3 { end() }
    }
    @objc private func pinched(_ g: UIPinchGestureRecognizer) { if g.state == .began { begin(g) }; if g.state == .changed { acc.scale = g.scale; apply() }; if g.state.rawValue >= 3 { end() } }
    @objc private func rotated(_ g: UIRotationGestureRecognizer) {
        if g.state == .began { begin(g) }
        if g.state == .changed { let d = g.rotation * 180 / .pi; acc.rot = abs(d) < 6 ? 0 : d - (d > 0 ? 6 : -6); apply() }
        if g.state.rawValue >= 3 { end() }
    }
    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let u = uv(g)
        if m.picking { m.pick(u); return }
        if m.tapSubject, let f = m.sel.flatMap({ m.frame($0) }), let c = m.clip {
            m.tapSubject = false
            var x = (u.x - f.0.x) / f.1.width + 0.5; let y = (u.y - f.0.y) / f.1.height + 0.5; if c.flipH { x = 1 - x }
            m.cutout("objeto", point: CGPoint(x: min(1, max(0, x)), y: min(1, max(0, y)))); return
        }
        if m.aMedias() { return }
        let h = m.hit(u); m.sel = h == m.sel ? nil : h
    }
    @objc private func doubled(_ g: UITapGestureRecognizer) { if m.borrador == nil, let h = m.hit(uv(g)), case .text = h { m.sel = h; m.newTextFocus = true; DispatchQueue.main.async { self.m.panel = .textEdit } } }
}

struct SelectionBox: View {
    @ObservedObject var m: EditorModel
    @ObservedObject var player: Player
    let size: CGSize
    var body: some View {
        ZStack {
            if m.guides.x { Rectangle().fill(Color.acc).frame(width: 1, height: size.height) }
            if m.guides.y { Rectangle().fill(Color.acc).frame(width: size.width, height: 1) }
            if m.safeZones { SafeZones() }
            if !player.playing, let s = m.sel, s.isClip || m.text != nil, let r = m.range(s), player.time >= r.0 - 0.01, player.time <= r.0 + r.1 + 0.01, let f = m.frame(s) {
                Rectangle().stroke(Color.acc, lineWidth: 1.5)
                    .frame(width: max(8, f.1.width * size.width), height: max(8, f.1.height * size.height))
                    .overlay { if m.panel == .mask, let k = m.clip?.mask { MaskOutline(k: k, size: CGSize(width: f.1.width * size.width, height: f.1.height * size.height)) } }
                    .rotationEffect(.degrees(f.2)).position(x: f.0.x * size.width, y: f.0.y * size.height)
            }
        }
        .frame(width: size.width, height: size.height).allowsHitTesting(false)
    }
}
struct MaskOutline: View {
    let k: MaskUse; let size: CGSize
    var body: some View {
        Group {
            switch k.id {
            case "circulo": Ellipse().stroke(style: .init(lineWidth: 1.5, dash: [5, 4]))
            case "linea": Rectangle().frame(height: 1.5).frame(width: size.width * 1.4)
            case "espejo": VStack { Rectangle().frame(height: 1.5); Spacer(minLength: 0); Rectangle().frame(height: 1.5) }.frame(width: size.width * 1.4)
            default: RoundedRectangle(cornerRadius: k.id == "rect" ? min(size.width * k.w, size.height * k.h) / 2 * k.round : 0).stroke(style: .init(lineWidth: 1.5, dash: [5, 4]))
            }
        }
        .foregroundStyle(.white).frame(width: size.width * k.w, height: size.height * k.h).rotationEffect(.degrees(k.rot)).offset(x: size.width * k.x, y: size.height * k.y)
    }
}
struct SafeZones: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .topLeading) {
                Color.red.opacity(0.18).frame(width: w, height: h * 0.11)
                Color.red.opacity(0.18).frame(width: w, height: h * 0.21).offset(y: h * 0.79)
                Color.red.opacity(0.18).frame(width: w * 0.15, height: h * 0.34).offset(x: w * 0.85, y: h * 0.45)
                Rectangle().stroke(.white.opacity(0.7), style: .init(lineWidth: 1, dash: [4, 4])).frame(width: w * 0.8, height: h * 0.68).offset(x: w * 0.05, y: h * 0.11)
            }
        }
    }
}

// MARK: - Fila de reproducción (como Edits: tiempo y regla en el centro)

struct Transport: View {
    @ObservedObject var m: EditorModel
    @ObservedObject var player: Player
    let full: () -> Void
    var body: some View {
        ZStack {
            Ruler(time: player.time, pps: m.pps, dur: m.p.duration)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.27), .init(color: .black, location: 0.35), .init(color: .black, location: 0.62), .init(color: .clear, location: 0.68)], startPoint: .leading, endPoint: .trailing))
            VStack(spacing: 0) {
                Text(clock(player.time)).foregroundStyle(.white)
                Text(clock(m.p.duration)).foregroundStyle(.gray)
            }
            .font(.system(size: 11, weight: .semibold, design: .monospaced)).padding(.horizontal, 8).background(Color.ebg)
            HStack(spacing: 0) {
                btn(player.playing ? "pause.fill" : "play.fill", player.playing ? "Pausa" : "Reproducir") { player.toggle() }
                if m.canKf {
                    Button { m.toggleKf() } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "diamond.fill").font(.system(size: 15)).foregroundStyle(m.kfHere != nil ? Color.acc : .white)
                            Image(systemName: m.kfHere != nil ? "minus" : "plus").font(.system(size: 8, weight: .black)).foregroundStyle(m.kfHere != nil ? Color.acc : .white).offset(x: 6, y: -4)
                        }.frame(width: 40, height: 40)
                    }.accessibilityLabel("Fotograma clave")
                    if m.kfs.count > 1 { btn("point.topleft.down.to.point.bottomright.curvepath", "Curva del movimiento") { m.panel = .kfEase } }
                }
                Spacer()
                btn("arrow.uturn.backward", "Deshacer", m.puedeDeshacer) { m.undo() }
                btn("arrow.uturn.forward", "Rehacer", !m.redoStack.isEmpty) { m.redo() }
                btn("arrow.up.left.and.arrow.down.right", "Pantalla completa", m.p.duration > 0.05, full)
            }.padding(.horizontal, 8)
        }.frame(height: 40)
    }
    func btn(_ i: String, _ l: String, _ on: Bool = true, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: i).font(.system(size: 16, weight: .semibold)).foregroundStyle(on ? .white : .white.opacity(0.3)).frame(width: 40, height: 40) }.disabled(!on).accessibilityLabel(l)
    }
}
struct Ruler: View {
    let time: Double, pps: CGFloat, dur: Double
    var body: some View {
        SwiftUI.Canvas { c, s in
            let steps: [Double] = [0.5, 1, 2, 3, 5, 10, 15, 30, 60, 120]
            let st = steps.first { CGFloat($0) * pps >= 52 } ?? 300
            var k = max(0, ((time - Double(s.width / 2 / pps)) / st).rounded(.down))
            while k * st <= dur + 0.001 {
                let t = k * st, x = s.width / 2 + CGFloat(t - time) * pps
                if x > s.width + 30 { break }
                if abs(x - s.width / 2) < 36 { k += 1; continue }      // hueco para el reloj
                let l = t < 60 ? String(format: st < 1 ? "%.1fs" : "%.0fs", t) : clock(t)
                c.draw(Text(l).font(.system(size: 10, weight: .medium)).foregroundColor(.gray), at: CGPoint(x: x, y: s.height * 0.36))
                c.fill(Path(CGRect(x: x - 0.5, y: s.height * 0.6, width: 1, height: 7)), with: .color(.gray.opacity(0.6)))
                k += 1
            }
        }
    }
}

// MARK: - Editor

struct EditorView: View {
    @StateObject var m: EditorModel
    @Environment(\.dismiss) var dismiss
    @State private var pick: Pick?
    @State private var export = false
    @State private var settings = false
    @State private var rename = false
    @State private var name = ""
    @State private var full = false
    @State private var crop = false
    @State private var draw = false
    @State private var grupo: String?
    enum Pick: Identifiable { case main, overlay, replace, sound; var id: Self { self } }

    init(_ p: Project) { _m = StateObject(wrappedValue: EditorModel(p)) }
    /// Los avisos del sistema salen con el modo de la ventana: en claro, las letras blancas no se veían
    static func oscuro(_ on: Bool) { for case let s as UIWindowScene in UIApplication.shared.connectedScenes { s.windows.forEach { $0.overrideUserInterfaceStyle = on ? .dark : .unspecified } } }

    var body: some View {
        VStack(spacing: 0) {
            if !full { top.disabled(m.borrador != nil).opacity(m.borrador != nil ? 0.35 : 1) }
            GeometryReader { g in
                // A pantalla completa los vídeos apaisados se tumban para llenar el iPhone
                let a = m.p.canvas.aspect, tumba = full && a > 1.2, box = tumba ? CGSize(width: g.size.height, height: g.size.width) : g.size
                let w = min(box.width - (full ? 0 : 24), box.height * a), s = CGSize(width: w, height: w / a)
                ZStack {
                    (full ? Color.black : Color.ebg).contentShape(Rectangle()).onTapGesture { if !m.aMedias() { m.sel = nil } }
                    Preview(m: m).frame(width: s.width, height: s.height).clipShape(RoundedRectangle(cornerRadius: full ? 0 : 6)).allowsHitTesting(!full)
                    if !full { SelectionBox(m: m, player: m.player, size: s) }
                    if m.picking || m.tapSubject { VStack { Text(m.picking ? "Toca el color que quieres quitar" : "Toca lo que quieres conservar").font(.footnote.weight(.semibold)).padding(10).background(.black.opacity(0.75), in: Capsule()).padding(.top, 10); Spacer() }.allowsHitTesting(false) }
                    if m.p.main.isEmpty && m.p.overlays.isEmpty && m.busy == nil {
                        Button { pick = .main } label: { VStack(spacing: 10) { Image(systemName: "plus").font(.system(size: 26, weight: .bold)); Text("Añadir vídeos").font(.subheadline.weight(.semibold)) }.foregroundStyle(.black).padding(22).background(.white, in: RoundedRectangle(cornerRadius: 16)) }
                    }
                    if full { FullControls(m: m, player: m.player) { full = false } }
                }.frame(width: box.width, height: box.height).rotationEffect(.degrees(tumba ? 90 : 0)).frame(width: g.size.width, height: g.size.height)
            }
            if full { EmptyView() } else {
            if !m.typing, m.panel != .speed { Transport(m: m, player: m.player) { full = true; m.player.play() } }
            if let p = m.panel, !p.keepsTimeline {
                PanelView(m: m, panel: p).id(p).frame(height: m.typing ? 104 : min(p.height, UIScreen.main.bounds.height * 0.52)).background(Color.panel, ignoresSafeAreaEdges: .bottom).clipShape(UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16)).transition(.move(edge: .bottom))
            } else {
                Timeline(model: m, onAdd: { pick = .main }).frame(height: 190)
                if let p = m.panel { PanelView(m: m, panel: p).id(p).frame(height: p.height).background(Color.panel, ignoresSafeAreaEdges: .bottom) } else { Toolbar(m: m, pick: $pick, crop: $crop, draw: $draw, grupo: $grupo).frame(height: 62).overlay { if let e = m.papelera { Papelera(encima: e) } } }
            }
            }
        }
        .ignoresSafeArea(edges: full ? .all : [])
        .ignoresSafeArea(.keyboard, edges: m.panel.map { [.adjust, .layerAdjust].contains($0) } ?? false ? .bottom : [])     // al escribir un número la pantalla no se aplasta
        .background((full ? Color.black : Color.ebg).ignoresSafeArea())
        .animation(.snappy(duration: 0.22), value: m.panel)
        .onChange(of: m.sel) { _, s in if !(s?.isClip ?? false) { grupo = nil } }
        .preferredColorScheme(.dark).tint(.white)
        .overlay { if let b = m.busy { BusyView(text: b.text, k: b.k) { m.job?.cancel(); m.busy = nil } } }
        .overlay(alignment: .top) { if let t = m.toast { Text(t).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 11).background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 14)).padding(.top, 54).padding(.horizontal, 24).transition(.opacity).task(id: t) { try? await Task.sleep(nanoseconds: 3_200_000_000); m.toast = nil } } }
        .fullScreenCover(item: $pick) { k in
            MediaPicker(limit: k == .replace || k == .sound ? 1 : 0, images: k != .sound && k != .main) { u in
                pick = nil; guard !u.isEmpty else { return }
                switch k {
                case .main: m.importURLs(u, overlay: false)
                case .overlay: m.importURLs(u, overlay: true)
                case .replace: m.importURLs(u, overlay: false, replace: true)
                case .sound: m.importAudio(u[0])
                }
            }.ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $export) { ExportView(m: m) }
        .sheet(isPresented: $settings) { ProjectSettings(m: m).presentationDetents([.height(430)]).presentationBackground(Color.panel) }
        .fullScreenCover(isPresented: $crop) { CropView(m: m) }
        .fullScreenCover(isPresented: $draw) { DrawView(m: m) }
        .alert("Nombre del proyecto", isPresented: $rename) { TextField("Nombre", text: $name); Button("Guardar") { if !name.isEmpty { m.edit { $0.name = name } } }; Button("Cancelar", role: .cancel) {} }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in m.player.pause(); m.save(now: true) }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true; Self.oscuro(true)
            #if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
            Prueba.hook(m)
            #endif
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; Self.oscuro(false) }
        .statusBarHidden(full).persistentSystemOverlays(full ? .hidden : .automatic)
    }

    var top: some View {
        HStack(spacing: 14) {
            Button { m.close(); dismiss() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).frame(width: 34, height: 40) }.accessibilityLabel("Cerrar")
            Menu {
                Button("Cambiar nombre", systemImage: "pencil") { name = m.p.name; rename = true }
                Button("Formato y calidad", systemImage: "aspectratio") { settings = true }
                Toggle("Zonas seguras de Reels", systemImage: "rectangle.dashed", isOn: $m.safeZones)
            } label: { HStack(spacing: 5) { Text(m.p.name).font(.system(size: 16, weight: .bold)).lineLimit(1); Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)) }.foregroundStyle(.white) }
            Spacer(minLength: 4)
            Button { settings = true } label: { Text(verbatim: m.p.res >= 2160 ? "4K" : m.p.res == 1440 ? "2K" : "\(m.p.res)p").font(.system(size: 15, weight: .bold)).frame(height: 40) }
            Button { m.player.pause(); export = true } label: { Text("Exportar").font(.system(size: 14, weight: .semibold)).padding(.horizontal, 13).frame(height: 33).background(Color.chip, in: RoundedRectangle(cornerRadius: 8)) }.disabled(m.p.duration < 0.1)
        }.foregroundStyle(.white).padding(.horizontal, 12).frame(height: 46)
    }
}

/// Mandos de la pantalla completa: se esconden solos mientras se reproduce
struct FullControls: View {
    @ObservedObject var m: EditorModel
    @ObservedObject var player: Player
    let close: () -> Void
    @State private var on = true
    @State private var seguia = false
    @State private var tick = 0
    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle()).onTapGesture { withAnimation(.easeOut(duration: 0.18)) { on.toggle() }; tick += 1 }
            if on {
                VStack {
                    HStack { Spacer(); b("arrow.down.right.and.arrow.up.left", "Salir de pantalla completa", 17, close) }
                    Spacer()
                    HStack(spacing: 12) {
                        b(player.playing ? "pause.fill" : "play.fill", player.playing ? "Pausa" : "Reproducir", 20) { player.toggle(); tick += 1 }
                        Text(clock(player.time)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                        Slider(value: Binding(get: { min(player.time, m.p.duration) }, set: { player.seek($0) }), in: 0...max(0.1, m.p.duration)) { e in
                            if e { seguia = player.playing } else if seguia { player.play() }
                            tick += 1
                        }.tint(.white).accessibilityLabel("Posición")
                        Text(clock(m.p.duration)).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                    }.padding(.trailing, 14).background(.black.opacity(0.45), in: Capsule())
                }.padding(.horizontal, 18).padding(.vertical, 44).transition(.opacity)
            }
        }
        .foregroundStyle(.white)
        .task(id: "\(tick)\(player.playing)") { guard player.playing, on else { return }; try? await Task.sleep(nanoseconds: 2_200_000_000); if !Task.isCancelled, player.playing { withAnimation(.easeOut(duration: 0.3)) { on = false } } }
        .onChange(of: player.playing) { _, p in if !p { on = true } }
    }
    func b(_ i: String, _ l: String, _ s: CGFloat, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: i).font(.system(size: s, weight: .bold)).frame(width: 48, height: 48).background(.black.opacity(0.4), in: Circle()).contentShape(Circle()) }.buttonStyle(.plain).accessibilityLabel(l)
    }
}

struct BusyView: View {
    let text: String, k: Double; let cancel: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 14) {
                if k > 0.001 { ProgressView(value: k).tint(Color.acc).frame(width: 170); Text("\(Int(k * 100)) %").font(.title3.weight(.bold)).monospacedDigit() } else { ProgressView().controlSize(.large) }
                Text(text).font(.subheadline.weight(.semibold))
                Button("Cancelar", action: cancel).font(.footnote.weight(.semibold)).foregroundStyle(.gray)
            }.padding(26).background(Color.panel, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

/// Ocupa el sitio de los botones mientras se mueve un clip: se suelta encima para quitarlo
struct Papelera: View {
    let encima: Bool
    var body: some View {
        HStack(spacing: 10) { Image(systemName: encima ? "trash.fill" : "trash").font(.system(size: 21, weight: .bold)); Text(encima ? "Suelta para eliminar" : "Arrastra aquí para eliminar").font(.system(size: 14, weight: .semibold)) }
            .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity).background(encima ? Color.red : Color.panel).animation(.easeOut(duration: 0.12), value: encima).allowsHitTesting(false).accessibilityIdentifier("papelera")
    }
}

// MARK: - Barra de herramientas

struct ToolButton: View {
    let icon: String, name: String; var on = false; let f: () -> Void
    var body: some View {
        Button(action: f) {
            VStack(spacing: 6) { Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(height: 21); Text(name).font(.system(size: 10, weight: .medium)).lineLimit(1).fixedSize() }
                .foregroundStyle(on ? Color.acc : .white).padding(.horizontal, 5).frame(minWidth: 58).frame(height: 56).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(name)
    }
}

struct Toolbar: View {
    @ObservedObject var m: EditorModel
    @Binding var pick: EditorView.Pick?
    @Binding var crop: Bool
    @Binding var draw: Bool
    @Binding var grupo: String?          // grupo de botones abierto en un clip
    var body: some View {
        HStack(spacing: 0) {
            if m.sel != nil { Button { if grupo != nil, m.sel!.isClip { grupo = nil } else { m.sel = nil } } label: { Image(systemName: "chevron.left").font(.system(size: 18, weight: .bold)).frame(width: 36, height: 56) }.accessibilityLabel("Volver") }
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 2) { tools }.padding(.horizontal, 4) }.id(m.sel == nil ? "0" : m.sel!.isClip ? "1" + (grupo ?? "") : "2")
        }.foregroundStyle(.white)
    }
    @ViewBuilder var tools: some View {
        switch m.sel {
        case nil: general
        case .main?, .overlay?, .trans?: if grupo == nil { clip } else { delGrupo }
        case .text?: text
        case .audio?: audio
        case .layer?: layer
        }
    }
    @ViewBuilder var general: some View {
        ToolButton(icon: "music.note", name: "Audio") { m.panel = .audio }
        ToolButton(icon: "textformat", name: "Texto") { m.addText() }
        ToolButton(icon: "mic.fill", name: "Voz") { m.panel = .voice }
        ToolButton(icon: "captions.bubble.fill", name: "Subtítulos") { m.panel = .captions }
        ToolButton(icon: "square.on.square", name: "Capa") { pick = .overlay }
        ToolButton(icon: "film", name: "Película") { m.panel = .layerFilm }
        ToolButton(icon: "sparkles", name: "Efectos") { m.panel = .layerEffects }
        ToolButton(icon: "camera.filters", name: "Filtros") { m.panel = .layerFilters }
        ToolButton(icon: "slider.horizontal.3", name: "Ajustes") { m.addLayer(LayerFX(kind: "ajuste")); m.panel = .layerAdjust }
        ToolButton(icon: "speaker.wave.3.fill", name: "Sonidos") { m.panel = .sfx }
        ToolButton(icon: "scribble.variable", name: "Dibujar") { draw = true }
        ToolButton(icon: "aspectratio", name: "Formato") { m.panel = .canvas }
        ToolButton(icon: "photo.artframe", name: "Marco", on: m.p.marco != nil) { m.panel = .marcoTodo }
        ToolButton(icon: "face.smiling", name: "Stickers") { m.panel = .stickers }
    }
    /// Delante lo que más se usa; el resto, en cuatro grupos
    @ViewBuilder var clip: some View {
        let c = m.clip, v = c?.media.kind == .video
        ToolButton(icon: "square.split.2x1", name: "Dividir") { m.split() }
        ToolButton(icon: "slider.horizontal.3", name: "Ajustar", on: !(c?.adjust.isEmpty ?? true)) { m.panel = .adjust }
        ToolButton(icon: "film", name: "Película", on: c?.fx.contains { PanelView.analog($0) } ?? false) { m.panel = .film }
        ToolButton(icon: "camera.filters", name: "Filtros", on: c?.filter != nil) { m.panel = .filters }
        if v { ToolButton(icon: "speaker.wave.2.fill", name: "Volumen") { m.panel = .volume } }
        ToolButton(icon: "plus.square.on.square", name: "Duplicar") { m.duplicate() }
        if v { ToolButton(icon: "gauge.with.needle", name: "Velocidad", on: c?.curve != nil || c?.speed != 1) { m.panel = .speed } }
        ToolButton(icon: "trash", name: "Eliminar") { m.delete() }
        ToolButton(icon: "bookmark", name: "Looks") { m.panel = .looks }
        ToolButton(icon: "crop", name: "Recortar") { crop = true }
        ToolButton(icon: "doc.on.doc", name: "Copiar ajustes") { m.copiado = m.clip; m.panel = .paste }
        Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 30).padding(.horizontal, 4)
        abre("aspecto", "sparkles", "Aspecto", c.map { $0.fx.contains { !PanelView.analog($0) } || $0.animIn != nil || $0.animOut != nil || $0.animLoop != nil || $0.marco != nil || $0.mask != nil || $0.blend != "normal" || $0.cut != nil || $0.chroma != nil } ?? false)
        if v { abre("sonido", "waveform", "Sonido", c.map { $0.vxSon != nil || $0.voiceFX != nil || $0.enhance } ?? false) }
        abre("cuadro", "viewfinder", "Encuadre", c.map { $0.estab != nil || $0.flipH || $0.fill } ?? false)
        abre("mas", "ellipsis.circle", "Más", c?.reversedFrom != nil)
    }
    func abre(_ id: String, _ i: String, _ n: String, _ on: Bool) -> some View { ToolButton(icon: i, name: n, on: on) { grupo = id } }
    @ViewBuilder var delGrupo: some View {
        let c = m.clip, v = c?.media.kind == .video
        switch grupo {
        case "aspecto":
            ToolButton(icon: "sparkles", name: "Efectos", on: c?.fx.contains { !PanelView.analog($0) } ?? false) { m.panel = .effects }
            ToolButton(icon: "figure.walk.motion", name: "Animación", on: c?.animIn != nil || c?.animOut != nil || c?.animLoop != nil) { m.panel = .anim }
            ToolButton(icon: "photo.artframe", name: "Marco", on: c?.marco != nil) { m.panel = .marco }
            ToolButton(icon: "person.crop.rectangle.badge.minus", name: "Quitar fondo", on: c?.cut != nil) { m.panel = .cutout }
            ToolButton(icon: "eyedropper", name: "Croma", on: c?.chroma != nil) { m.panel = .chroma }
            ToolButton(icon: "circle.dashed.inset.filled", name: "Máscara", on: c?.mask != nil) { m.panel = .mask }
            ToolButton(icon: "circle.lefthalf.striped.horizontal", name: "Fusión", on: c?.blend != "normal") { m.panel = .blend }
            ToolButton(icon: "circle.dotted", name: "Opacidad") { m.panel = .opacity }
        case "sonido":
            ToolButton(icon: "waveform", name: "Sonido VX1000", on: c?.vxSon != nil) { m.panel = .sonidoVX }
            ToolButton(icon: "waveform.path.badge.minus", name: "Limpiar voz", on: c?.enhance ?? false) { m.treatVoice(c?.voiceFX, !(c?.enhance ?? false)) }
            ToolButton(icon: "waveform.badge.mic", name: "Efecto voz", on: c?.voiceFX != nil) { m.panel = .voiceFX }
            ToolButton(icon: "scissors", name: "Quitar silencios") { m.cutSilences() }
            ToolButton(icon: "waveform.path.ecg", name: "Extraer audio") { m.extractAudio() }
        case "cuadro":
            if v { ToolButton(icon: "gyroscope", name: "Estabilizar", on: c?.estab != nil) { m.panel = .estab } }
            ToolButton(icon: "arrow.up.left.and.arrow.down.right", name: c?.fill ?? false ? "Encajar" : "Rellenar", on: c?.fill ?? false) { m.editClip { $0.fill.toggle(); $0.xf.x = 0; $0.xf.y = 0; $0.xf.scale = 1 } }
            ToolButton(icon: "arrow.left.and.right.righttriangle.left.righttriangle.right", name: "Reflejar", on: c?.flipH ?? false) { m.editClip { $0.flipH.toggle() } }
        default:
            if v { ToolButton(icon: "snowflake", name: "Congelar") { m.freeze() } }
            if v { ToolButton(icon: "backward.fill", name: "Invertir", on: c?.reversedFrom != nil) { m.reverse() } }
            ToolButton(icon: "arrow.triangle.2.circlepath", name: "Sustituir") { pick = .replace }
            if v { ToolButton(icon: "arrow.left.and.right.square", name: "Deslizar") { m.panel = .slip } }
            ToolButton(icon: "rectangle.2.swap", name: { if case .overlay? = m.sel { return "A principal" }; return "A capa" }()) { m.swapTrack() }
        }
    }
    @ViewBuilder var text: some View {
        let cap = m.text?.caption ?? false
        ToolButton(icon: "character.cursor.ibeam", name: "Editar") { m.newTextFocus = true; m.panel = .textEdit }
        ToolButton(icon: "paintbrush.fill", name: "Estilo") { m.newTextFocus = false; m.panel = cap ? .captionStyle : .textEdit }
        ToolButton(icon: "square.split.2x1", name: "Dividir") { m.split() }
        ToolButton(icon: "figure.walk.motion", name: "Animación") { m.panel = .anim }
        ToolButton(icon: "trash", name: "Eliminar") { m.delete() }
        ToolButton(icon: "speaker.wave.2.bubble", name: "Leer en voz") { m.panel = .tts }
        ToolButton(icon: "circle.dotted", name: "Opacidad") { m.panel = .opacity }
        ToolButton(icon: "plus.square.on.square", name: "Duplicar") { m.duplicate() }
    }
    @ViewBuilder var audio: some View {
        let a = m.audio
        ToolButton(icon: "square.split.2x1", name: "Dividir") { m.split() }
        ToolButton(icon: "speaker.wave.2.fill", name: "Volumen") { m.panel = .volume }
        ToolButton(icon: "gauge.with.needle", name: "Velocidad") { m.panel = .speed }
        ToolButton(icon: "metronome.fill", name: "Ritmo", on: !(a?.beats.isEmpty ?? true)) { m.panel = .beats }
        ToolButton(icon: "trash", name: "Eliminar") { m.delete() }
        ToolButton(icon: "waveform.badge.mic", name: "Efecto voz", on: a?.voiceFX != nil) { m.panel = .voiceFX }
        ToolButton(icon: "waveform.path.badge.minus", name: "Limpiar voz", on: a?.enhance ?? false) { m.treatVoice(a?.voiceFX, !(a?.enhance ?? false)) }
        ToolButton(icon: "plus.square.on.square", name: "Duplicar") { m.duplicate() }
    }
    @ViewBuilder var layer: some View {
        let l = m.layerFX
        ToolButton(icon: l?.kind == "efecto" ? (l?.fx.map(PanelView.analog) ?? false ? "film" : "sparkles") : l?.kind == "filtro" ? "camera.filters" : "slider.horizontal.3", name: "Cambiar") { m.panel = l?.kind == "efecto" ? (l?.fx.map(PanelView.analog) ?? false ? .layerFilm : .layerEffects) : l?.kind == "filtro" ? .layerFilters : .layerAdjust }
        ToolButton(icon: "square.split.2x1", name: "Dividir") { m.split() }
        ToolButton(icon: "arrow.left.and.right", name: "Todo el vídeo") { m.editLayer { $0.start = 0; $0.dur = m.p.duration }; m.edit { EditorModel.fixLanes(&$0) } }
        ToolButton(icon: "plus.square.on.square", name: "Duplicar") { m.duplicate() }
        ToolButton(icon: "trash", name: "Eliminar") { m.delete() }
    }
}
