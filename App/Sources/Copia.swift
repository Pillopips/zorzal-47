import SwiftUI
import UIKit
import Compression
import UniformTypeIdentifiers

/// Copias de seguridad. Son un .zip normal, sin comprimir (los vídeos ya lo están): se abre en cualquier ordenador y servirá para Android y el navegador.
/// Dentro: copia.json, Proyectos/<id>/… , LUT/… y, en la copia de todo, looks.json, ajustes.json e ideas.json
enum Copia {
    struct Ficha: Codable {
        struct Uno: Codable { var id: String; var nombre: String }
        var app = "PipsVids", formato = 1, version = Version.actual, fecha = Date(), proyectos: [Uno] = []
    }
    struct Pieza { let nombre: String; let url: URL; let bytes: Int }
    static let sueltos = ["looks.json", "ajustes.json", "ideas.json"]

    static func bytes(_ u: URL) -> Int { (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
    static func texto(_ b: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file) }
    /// Hay sistemas que contestan 0 a la primera pregunta: vale la mayor de las dos y, si no se sabe, se intenta
    static func libre() -> Int {
        let v = try? Store.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]), n = max(Int(v?.volumeAvailableCapacityForImportantUsage ?? 0), v?.volumeAvailableCapacity ?? 0)
        return n > 0 ? n : Int.max / 4
    }

    /// Lo que hay que guardar: solo los archivos que el proyecto usa de verdad, más los LUT que lleve puestos
    static func piezas(_ ps: [Project], todo: Bool) -> [Pieza] {
        var o: [Pieza] = [], luts: Set<String> = []
        func mete(_ n: String, _ u: URL) { if FileManager.default.fileExists(atPath: u.path) { o.append(Pieza(nombre: n, url: u, bytes: bytes(u))) } }
        for p in ps {
            let d = Store.dir(p.id)
            for f in Store.usados(p).sorted() where !f.isEmpty { mete("Proyectos/\(p.id)/\(f)", d.appendingPathComponent(f)) }
            for f in (p.main + p.overlays).compactMap(\.filter) + p.layers.compactMap(\.filter) where f.id.hasPrefix("lut:") { luts.insert(String(f.id.dropFirst(4))) }
        }
        if todo { luts.formUnion((try? FileManager.default.contentsOfDirectory(atPath: Renderer.lutDir.path)) ?? []); for s in sueltos { mete(s, Store.root.appendingPathComponent(s)) } }
        for l in luts.sorted() where l.lowercased().hasSuffix(".cube") { mete("LUT/" + l, Renderer.lutDir.appendingPathComponent(l)) }
        return o
    }
    static func nombre(_ s: String) -> String { let n = s.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|\n")).joined(separator: "-").trimmingCharacters(in: .whitespaces); return n.isEmpty ? "proyecto" : n }

    /// Hace el archivo en la carpeta temporal y devuelve dónde está
    static func saca(_ ps: [Project], todo: Bool, a carpeta: URL = FileManager.default.temporaryDirectory, _ avance: @escaping (Double) -> Void) async throws -> URL {
        let pz = piezas(ps, todo: todo), total = max(1, pz.reduce(0) { $0 + $1.bytes })
        guard libre() > total + 150_000_000 else { throw Fail("No cabe en el iPhone: hacen falta \(texto(total + 150_000_000)) libres para preparar la copia") }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let u = carpeta.appendingPathComponent("PipsVids - \(todo ? "todos los proyectos" : nombre(ps.first?.name ?? "")) - \(f.string(from: Date())).zip")
        try? FileManager.default.removeItem(at: u)
        return try await Task.detached(priority: .userInitiated) {
            do {
                let z = try ZipOut(u); var hecho = 0
                var fi = Ficha(); fi.proyectos = ps.map { .init(id: $0.id, nombre: $0.name) }
                try z.mete("copia.json", datos: JSONEncoder().encode(fi))
                for p in pz { try Task.checkCancellation(); try z.mete(p.nombre, p.url) { n in hecho += n; avance(min(1, Double(hecho) / Double(total))); try Task.checkCancellation() } }
                try z.cierra(); return u
            } catch { try? FileManager.default.removeItem(at: u); throw error }
        }.valueCancelable()
    }

    struct Resultado { var nuevos: [Project] = [], estaban = 0, malos: [String] = [], extras = 0
        var frase: String {
            var s: [String] = []
            if nuevos.count == 1 { s.append("«\(nuevos[0].name)» ya está en tus proyectos.") } else if nuevos.count > 1 { s.append("\(nuevos.count) proyectos recuperados.") }
            if estaban > 0 { s.append(estaban == 1 ? "Uno ya lo tenías igual y no se ha tocado." : "\(estaban) ya los tenías iguales y no se han tocado.") }
            if extras > 0 { s.append("También tus looks, ajustes, ideas o LUT.") }
            if !malos.isEmpty { s.append("No se han podido recuperar: " + malos.joined(separator: ", ") + ".") }
            return s.isEmpty ? "No había nada nuevo." : s.joined(separator: " ")
        }
    }
    /// Recupera una copia. Nunca pisa lo que ya hay: si el proyecto existe y es distinto, entra como otro aparte
    static func trae(_ zip: URL, _ avance: @escaping (Double) -> Void) async throws -> Resultado {
        try await Task.detached(priority: .userInitiated) { () throws -> Resultado in
            let z = try ZipIn(zip), fm = FileManager.default
            var grupos: [String: [ZipIn.E]] = [:], luts: [ZipIn.E] = [], otros: [String: ZipIn.E] = [:]
            func limpio(_ s: String) -> Bool { !s.isEmpty && !s.hasPrefix(".") && !s.contains("\\") && !s.contains(":") }
            for e in z.es where !e.nombre.hasSuffix("/") && !e.nombre.contains("__MACOSX") {
                // También vale si lo han vuelto a comprimir dentro de otra carpeta
                let c = e.nombre.split(separator: "/").map(String.init)
                guard let f = c.last, limpio(f) else { continue }
                if c.count >= 3, c[c.count - 3] == "Proyectos", limpio(c[c.count - 2]) { grupos[c[c.count - 2], default: []].append(e) }
                else if c.count >= 2, c[c.count - 2] == "LUT", f.lowercased().hasSuffix(".cube") { luts.append(e) }
                else if sueltos.contains(f), c.count <= 2 { otros[f] = e }
            }
            guard !grupos.isEmpty || !otros.isEmpty else { throw Fail("Este archivo no es una copia de PipsVids") }
            let total = max(1, z.es.reduce(0) { $0 + $1.bytes })
            guard libre() > total + 100_000_000 else { throw Fail("No cabe en el iPhone: hacen falta \(texto(total + 100_000_000)) libres") }
            var hecho = 0, r = Resultado()
            let paso: (Int) throws -> Void = { n in hecho += n; avance(min(1, Double(hecho) / Double(total))); try Task.checkCancellation() }
            let tmp = fm.temporaryDirectory.appendingPathComponent("copia-" + newID()); defer { try? fm.removeItem(at: tmp) }
            for (id, l) in grupos.sorted(by: { $0.key < $1.key }) {
                let d = tmp.appendingPathComponent(id); try fm.createDirectory(at: d, withIntermediateDirectories: true)
                do {
                    guard let j = l.first(where: { $0.nombre.hasSuffix("/proyecto.json") }) else { throw Fail("sin proyecto") }
                    try z.saca(j, a: d.appendingPathComponent("proyecto.json"), paso)
                    var p = try JSONDecoder().decode(Project.self, from: Data(contentsOf: d.appendingPathComponent("proyecto.json")))
                    if let ya = Store.lee(p.id), abs(ya.modified.timeIntervalSince(p.modified)) < 1 { r.estaban += 1; hecho += l.reduce(0) { $0 + $1.bytes }; try? fm.removeItem(at: d); continue }
                    for e in l where !e.nombre.hasSuffix("/proyecto.json") { try z.saca(e, a: d.appendingPathComponent(e.nombre.split(separator: "/").last.map(String.init) ?? "x"), paso) }
                    for c in p.main + p.overlays where !fm.fileExists(atPath: d.appendingPathComponent(c.media.file).path) { throw Fail("faltan vídeos") }
                    var to = Store.root.appendingPathComponent("Proyectos/\(p.id)")
                    if fm.fileExists(atPath: to.path) {
                        p.id = newID(); p.name += " (copia)"; to = Store.root.appendingPathComponent("Proyectos/\(p.id)")
                        try JSONEncoder().encode(p).write(to: d.appendingPathComponent("proyecto.json"), options: .atomic)
                    }
                    try fm.moveItem(at: d, to: to); r.nuevos.append(p)
                } catch is CancellationError { throw CancellationError() } catch {
                    let n = (try? JSONDecoder().decode(Project.self, from: Data(contentsOf: d.appendingPathComponent("proyecto.json"))))?.name ?? id
                    r.malos.append("«\(n)»"); try? fm.removeItem(at: d)
                }
            }
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            for e in luts { let u = Renderer.lutDir.appendingPathComponent(e.nombre.split(separator: "/").last.map(String.init) ?? "x"); if !fm.fileExists(atPath: u.path) { try z.saca(e, a: u, paso); r.extras += 1 } }
            var suelto: [String: Data] = [:]
            for (n, e) in otros { let u = tmp.appendingPathComponent(n); try z.saca(e, a: u, paso); suelto[n] = try? Data(contentsOf: u) }
            let s = suelto
            r.extras += await MainActor.run { () -> Int in
                // Se añade lo que falte, sin tocar lo que ya hubiera
                func junta<X: Codable & Identifiable>(_ n: String, _ hay: [X]) -> [X]? where X.ID == String {
                    guard let d = s[n], let v = try? JSONDecoder().decode([X].self, from: d) else { return nil }
                    let ids = Set(hay.map(\.id)), mas = v.filter { !ids.contains($0.id) }; return mas.isEmpty ? nil : hay + mas
                }
                var k = 0
                if let v = junta("looks.json", Looks.shared.todos) { Looks.shared.todos = v; k += 1 }
                if let v = junta("ajustes.json", Guardados.shared.todos) { Guardados.shared.todos = v; k += 1 }
                if let v = junta("ideas.json", Store.shared.ideas) { Store.shared.ideas = v; k += 1 }
                Store.shared.recarga(); return k
            }
            return r
        }.valueCancelable()
    }
}
extension Task where Failure == Error {
    /// Espera el resultado y, si se cancela quien espera, cancela también el trabajo
    func valueCancelable() async throws -> Success { try await withTaskCancellationHandler { try await value } onCancel: { cancel() } }
}

// MARK: - Escribir y leer .zip (también de más de 4 GB)

private extension Data {
    mutating func pon<X: FixedWidthInteger>(_ v: X) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    func num<X: FixedWidthInteger>(_ i: Int, _ t: X.Type) -> X { var v: X = 0; let n = MemoryLayout<X>.size; guard i >= 0, i + n <= count else { return 0 }; _ = Swift.withUnsafeMutableBytes(of: &v) { copyBytes(to: $0, from: (startIndex + i)..<(startIndex + i + n)) }; return X(littleEndian: v) }
}
private let M32 = UInt64(UInt32.max)

final class ZipOut {
    private let h: FileHandle
    private var pos: UInt64 = 0
    private struct E { let n: Data; let crc: UInt32; let size: UInt64; let off: UInt64 }
    private var es: [E] = []
    private let hora: UInt16, dia: UInt16
    init(_ u: URL) throws {
        FileManager.default.createFile(atPath: u.path, contents: nil); h = try FileHandle(forWritingTo: u)
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
        let hh = c.hour ?? 0, mm = c.minute ?? 0, ss = c.second ?? 0, aa = max(0, (c.year ?? 1980) - 1980), me = c.month ?? 1, dd = c.day ?? 1
        let h2: Int = (hh << 11) | (mm << 5) | (ss / 2), d2: Int = (aa << 9) | (me << 5) | dd
        hora = UInt16(truncatingIfNeeded: h2); dia = UInt16(truncatingIfNeeded: d2)
    }
    private func cabeza(_ n: Data, _ size: UInt64) -> Data {
        let z = size >= M32; var d = Data()
        d.pon(UInt32(0x04034b50)); d.pon(UInt16(z ? 45 : 20)); d.pon(UInt16(0x0800)); d.pon(UInt16(0)); d.pon(hora); d.pon(dia); d.pon(UInt32(0))
        d.pon(z ? UInt32.max : UInt32(size)); d.pon(z ? UInt32.max : UInt32(size)); d.pon(UInt16(n.count)); d.pon(UInt16(z ? 20 : 0)); d.append(n)
        if z { d.pon(UInt16(1)); d.pon(UInt16(16)); d.pon(size); d.pon(size) }
        return d
    }
    func mete(_ nombre: String, datos: Data) throws {
        let n = Data(nombre.utf8), crc = datos.withUnsafeBytes { pv_crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, datos.count) }
        var c = cabeza(n, UInt64(datos.count)); c.replaceSubrange(14..<18, with: Swift.withUnsafeBytes(of: crc.littleEndian) { Data($0) })
        es.append(E(n: n, crc: crc, size: UInt64(datos.count), off: pos)); try h.write(contentsOf: c + datos); pos += UInt64(c.count + datos.count)
    }
    func mete(_ nombre: String, _ u: URL, _ avance: (Int) throws -> Void) throws {
        let r = try FileHandle(forReadingFrom: u); defer { try? r.close() }
        let size = try r.seekToEnd(); try r.seek(toOffset: 0)
        let n = Data(nombre.utf8), c = cabeza(n, size), off = pos
        try h.write(contentsOf: c); pos += UInt64(c.count)
        var crc: UInt32 = 0, falta = size
        while falta > 0 {
            let k = try autoreleasepool { () -> Int in
                guard let d = try r.read(upToCount: Int(min(falta, 2_097_152))), !d.isEmpty else { return 0 }
                crc = d.withUnsafeBytes { pv_crc32(crc, $0.bindMemory(to: UInt8.self).baseAddress, d.count) }
                try h.write(contentsOf: d); return d.count
            }
            guard k > 0 else { throw Fail("No se pudo leer «\(u.lastPathComponent)»") }
            falta -= UInt64(k); pos += UInt64(k); try avance(k)
        }
        // La suma va en la cabecera, que ya está escrita
        try h.seek(toOffset: off + 14); try h.write(contentsOf: Swift.withUnsafeBytes(of: crc.littleEndian) { Data($0) }); try h.seek(toOffset: pos)
        es.append(E(n: n, crc: crc, size: size, off: off))
    }
    func cierra() throws {
        let ini = pos; var d = Data()
        for e in es {
            var x = Data(); let gs = e.size >= M32, go = e.off >= M32
            if gs { x.pon(e.size); x.pon(e.size) }; if go { x.pon(e.off) }
            d.pon(UInt32(0x02014b50)); d.pon(UInt16(45)); d.pon(UInt16(x.isEmpty ? 20 : 45)); d.pon(UInt16(0x0800)); d.pon(UInt16(0)); d.pon(hora); d.pon(dia); d.pon(e.crc)
            d.pon(gs ? UInt32.max : UInt32(e.size)); d.pon(gs ? UInt32.max : UInt32(e.size)); d.pon(UInt16(e.n.count)); d.pon(UInt16(x.isEmpty ? 0 : x.count + 4)); d.pon(UInt16(0)); d.pon(UInt16(0)); d.pon(UInt16(0)); d.pon(UInt32(0))
            d.pon(go ? UInt32.max : UInt32(e.off)); d.append(e.n)
            if !x.isEmpty { d.pon(UInt16(1)); d.pon(UInt16(x.count)); d.append(x) }
        }
        let tam = UInt64(d.count), n = es.count, grande = ini >= M32 || tam >= M32 || n >= 65535
        if grande {
            d.pon(UInt32(0x06064b50)); d.pon(UInt64(44)); d.pon(UInt16(45)); d.pon(UInt16(45)); d.pon(UInt32(0)); d.pon(UInt32(0)); d.pon(UInt64(n)); d.pon(UInt64(n)); d.pon(tam); d.pon(ini)
            d.pon(UInt32(0x07064b50)); d.pon(UInt32(0)); d.pon(ini + tam); d.pon(UInt32(1))
        }
        d.pon(UInt32(0x06054b50)); d.pon(UInt16(0)); d.pon(UInt16(0)); d.pon(UInt16(min(n, 65535))); d.pon(UInt16(min(n, 65535)))
        d.pon(grande ? UInt32.max : UInt32(tam)); d.pon(grande ? UInt32.max : UInt32(ini)); d.pon(UInt16(0))
        try h.write(contentsOf: d); try h.close()
    }
}

final class ZipIn {
    struct E { let nombre: String; let metodo: Int; let crc: UInt32; let guardado: UInt64; let bytes: Int; let off: UInt64 }
    private let h: FileHandle
    private(set) var es: [E] = []
    init(_ u: URL) throws {
        h = try FileHandle(forReadingFrom: u)
        let fin = try h.seekToEnd(), k = min(fin, 66_000); try h.seek(toOffset: fin - k)
        let malo = Fail("El archivo está incompleto o no es una copia de PipsVids")
        guard let cola = try h.readToEnd(), cola.count > 21 else { throw malo }
        var i = cola.count - 22; while i >= 0, cola.num(i, UInt32.self) != 0x06054b50 { i -= 1 }
        guard i >= 0 else { throw malo }
        var n = UInt64(cola.num(i + 10, UInt16.self)), tam = UInt64(cola.num(i + 12, UInt32.self)), ini = UInt64(cola.num(i + 16, UInt32.self))
        if i >= 20, cola.num(i - 20, UInt32.self) == 0x07064b50 {
            try h.seek(toOffset: cola.num(i - 12, UInt64.self))
            if let z = try h.read(upToCount: 56), z.num(0, UInt32.self) == 0x06064b50 { n = z.num(32, UInt64.self); tam = z.num(40, UInt64.self); ini = z.num(48, UInt64.self) }
        }
        guard ini + tam <= fin, tam < 200_000_000 else { throw malo }
        try h.seek(toOffset: ini); let d = try h.read(upToCount: Int(tam)) ?? Data(); var p = 0
        for _ in 0..<n {
            guard d.num(p, UInt32.self) == 0x02014b50 else { throw malo }
            let nl = Int(d.num(p + 28, UInt16.self)), xl = Int(d.num(p + 30, UInt16.self)), cl = Int(d.num(p + 32, UInt16.self))
            guard p + 46 + nl + xl + cl <= d.count else { throw malo }
            var c = UInt64(d.num(p + 20, UInt32.self)), s = UInt64(d.num(p + 24, UInt32.self)), o = UInt64(d.num(p + 42, UInt32.self))
            var x = p + 46 + nl; let xf = x + xl
            while x + 4 <= xf {
                let id = d.num(x, UInt16.self), l = Int(d.num(x + 2, UInt16.self)); var q = x + 4
                if id == 1 { if s == M32 { s = d.num(q, UInt64.self); q += 8 }; if c == M32 { c = d.num(q, UInt64.self); q += 8 }; if o == M32 { o = d.num(q, UInt64.self) } }
                x += 4 + l
            }
            let nb = d.subdata(in: (d.startIndex + p + 46)..<(d.startIndex + p + 46 + nl))
            es.append(E(nombre: (String(data: nb, encoding: .utf8) ?? String(data: nb, encoding: .isoLatin1) ?? "").replacingOccurrences(of: "\\", with: "/"), metodo: Int(d.num(p + 10, UInt16.self)), crc: d.num(p + 16, UInt32.self), guardado: c, bytes: Int(clamping: s), off: o))
            p += 46 + nl + xl + cl
        }
    }
    deinit { try? h.close() }
    func saca(_ e: E, a u: URL, _ avance: (Int) throws -> Void) throws {
        try h.seek(toOffset: e.off)
        guard let c = try h.read(upToCount: 30), c.num(0, UInt32.self) == 0x04034b50 else { throw Fail("El archivo está dañado") }
        guard e.metodo == 0 || e.metodo == 8 else { throw Fail("Compresión desconocida") }
        try h.seek(toOffset: e.off + 30 + UInt64(c.num(26, UInt16.self)) + UInt64(c.num(28, UInt16.self)))
        FileManager.default.createFile(atPath: u.path, contents: nil)
        let w = try FileHandle(forWritingTo: u); defer { try? w.close() }
        var falta = e.guardado, crc: UInt32 = 0, hechos = 0
        func escribe(_ d: Data) throws {
            guard !d.isEmpty else { return }
            crc = d.withUnsafeBytes { pv_crc32(crc, $0.bindMemory(to: UInt8.self).baseAddress, d.count) }
            try w.write(contentsOf: d); hechos += d.count; try avance(d.count)
        }
        var cola = Data()       // lo descomprimido que falta por escribir
        let f = e.metodo == 8 ? try OutputFilter(.decompress, using: .zlib) { d in if let d { cola.append(d) } } : nil
        while falta > 0 {
            let k = try autoreleasepool { () -> Int in
                guard let d = try h.read(upToCount: Int(min(falta, 2_097_152))), !d.isEmpty else { return 0 }
                if let f { try f.write(d); try escribe(cola); cola = Data() } else { try escribe(d) }
                return d.count
            }
            guard k > 0 else { throw Fail("El archivo está incompleto") }
            falta -= UInt64(k)
        }
        if let f { try f.finalize(); try escribe(cola) }
        guard crc == e.crc, hechos == e.bytes else { try? FileManager.default.removeItem(at: u); throw Fail("«\(u.lastPathComponent)» está dañado en la copia") }
    }
}

// MARK: - Pantalla

@MainActor final class CopiaModel: ObservableObject {
    @Published var ocupado: (texto: String, k: Double)?
    @Published var aviso: String?
    private var tarea: Task<Void, Never>?
    private func corre(_ t: String, _ f: @escaping (@escaping (Double) -> Void) async throws -> String?) {
        ocupado = (t, 0); UIApplication.shared.isIdleTimerDisabled = true
        var ultimo = -1.0
        tarea = Task {
            do { let s = try await f { k in if k - ultimo > 0.004 || k >= 1 { ultimo = k; Task { @MainActor in if self.ocupado != nil { self.ocupado?.k = k } } } }; if let s { aviso = s } }
            catch is CancellationError {} catch { aviso = error.localizedDescription }
            ocupado = nil; UIApplication.shared.isIdleTimerDisabled = false
        }
    }
    func cancela() { tarea?.cancel(); ocupado = nil }
    func saca(_ ps: [Project], todo: Bool) {
        corre(todo ? "Preparando la copia de todo…" : "Preparando la copia…") { pr in
            let u = try await Copia.saca(ps, todo: todo, pr); try Task.checkCancellation()
            Archivos.guardar(u) { ok in try? FileManager.default.removeItem(at: u); if ok { self.aviso = "Copia guardada. Para recuperarla: Proyectos → icono de la caja → «Recuperar una copia»." } }
            return nil
        }
    }
    func trae() {
        Archivos.elegir([.zip, .data]) { u in
            self.corre("Recuperando la copia…") { pr in defer { try? FileManager.default.removeItem(at: u) }; return try await Copia.trae(u, pr).frase }
        }
    }
}

/// Guardar todo o recuperar una copia. El tamaño se dice antes de empezar
struct CopiaView: View {
    @ObservedObject var store: Store
    @ObservedObject var c: CopiaModel
    @Environment(\.dismiss) var dismiss
    @State private var peso: Int?
    init(store: Store, c: CopiaModel) { self.store = store; self.c = c }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("Copia de seguridad").font(.system(size: 21, weight: .bold)); Spacer(); Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 40, height: 40) }.accessibilityLabel("Cerrar") }
            Text("Si borras la app o falla una reinstalación, los proyectos se pierden. Con una copia en Archivos o en iCloud Drive los recuperas enteros, con sus vídeos.").font(.system(size: 14)).foregroundStyle(.gray)
            boton("arrow.up.doc", "Guardar todos los proyectos", store.projects.isEmpty ? "Todavía no hay ninguno" : "\(store.projects.count == 1 ? "1 proyecto" : "\(store.projects.count) proyectos") · " + (peso.map { "ocupa " + Copia.texto($0) } ?? "calculando…"), !store.projects.isEmpty) { dismiss(); let p = store.projects; luego { c.saca(p, todo: true) } }
            boton("arrow.down.doc", "Recuperar una copia", "Lo que ya tengas no se toca ni se borra", true) { dismiss(); luego { c.trae() } }
            Text("Para guardar solo uno: los tres puntos del proyecto → «Guardar copia».").font(.system(size: 12)).foregroundStyle(.gray)
            Spacer(minLength: 0)
        }.padding(20).padding(.top, 6).tint(.primary)
        .task { let p = store.projects; peso = await Task.detached { Copia.piezas(p, todo: true).reduce(0) { $0 + $1.bytes } }.value }
    }
    func luego(_ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: f) }
    func boton(_ i: String, _ n: String, _ s: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            HStack(spacing: 14) { Image(systemName: i).font(.system(size: 21, weight: .semibold)).frame(width: 30); VStack(alignment: .leading, spacing: 3) { Text(n).font(.system(size: 16, weight: .semibold)); Text(s).font(.system(size: 12)).foregroundStyle(.gray) }; Spacer() }
                .padding(.horizontal, 16).frame(height: 68).background(.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 14)).opacity(on ? 1 : 0.45).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!on)
    }
}
