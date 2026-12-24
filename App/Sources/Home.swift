import SwiftUI
import AVFoundation
import Photos
import PencilKit

@main struct PipsVidsApp: App {
    var body: some Scene { WindowGroup { Root().environment(\.locale, Locale(identifier: "es")) } }
}

struct Root: View {
    @StateObject private var store = Store.shared
    @State private var tab = 1
    @State private var open: Project?
    @State private var cam = false
    init() {
        #if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
        if ProcessInfo.processInfo.environment["PRUEBA"] != nil { Prueba.start() }
        #endif
    }
    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            if tab == 0 { IdeasView(store: store) { i in var p = Project(); p.name = i.title.isEmpty ? "Idea" : i.title; Store.shared.save(p); open = p } } else { ProjectsView(store: store) { open = $0 } }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                bar("note", "Ideas", tab == 0) { tab = 0 }
                bar("square.grid.2x2.fill", "Proyectos", tab == 1) { tab = 1 }
                bar("record.circle", "Grabar", false) { cam = true }
            }.padding(.top, 8).background(.bar)
        }
        .fullScreenCover(item: $open) { EditorView($0) }
        .fullScreenCover(isPresented: $cam) { CameraView { urls in
            cam = false; guard !urls.isEmpty else { return }
            Task {
                var p = Project(); p.name = "Grabación " + Date().formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: "es")))
                for u in urls { if let m = try? await Media.add(u, to: Store.dir(p.id)) { var c = Clip(media: m); c.srcDur = m.duration; p.main.append(c) }; try? FileManager.default.removeItem(at: u) }
                Store.shared.save(p); try? await Task.sleep(nanoseconds: 500_000_000); open = p
            }
        } }
        .onReceive(NotificationCenter.default.publisher(for: .init("abrir"))) { n in if let p = n.object as? Project { open = p } }
    }
    func bar(_ i: String, _ n: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { VStack(spacing: 3) { Image(systemName: i).font(.system(size: 21, weight: .semibold)).frame(height: 25); Text(n).font(.system(size: 10, weight: .semibold)) }.foregroundStyle(on ? Color.primary : .gray).frame(maxWidth: .infinity) }.buttonStyle(.plain)
    }
}

struct ProjectsView: View {
    @ObservedObject var store: Store
    let open: (Project) -> Void
    @State private var search = ""
    @State private var ren: Project?
    @State private var name = ""
    @State private var del: Project?
    @State private var searching = false
    @StateObject private var copia = CopiaModel()
    @State private var hoja: Hoja?
    enum Hoja: Identifiable { case copia, novedades; var id: Self { self } }
    var body: some View {
        let list = store.projects.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
        ScrollView {
            HStack {
                Text("Proyectos").font(.system(size: 28, weight: .bold)); VersionChip { hoja = .novedades }.padding(.leading, 4); Spacer()
                Button { hoja = .copia } label: { Image(systemName: "archivebox").font(.system(size: 17, weight: .semibold)).frame(width: 40, height: 40) }.accessibilityLabel("Copia de seguridad")
                Button { withAnimation { searching.toggle(); search = "" } } label: { Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .semibold)).frame(width: 40, height: 40) }.accessibilityLabel("Buscar")
            }.padding(.horizontal, 16).padding(.top, 8)
            if searching { TextField("Buscar proyecto", text: $search).padding(.horizontal, 14).frame(height: 40).background(.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 11)).padding(.horizontal, 16) }
            if store.projects.isEmpty {
                VStack(spacing: 12) { Image(systemName: "film.stack").font(.system(size: 44)).foregroundStyle(.gray); Text("Tu primer vídeo empieza aquí").font(.headline); Text("Toca + para elegir clips de tu galería, o graba uno con la cámara.").font(.subheadline).foregroundStyle(.gray).multilineTextAlignment(.center) }.padding(.top, 130).padding(.horizontal, 50)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 18) {
                ForEach(list) { p in
                    VStack(alignment: .leading, spacing: 6) {
                        Button { open(p) } label: {
                            Color.gray.opacity(0.18).aspectRatio(0.78, contentMode: .fit).overlay { if let i = store.cover(p) { Image(uiImage: i).resizable().scaledToFill().allowsHitTesting(false) } else { Image(systemName: "film").font(.title).foregroundStyle(.gray) } }
                                .clipShape(RoundedRectangle(cornerRadius: 14)).contentShape(Rectangle())      // la portada sobresale y se llevaba los toques de los botones de arriba
                                .overlay(alignment: .bottomTrailing) { Text(clock(p.duration)).font(.system(size: 11, weight: .bold).monospacedDigit()).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 4).background(.black.opacity(0.6), in: Capsule()).padding(8) }
                        }.buttonStyle(.plain)
                        HStack(spacing: 2) {
                            VStack(alignment: .leading, spacing: 1) { Text(p.name).font(.system(size: 14, weight: .semibold)).lineLimit(1); Text(p.modified.formatted(.relative(presentation: .named).locale(Locale(identifier: "es")))).font(.system(size: 11)).foregroundStyle(.gray) }
                            Spacer()
                            Menu {
                                Button("Cambiar nombre", systemImage: "pencil") { name = p.name; ren = p }
                                Button("Duplicar", systemImage: "plus.square.on.square") { store.duplicate(p) }
                                Button("Guardar copia", systemImage: "arrow.up.doc") { copia.saca([p], todo: false) }
                                Section("Ocupa \(store.size(p))") { Button("Eliminar", systemImage: "trash", role: .destructive) { del = p } }
                            } label: { Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold)).frame(width: 34, height: 34).contentShape(Rectangle()) }.tint(.primary)
                        }
                    }
                }
            }.padding(.horizontal, 16).padding(.bottom, 90)
        }
        .overlay(alignment: .bottomTrailing) {
            Button { let p = Project(name: "Proyecto " + Date().formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es")))); open(p) } label: { Image(systemName: "plus").font(.system(size: 22, weight: .bold)).foregroundStyle(Color(uiColor: .systemBackground)).frame(width: 56, height: 56).background(Color.primary, in: RoundedRectangle(cornerRadius: 17)) }.padding(18).accessibilityLabel("Proyecto nuevo")
        }
        .tint(.primary)
        .task { await Version.shared.mira() }
        .sheet(item: $hoja) { h in switch h { case .copia: CopiaView(store: store, c: copia).presentationDetents([.height(410)]); case .novedades: NovedadesView().presentationDetents([.large]) } }
        .overlay { if let o = copia.ocupado { BusyView(text: o.texto, k: o.k) { copia.cancela() }.foregroundStyle(.white) } }
        .alert("Copia de seguridad", isPresented: Binding(get: { copia.aviso != nil }, set: { if !$0 { copia.aviso = nil } })) { Button("Vale") {} } message: { Text(copia.aviso ?? "") }
        .alert("Nombre del proyecto", isPresented: Binding(get: { ren != nil }, set: { if !$0 { ren = nil } })) { TextField("Nombre", text: $name); Button("Guardar") { if var p = ren, !name.isEmpty { p.name = name; store.save(p) }; ren = nil }; Button("Cancelar", role: .cancel) { ren = nil } }
        .confirmationDialog("¿Eliminar «\(del?.name ?? "")»? No se puede deshacer.", isPresented: Binding(get: { del != nil }, set: { if !$0 { del = nil } }), titleVisibility: .visible) { Button("Eliminar", role: .destructive) { if let d = del { store.delete(d) }; del = nil } }
    }
}

// MARK: - Ideas (notas adhesivas)

struct IdeasView: View {
    @ObservedObject var store: Store
    let make: (Idea) -> Void
    @State private var edit: Idea?
    static let colors: [Color] = [Color(red: 1, green: 0.93, blue: 0.62), Color(red: 1, green: 0.74, blue: 0.86), Color(red: 0.80, green: 0.74, blue: 1), Color(red: 0.70, green: 0.89, blue: 1), Color(red: 0.74, green: 0.95, blue: 0.77), Color(red: 1, green: 0.8, blue: 0.62)]
    var body: some View {
        ScrollView {
            HStack { Text("Ideas").font(.system(size: 28, weight: .bold)); Spacer() }.padding(.horizontal, 16).padding(.top, 8).frame(height: 48)
            if store.ideas.isEmpty { VStack(spacing: 12) { Image(systemName: "note.text").font(.system(size: 44)).foregroundStyle(.gray); Text("Apunta aquí lo que quieras grabar").font(.headline) }.padding(.top, 130) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(store.ideas) { i in
                    Button { edit = i } label: {
                        VStack(alignment: .leading, spacing: 6) { if !i.title.isEmpty { Text(i.title).font(.system(size: 16, weight: .bold)).strikethrough(i.done) }; Text(i.body).font(.system(size: 13)).lineLimit(8); Spacer(minLength: 0) }
                            .foregroundStyle(.black).multilineTextAlignment(.leading).padding(14).frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading).background(Self.colors[i.color % 6].opacity(i.done ? 0.5 : 1), in: UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14, bottomTrailingRadius: 34, topTrailingRadius: 14))
                    }.buttonStyle(.plain)
                    .contextMenu { Button("Crear vídeo", systemImage: "film") { make(i) }; Button(i.done ? "Pendiente" : "Hecha", systemImage: "checkmark") { if let k = store.ideas.firstIndex(of: i) { store.ideas[k].done.toggle() } }; Button("Eliminar", systemImage: "trash", role: .destructive) { store.ideas.removeAll { $0.id == i.id } } }
                }
            }.padding(.horizontal, 16).padding(.bottom, 90)
        }
        .overlay(alignment: .bottomTrailing) { Button { edit = Idea(color: Int.random(in: 0..<6)) } label: { Image(systemName: "plus").font(.system(size: 22, weight: .bold)).foregroundStyle(Color(uiColor: .systemBackground)).frame(width: 56, height: 56).background(Color.primary, in: RoundedRectangle(cornerRadius: 17)) }.padding(18).accessibilityLabel("Idea nueva") }
        .sheet(item: $edit) { i in IdeaEditor(i: i, make: { x in save(x); edit = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { make(x) } }, done: { x in save(x); edit = nil }) }
    }
    func save(_ x: Idea) {
        if x.title.isEmpty && x.body.isEmpty { store.ideas.removeAll { $0.id == x.id }; return }
        if let k = store.ideas.firstIndex(where: { $0.id == x.id }) { store.ideas[k] = x } else { store.ideas.insert(x, at: 0) }
    }
}
struct IdeaEditor: View {
    @State var i: Idea
    let make: (Idea) -> Void, done: (Idea) -> Void
    @FocusState private var f: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { ForEach(0..<6, id: \.self) { c in Button { i.color = c } label: { Circle().fill(IdeasView.colors[c]).frame(width: 28).overlay { Circle().stroke(.black, lineWidth: i.color == c ? 2.5 : 0.5) } } }; Spacer(); Button("Listo") { done(i) }.font(.headline).foregroundStyle(.black) }
            TextField("Título", text: $i.title).font(.system(size: 22, weight: .bold))
            TextField("Escribe la idea, el guion, los planos…", text: $i.body, axis: .vertical).lineLimit(8...30).focused($f)
            Spacer()
            Button { make(i) } label: { Label("Crear vídeo con esta idea", systemImage: "film").font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 48).background(.black, in: RoundedRectangle(cornerRadius: 13)) }
        }.padding(20).foregroundStyle(.black).background(IdeasView.colors[i.color % 6]).environment(\.colorScheme, .light).onAppear { f = i.title.isEmpty && i.body.isEmpty }.onDisappear { done(i) }
    }
}

// MARK: - Formato y calidad

struct ProjectSettings: View {
    @ObservedObject var m: EditorModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Formato y calidad").font(.headline).frame(maxWidth: .infinity).padding(.top, 20)
            QualityRows(res: Binding(get: { m.p.res }, set: { v in m.edit { $0.res = v } }), fps: Binding(get: { m.p.fps }, set: { v in m.edit { $0.fps = v } }))
            Text("Proporción").font(.system(size: 13, weight: .semibold)).foregroundStyle(.gray).padding(.horizontal, 16)
            CanvasPanel(m: m)
            Spacer()
        }.foregroundStyle(.white).preferredColorScheme(.dark)
    }
}
struct QualityRows: View {
    @Binding var res: Int
    @Binding var fps: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Resolución").font(.system(size: 13, weight: .semibold)).foregroundStyle(.gray).padding(.horizontal, 16)
            seg([(720, "720p"), (1080, "1080p"), (1440, "2K"), (2160, "4K")], $res)
            Text("Fotogramas por segundo").font(.system(size: 13, weight: .semibold)).foregroundStyle(.gray).padding(.horizontal, 16)
            seg([(24, "24"), (25, "25"), (30, "30"), (50, "50"), (60, "60")], $fps)
        }
    }
    func seg(_ a: [(Int, String)], _ b: Binding<Int>) -> some View {
        HStack(spacing: 8) { ForEach(a, id: \.0) { i in Button { b.wrappedValue = i.0 } label: { Text(i.1).font(.system(size: 14, weight: .bold)).foregroundStyle(b.wrappedValue == i.0 ? .black : .white).frame(maxWidth: .infinity).frame(height: 38).background(b.wrappedValue == i.0 ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 10)) }.buttonStyle(.plain) } }.padding(.horizontal, 14)
    }
}

// MARK: - Exportar (como Edits: primero calidad, luego «Elige dónde compartir»)

struct ExportView: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) var dismiss
    @State private var res = 1080
    @State private var fps = 30
    @AppStorage("expCalidad") private var q = 0.6
    @AppStorage("expHEVC") private var hevc = true
    @State private var k: Double?
    @State private var url: URL?
    @State private var err: String?
    @State private var saved = false
    @State private var share = false
    @State private var cover: UIImage?
    @State private var exp: Exporter?
    var body: some View {
        VStack(spacing: 14) {
            HStack { Button { exp?.cancel(); dismiss() } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .bold)).frame(width: 40, height: 40) }.accessibilityLabel("Cerrar"); Spacer() }
            Text(url != nil ? "Elige dónde compartir" : k != nil ? "Exportando…" : "Exportar vídeo").font(.system(size: 21, weight: .bold))
            Text(url != nil ? "Sin marca de agua y con toda la calidad." : k != nil ? "No cierres la app ni bloquees el iPhone." : "\(clock(m.p.duration)) · \(sizeText)").font(.system(size: 14)).foregroundStyle(.gray)
            ZStack {
                Color.chip
                if let u = url { LoopPlayer(url: u) } else if let c = cover { Image(uiImage: c).resizable().scaledToFill() }
                if let k { Color.black.opacity(0.5); ZStack { Circle().stroke(.white.opacity(0.2), lineWidth: 7); Circle().trim(from: 0, to: k).stroke(Color.acc, style: .init(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90)); Text("\(Int(k * 100)) %").font(.title3.weight(.bold)).monospacedDigit() }.frame(width: 104, height: 104) }
            }.aspectRatio(m.p.canvas.aspect, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 16)).frame(maxHeight: 370).padding(.horizontal, 50)
            if let e = err { Text(e).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center).padding(.horizontal, 24) }
            Spacer(minLength: 0)
            if url != nil {
                HStack(spacing: 26) {
                    out(saved ? "checkmark" : "arrow.down.to.line", saved ? "Guardado" : "Guardar") { Task { await save() } }
                    out("camera.metering.center.weighted", "Instagram") { Task { if !saved { await save() }; if let id = await lastID(), let u = URL(string: "instagram://library?LocalIdentifier=\(id)") { await UIApplication.shared.open(u) } } }
                    out("square.and.arrow.up", "Más") { share = true }
                }.padding(.bottom, 26)
            } else if k != nil { Button("Cancelar") { exp?.cancel(); k = nil }.foregroundStyle(.gray).padding(.bottom, 30) } else {
                QualityRows(res: $res, fps: $fps)
                Row(name: "Calidad", value: q) { q = $0 }
                Toggle(isOn: $hevc) { VStack(alignment: .leading, spacing: 2) { Text("Archivo ligero (HEVC)").font(.system(size: 13, weight: .medium)); Text(hevc ? "Pesa menos con la misma calidad" : "H.264: pesa más, pero se abre en cualquier sitio").font(.system(size: 11)).foregroundStyle(.gray) } }.tint(Color.acc).padding(.horizontal, 16)
                Button(action: go) { Text("Exportar").font(.system(size: 16, weight: .bold)).foregroundStyle(.black).frame(maxWidth: .infinity).frame(height: 50).background(.white, in: RoundedRectangle(cornerRadius: 13)) }.padding(.horizontal, 16).padding(.bottom, 14)
            }
        }
        .foregroundStyle(.white).background(Color.ebg.ignoresSafeArea()).preferredColorScheme(.dark)
        .onAppear { res = m.p.res; fps = m.p.fps; Task { cover = await EditorModel.still(m.p, dir: m.dir, at: m.time, short: 480) } }
        .sheet(isPresented: $share) { if let u = url { ShareSheet(items: [u]).presentationDetents([.medium, .large]) } }
    }
    var sizeText: String {
        let s = m.p.canvasSize(short: Double(res)), b = s.width * s.height * Double(fps) * (0.05 + 0.16 * q) * (hevc ? 1 : 1.5) / 8 * m.p.duration
        return "\(Int(s.width))×\(Int(s.height)) · SDR · unos " + ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file)
    }
    func out(_ i: String, _ n: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { VStack(spacing: 8) { Image(systemName: i).font(.system(size: 21, weight: .semibold)).frame(width: 60, height: 60).background(Color.chip, in: RoundedRectangle(cornerRadius: 14)); Text(n).font(.system(size: 12, weight: .semibold)) } }.buttonStyle(.plain)
    }
    func go() {
        err = nil; k = 0; let e = Exporter(); exp = e
        m.edit { $0.res = res; $0.fps = fps }
        Task {
            do { let u = try await e.run(m.p, dir: m.dir, res: res, fps: fps, quality: q, hevc: hevc) { v in DispatchQueue.main.async { if k != nil { k = v } } }; url = u; UINotificationFeedbackGenerator().notificationOccurred(.success) }
            catch is CancellationError {} catch { err = "No se pudo exportar: \(error.localizedDescription)" }
            k = nil
        }
    }
    func save() async {
        guard let u = url, !saved else { return }
        let a = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard a == .authorized || a == .limited else { err = "Activa el permiso de Fotos para PipsVids en Ajustes"; return }
        do { try await PHPhotoLibrary.shared().performChanges { let r = PHAssetCreationRequest.forAsset(); let o = PHAssetResourceCreationOptions(); r.addResource(with: .video, fileURL: u, options: o); lastSaved = r.placeholderForCreatedAsset?.localIdentifier }; saved = true; UINotificationFeedbackGenerator().notificationOccurred(.success) }
        catch { err = "No se pudo guardar: \(error.localizedDescription)" }
    }
    func lastID() async -> String? { lastSaved }
}
private var lastSaved: String?

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
}
struct LoopPlayer: UIViewRepresentable {
    let url: URL
    final class V: UIView { override class var layerClass: AnyClass { AVPlayerLayer.self }; var pl: AVQueuePlayer?, lo: AVPlayerLooper? }
    func makeUIView(context: Context) -> V { let v = V(), p = AVQueuePlayer(); v.lo = AVPlayerLooper(player: p, templateItem: AVPlayerItem(url: url)); (v.layer as! AVPlayerLayer).player = p; (v.layer as! AVPlayerLayer).videoGravity = .resizeAspectFill; v.pl = p; p.play(); return v }
    func updateUIView(_ v: V, context: Context) {}
    static func dismantleUIView(_ v: V, coordinator: ()) { v.pl?.pause() }
}

// MARK: - Recortar

struct CropView: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) var dismiss
    @State private var img: UIImage?
    @State private var r = CropRect()
    @State private var r0 = CropRect()
    @State private var ratio = 0.0
    @State private var rot = 0.0
    var body: some View {
        VStack(spacing: 14) {
            header
            GeometryReader { g in if let i = img { area(i, g.size) } }
            Row(name: "Girar", value: rot, range: -180...180, show: { "\(Int($0))°" }, reset: 0) { rot = $0 }
            Chips(items: Self.ratios, on: ratio) { pick($0) }.padding(.bottom, 20)
        }.foregroundStyle(.white).background(Color.ebg.ignoresSafeArea()).preferredColorScheme(.dark)
        .task {
            guard let c = m.clip else { return }; r = c.crop; r0 = r; rot = c.xf.rot
            let u = m.dir.appendingPathComponent(c.media.file)
            img = c.media.kind == .photo ? UIImage(contentsOfFile: u.path) : await Media.still(u, SpeedMap.source(c, m.localT), max: 1600)
        }
    }
    static let ratios: [(Double, String)] = [(0, "Libre"), (-1, "Original"), (0.5625, "9:16"), (0.75, "3:4"), (0.8, "4:5"), (1, "1:1"), (4.0 / 3.0, "4:3"), (16.0 / 9.0, "16:9")]
    var header: some View {
        HStack {
            Button("Cancelar") { dismiss() }; Spacer(); Text("Recortar").font(.headline); Spacer()
            Button("Hecho") { m.editClip { $0.crop = r; $0.xf.rot = rot }; dismiss() }.fontWeight(.bold)
        }.padding(.horizontal, 16).frame(height: 46)
    }
    func pick(_ x: Double) {
        ratio = x; guard let i = img else { return }
        if x < 0 { r = CropRect(); ratio = 0 } else if x > 0 {
            let a = Double(i.size.width / i.size.height)
            if x > a { r.w = 1; r.h = a / x } else { r.h = 1; r.w = x / a }
            r.x = (1 - r.w) / 2; r.y = (1 - r.h) / 2
        }
        r0 = r
    }
    @ViewBuilder func area(_ i: UIImage, _ g: CGSize) -> some View {
        let a = Double(i.size.width / i.size.height), w = min(Double(g.width) - 40, Double(g.height) * a), h = w / a
        let box = CGRect(x: r.x * w, y: r.y * h, width: r.w * w, height: r.h * h)
        ZStack(alignment: .topLeading) {
            Image(uiImage: i).resizable().frame(width: w, height: h)
            Path { p in p.addRect(CGRect(x: 0, y: 0, width: w, height: h)); p.addRect(box) }.fill(.black.opacity(0.6), style: FillStyle(eoFill: true)).allowsHitTesting(false)
            thirds(box.size).frame(width: box.width, height: box.height).contentShape(Rectangle()).offset(x: box.minX, y: box.minY)
                .gesture(DragGesture().onChanged { d in
                    r.x = min(1 - r0.w, max(0, r0.x + Double(d.translation.width) / w)); r.y = min(1 - r0.h, max(0, r0.y + Double(d.translation.height) / h))
                }.onEnded { _ in r0 = r })
            ForEach(0..<4, id: \.self) { c in handle(c, box, w, h, a) }
        }.frame(width: w, height: h).coordinateSpace(name: "c").position(x: g.width / 2, y: g.height / 2)
    }
    func thirds(_ z: CGSize) -> some View {
        ZStack {
            Rectangle().stroke(.white, lineWidth: 1.5)
            Path { p in
                for k in 1...2 {
                    let x = z.width * CGFloat(k) / 3, y = z.height * CGFloat(k) / 3
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: z.height)); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: z.width, y: y))
                }
            }.stroke(.white.opacity(0.35), lineWidth: 0.7)
        }
    }
    func handle(_ c: Int, _ b: CGRect, _ w: Double, _ h: Double, _ a: Double) -> some View {
        let l = c % 2 == 0, t = c < 2
        return Circle().fill(.white).frame(width: 18).padding(14).contentShape(Rectangle()).position(x: l ? b.minX : b.maxX, y: t ? b.minY : b.maxY)
            .gesture(DragGesture(coordinateSpace: .named("c")).onChanged { d in corner(l, t, Double(d.location.x) / w, Double(d.location.y) / h, a) }.onEnded { _ in r0 = r })
    }
    func corner(_ l: Bool, _ t: Bool, _ px: Double, _ py: Double, _ a: Double) {
        let x = min(1, max(0, px)), y = min(1, max(0, py)), R = r0.x + r0.w, B = r0.y + r0.h
        var n = r0
        if l { n.x = min(R - 0.08, x); n.w = R - n.x } else { n.w = max(0.08, x - r0.x) }
        if t { n.y = min(B - 0.08, y); n.h = B - n.y } else { n.h = max(0.08, y - r0.y) }
        if ratio > 0 {
            n.h = n.w * a / ratio
            let mh = t ? B : 1 - r0.y; if n.h > mh { n.h = mh; n.w = n.h * ratio / a; if l { n.x = R - n.w } }
            if t { n.y = B - n.h }
        }
        r = n
    }
}

// MARK: - Dibujar

struct DrawView: View {
    @ObservedObject var m: EditorModel
    @Environment(\.dismiss) var dismiss
    @State private var cv = PKCanvasView()
    @State private var img: UIImage?
    @State private var color = RGBA(hex: 0xFFD60A)
    @State private var w = 0.25
    @State private var kind = "rotulador"
    var body: some View {
        VStack(spacing: 10) {
            HStack { Button("Cancelar") { dismiss() }; Spacer(); Button { cv.undoManager?.undo() } label: { Image(systemName: "arrow.uturn.backward").frame(width: 40, height: 40) }; Spacer(); Button("Hecho", action: done).fontWeight(.bold) }.padding(.horizontal, 16).frame(height: 46)
            ZStack { Color.black; if let i = img { Image(uiImage: i).resizable() }; Pad(cv: cv, tool: tool) }.aspectRatio(m.p.canvas.aspect, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8)).padding(.horizontal, 12)
            Spacer(minLength: 0)
            Chips(items: [("rotulador", "Rotulador"), ("boli", "Bolígrafo"), ("lapiz", "Lápiz"), ("marcador", "Fluorescente"), ("pincel", "Pluma"), ("goma", "Goma")], on: kind) { kind = $0 }
            Swatches(on: color) { color = $0 }
            Row(name: "Grosor", value: w) { w = $0 }.padding(.bottom, 10)
        }.foregroundStyle(.white).background(Color.ebg.ignoresSafeArea()).preferredColorScheme(.dark)
        .task { img = await EditorModel.still(m.p, dir: m.dir, at: m.time, short: 900) }
    }
    var tool: PKTool {
        let c = UIColor(red: color.r, green: color.g, blue: color.b, alpha: 1), s = CGFloat(2 + w * 38)
        switch kind {
        case "goma": return PKEraserTool(.bitmap, width: s * 1.4)
        case "lapiz": return PKInkingTool(.pencil, color: c, width: s)
        case "marcador": return PKInkingTool(.marker, color: c, width: s * 1.5)
        case "pincel": return PKInkingTool(.fountainPen, color: c, width: s)
        case "boli": return PKInkingTool(.monoline, color: c, width: s * 0.5)
        default: return PKInkingTool(.pen, color: c, width: s)
        }
    }
    func done() {
        let b = cv.bounds; guard !cv.drawing.strokes.isEmpty, b.width > 0 else { dismiss(); return }
        var i: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent { i = cv.drawing.image(from: b, scale: 1440 / b.width) }
        if let i, let r = try? Media.save(i, to: m.dir, png: true) { m.addOverlay([r], scale: 1, sticker: true) }
        dismiss()
    }
    struct Pad: UIViewRepresentable {
        let cv: PKCanvasView, tool: PKTool
        func makeUIView(context: Context) -> PKCanvasView { cv.backgroundColor = .clear; cv.isOpaque = false; cv.drawingPolicy = .anyInput; cv.overrideUserInterfaceStyle = .light; cv.isScrollEnabled = false; return cv }
        func updateUIView(_ v: PKCanvasView, context: Context) { v.tool = tool }
    }
}
