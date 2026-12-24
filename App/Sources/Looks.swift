import SwiftUI
import CoreImage

/// Un look completo guardado por el usuario: todo lo que cambia el aspecto de un clip, para ponerlo de un toque en cualquier proyecto
struct Look: Codable, Hashable, Identifiable {
    var id = newID()
    var name: String
    var filter: FilterUse? = nil
    var fx: [FXUse] = []                 // película, cinta, grano y efectos, en el mismo orden que en el clip
    var adjust: [String: Double] = [:]
    var marco: MarcoUse? = nil

    init(_ name: String, _ c: Clip) { self.name = name; filter = c.filter; fx = c.fx; adjust = c.adjust; marco = c.marco }
    func pon(_ c: inout Clip) { c.filter = filter; c.fx = fx; c.adjust = adjust; c.marco = marco }
    static func quita(_ c: inout Clip) { c.filter = nil; c.fx = []; c.adjust = [:]; c.marco = nil }
    static func tiene(_ c: Clip) -> Bool { c.filter != nil || !c.fx.isEmpty || !c.adjust.isEmpty || c.marco != nil }
    func es(_ c: Clip) -> Bool { c.filter == filter && c.fx == fx && c.adjust == adjust && c.marco == marco }
    /// Qué lleva, en palabras
    var lleva: String {
        var s: [String] = []
        if let f = filter { s.append(Catalog.filterName(f.id)) }
        s += fx.compactMap { Catalog.fxDef($0.id)?.name }
        if !adjust.isEmpty { s.append("Ajustes") }
        if let m = marco, let d = Catalog.marcos.first(where: { $0.id == m.id }) { s.append("Marco " + d.name) }
        return s.joined(separator: " · ")
    }
    /// En el mismo orden que al pintar un clip
    func pinta(_ i: CIImage) -> CIImage {
        let R = Renderer.shared; var o = i
        if !adjust.isEmpty { o = R.adjust(o, adjust, 0) }
        if let f = filter { o = R.filter(o, f) }
        for f in fx { o = R.effect(o, f, 0.37) }
        if let m = marco { o = R.marco(o.cropped(to: i.extent), m, 0) }
        return o
    }
}

final class Looks: ObservableObject {
    static let shared = Looks()
    @Published var todos: [Look] = [] { didSet { if let d = try? JSONEncoder().encode(todos) { try? d.write(to: Self.url, options: .atomic) } } }
    private static var url: URL { Store.root.appendingPathComponent("looks.json") }
    init() { if let d = try? Data(contentsOf: Self.url), let t = try? JSONDecoder().decode([Look].self, from: d) { todos = t } }
}

struct LooksPanel: View {
    @ObservedObject var m: EditorModel
    @ObservedObject var baker: Baker
    @ObservedObject private var libro = Looks.shared
    @State private var pide = false
    @State private var nombre = ""
    @State private var cambia: Look?
    init(m: EditorModel, baker: Baker) { self.m = m; self.baker = baker }
    var body: some View {
        let c = m.clip, hay = c.map(Look.tiene) ?? false, nuevo = hay && !libro.todos.contains { l in c.map(l.es) ?? false }
        VStack(spacing: 10) {
            Button { nombre = "Look \(libro.todos.count + 1)"; pide = true } label: {
                HStack(spacing: 9) { Image(systemName: "bookmark.fill"); Text(!hay ? "Este clip todavía no lleva ningún look" : nuevo ? "Guardar el look de este clip" : "Este look ya está guardado") }.font(.system(size: 15, weight: .bold)).foregroundStyle(nuevo ? .black : .white).frame(maxWidth: .infinity).frame(height: 44).background(nuevo ? Color.white : .chip, in: RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(.plain).disabled(!nuevo).padding(.horizontal, 16)
            if libro.todos.isEmpty {
                Text("Pon a un clip el filtro, la película y los ajustes que quieras y guárdalo aquí con un nombre. Luego lo tendrás en todos tus proyectos.").font(.footnote).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 34).padding(.top, 14)
            } else {
                ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
                    Thumb(image: nil, name: "Ninguno", on: !hay) { pon { Look.quita(&$0) } }
                    ForEach(libro.todos) { l in
                        Thumb(image: baker.img["k" + clave(l)], name: l.name, on: c.map(l.es) ?? false) { m.haptic.selectionChanged(); pon { l.pon(&$0) } }
                            .onAppear { baker.ask("k" + clave(l)) { l.pinta($0) } }
                            .contextMenu {
                                Section(l.lleva) {
                                    Button("Cambiar nombre", systemImage: "pencil") { nombre = l.name; cambia = l }
                                    if nuevo, let c { Button("Cambiarlo por el de este clip", systemImage: "arrow.triangle.2.circlepath") { if let i = libro.todos.firstIndex(of: l) { var n = Look(l.name, c); n.id = l.id; libro.todos[i] = n } } }
                                    Button("Borrar", systemImage: "trash", role: .destructive) { libro.todos.removeAll { $0.id == l.id } }
                                }
                            }
                    }
                }.padding(.horizontal, 16).padding(.bottom, 10) }
                Text("Deja el dedo sobre uno para cambiarle el nombre o borrarlo").font(.system(size: 11)).foregroundStyle(.gray).padding(.bottom, 4)
            }
        }
        .alert("Guardar look", isPresented: $pide) {
            TextField("Nombre", text: $nombre)
            Button("Guardar") { if let c = m.clip { libro.todos.insert(Look(nombre.isEmpty ? "Look" : nombre, c), at: 0); m.haptic.selectionChanged() } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text(m.clip.map { "Lleva: " + Look("", $0).lleva } ?? "") }
        .alert("Nombre del look", isPresented: Binding(get: { cambia != nil }, set: { if !$0 { cambia = nil } })) {
            TextField("Nombre", text: $nombre)
            Button("Guardar") { if let l = cambia, !nombre.isEmpty, let i = libro.todos.firstIndex(where: { $0.id == l.id }) { libro.todos[i].name = nombre }; cambia = nil }
            Button("Cancelar", role: .cancel) { cambia = nil }
        }
    }
    private func pon(_ f: (inout Clip) -> Void) { let vx = EditorModel.llevaVX(m.clip); m.editClip(nil, f); m.sonidoConLook(antes: vx) }
    /// Si el look cambia, la miniatura se rehace
    private func clave(_ l: Look) -> String { var x = l; x.name = ""; return "\(l.id)\(x.hashValue)" }
}
