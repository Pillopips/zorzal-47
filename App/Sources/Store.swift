import Foundation
import UIKit

struct Idea: Codable, Hashable, Identifiable {
    var id = newID()
    var title = ""
    var body = ""
    var color = 0
    var date = Date()
    var done = false
}

/// Proyectos e ideas en Documentos (visibles desde la app Archivos)
final class Store: ObservableObject {
    static let shared = Store()
    static let root: URL = {
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        for d in ["Proyectos", "LUT"] { try? FileManager.default.createDirectory(at: u.appendingPathComponent(d), withIntermediateDirectories: true) }
        return u
    }()
    static func dir(_ id: String) -> URL {
        let u = root.appendingPathComponent("Proyectos/\(id)", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    @Published var projects: [Project] = []
    @Published var ideas: [Idea] = [] { didSet { saveIdeas() } }
    private var loading = true

    init() {
        recarga()
        if let d = try? Data(contentsOf: Self.root.appendingPathComponent("ideas.json")), let i = try? JSONDecoder().decode([Idea].self, from: d) { ideas = i }
        loading = false
    }
    /// Vuelve a leer los proyectos del disco (al abrir y tras recuperar una copia)
    func recarga() {
        let base = Self.root.appendingPathComponent("Proyectos")
        projects = ((try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? []).compactMap(Self.load).sorted { $0.modified > $1.modified }
    }
    static func lee(_ id: String) -> Project? { load(root.appendingPathComponent("Proyectos/\(id)")) }
    private static func load(_ d: URL) -> Project? {
        guard let data = try? Data(contentsOf: d.appendingPathComponent("proyecto.json")) else { return nil }
        return try? JSONDecoder().decode(Project.self, from: data)
    }
    private func saveIdeas() {
        guard !loading, let d = try? JSONEncoder().encode(ideas) else { return }
        try? d.write(to: Self.root.appendingPathComponent("ideas.json"), options: .atomic)
    }
    func save(_ p: Project) {
        var p = p; p.modified = Date()
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? e.encode(p) { try? d.write(to: Self.dir(p.id).appendingPathComponent("proyecto.json"), options: .atomic) }
        if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i] = p } else { projects.insert(p, at: 0) }
        projects.sort { $0.modified > $1.modified }
    }
    func delete(_ p: Project) {
        try? FileManager.default.removeItem(at: Self.dir(p.id)); projects.removeAll { $0.id == p.id }
    }
    func duplicate(_ p: Project) {
        var n = p; n.id = newID(); n.name = p.name + " copia"; n.created = Date()
        let to = Self.root.appendingPathComponent("Proyectos/\(n.id)")
        try? FileManager.default.copyItem(at: Self.dir(p.id), to: to)
        save(n)
    }
    func cover(_ p: Project) -> UIImage? { UIImage(contentsOfFile: Self.dir(p.id).appendingPathComponent("portada.jpg").path) }
    func setCover(_ p: Project, _ i: UIImage) { try? i.jpegData(compressionQuality: 0.8)?.write(to: Self.dir(p.id).appendingPathComponent("portada.jpg")); objectWillChange.send() }
    func size(_ p: Project) -> String {
        var t = 0
        if let e = FileManager.default.enumerator(at: Self.dir(p.id), includingPropertiesForKeys: [.fileSizeKey]) {
            for case let u as URL in e { t += (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        }
        return ByteCountFormatter.string(fromByteCount: Int64(t), countStyle: .file)
    }
    /// Todos los archivos que el proyecto necesita. Si un clip gana un archivo nuevo, hay que añadirlo aquí: de esto dependen la limpieza y las copias
    static func usados(_ p: Project) -> Set<String> {
        var used: Set<String> = ["proyecto.json", "portada.jpg"]
        for c in p.main + p.overlays {
            used.insert(c.media.file); if let a = c.audioFile { used.insert(a) }
            if let r = c.reversedFrom { used.insert(r.media.file) }; if let m = c.cut?.matte { used.insert(m) }
            if let f = c.fluido?.file { used.insert(f) }; if let f = c.estab?.file { used.insert(f) }
        }
        for a in p.audios { used.insert(a.file); if let f = a.audioFile { used.insert(f) } }
        return used
    }
    /// Quita del disco lo que el proyecto ya no usa (al cerrarlo)
    func clean(_ p: Project) {
        let used = Self.usados(p)
        for f in (try? FileManager.default.contentsOfDirectory(at: Self.dir(p.id), includingPropertiesForKeys: nil)) ?? [] where !used.contains(f.lastPathComponent) {
            try? FileManager.default.removeItem(at: f)
        }
    }
}
