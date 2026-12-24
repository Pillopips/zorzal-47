import SwiftUI
import UIKit

struct Novedad: Codable, Identifiable { let v: String; let t: [String]; var id: String { v } }

/// Qué versión hay puesta, qué trae cada una y si ha salido otra. Se mira en el release de GitHub, sin cuenta; sin conexión no pasa nada
@MainActor final class Version: ObservableObject {
    static let shared = Version()
    nonisolated static let actual = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    static let ipa = URL(string: "https://github.com/Pillopips/zorzal-47/releases/download/ultima/zorzal.ipa")!
    private static let api = URL(string: "https://api.github.com/repos/Pillopips/zorzal-47/releases/tags/ultima")!
    let todas: [Novedad]
    @Published private(set) var nueva: String?          // solo si es más alta que la puesta
    @Published private(set) var nota: [String] = []
    @Published private(set) var mirando = false
    @Published private(set) var visto: Bool
    private let d = UserDefaults.standard

    init() {
        todas = Bundle.main.url(forResource: "novedades", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Novedad].self, from: $0) } ?? []
        visto = d.string(forKey: "novedadesVistas") == Self.actual
        pon(d.string(forKey: "ultimaVersion"), d.stringArray(forKey: "ultimaNota") ?? [])
    }
    /// Por números: la 0.10 va después de la 0.9
    nonisolated static func mayor(_ a: String, _ b: String) -> Bool {
        func n(_ s: String) -> [Int] { s.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 } }
        let x = n(a), y = n(b)
        for i in 0..<max(x.count, y.count) { let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0; if p != q { return p > q } }
        return false
    }
    private func pon(_ v: String?, _ t: [String]) { if let v, Self.mayor(v, Self.actual) { nueva = v; nota = t } else { nueva = nil; nota = [] } }
    func vistas() { d.set(Self.actual, forKey: "novedadesVistas"); visto = true }

    /// Como mucho cada tres horas, salvo que se pida
    @discardableResult func mira(ya: Bool = false) async -> Bool {
        guard !mirando, ya || Date().timeIntervalSince1970 - d.double(forKey: "ultimaMirada") > 10_800 else { return false }
        mirando = true; defer { mirando = false }
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 8; c.timeoutIntervalForResource = 12; c.waitsForConnectivity = false
        struct R: Decodable { let name: String; let body: String? }
        guard let (x, r) = try? await URLSession(configuration: c).data(from: Self.api), (r as? HTTPURLResponse)?.statusCode == 200, let q = try? JSONDecoder().decode(R.self, from: x) else { return false }
        d.set(Date().timeIntervalSince1970, forKey: "ultimaMirada")
        let t = (q.body ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("- ") }.map { String($0.dropFirst(2)) }
        d.set(q.name, forKey: "ultimaVersion"); d.set(t, forKey: "ultimaNota"); pon(q.name, t); return true
    }
}

/// Número pequeño junto al título. Con punto si hay novedades sin leer, y amarillo si hay otra versión
struct VersionChip: View {
    @ObservedObject var v = Version.shared
    let f: () -> Void
    var body: some View {
        Button(action: f) {
            HStack(spacing: 5) {
                if v.nueva != nil { Image(systemName: "arrow.down.circle.fill").font(.system(size: 12, weight: .bold)) } else if !v.visto { Circle().fill(Color.acc).frame(width: 6, height: 6) }
                Text(verbatim: v.nueva.map { "Hay \($0)" } ?? Version.actual).font(.system(size: 12, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(v.nueva != nil ? Color.black : .gray).padding(.horizontal, 9).frame(height: 24).background(v.nueva != nil ? Color.acc : .gray.opacity(0.15), in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityLabel("Versión \(Version.actual)")
    }
}

struct NovedadesView: View {
    @ObservedObject var v = Version.shared
    @Environment(\.dismiss) var dismiss
    @State private var copiado = false
    @State private var dice: String?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack { VStack(alignment: .leading, spacing: 2) { Text("Novedades").font(.system(size: 24, weight: .bold)); Text("Tienes la versión \(Version.actual)").font(.system(size: 13)).foregroundStyle(.gray) }; Spacer(); Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 40, height: 40) }.accessibilityLabel("Cerrar") }
                if let n = v.nueva {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Ya está la \(n)").font(.system(size: 18, weight: .bold))
                        lista(v.nota)
                        HStack(spacing: 10) {
                            Button { UIApplication.shared.open(Version.ipa) } label: { Text("Descargar el IPA").font(.system(size: 15, weight: .bold)).foregroundStyle(.black).frame(maxWidth: .infinity).frame(height: 44).background(Color.acc, in: RoundedRectangle(cornerRadius: 12)) }
                            Button { UIPasteboard.general.url = Version.ipa; copiado = true } label: { Text(copiado ? "Copiado" : "Copiar enlace").font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity).frame(height: 44).background(.gray.opacity(0.2), in: RoundedRectangle(cornerRadius: 12)) }
                        }.buttonStyle(.plain)
                        Text("Se instala encima con Sideloadly y no se pierde nada. Por si acaso, haz antes una copia de tus proyectos.").font(.system(size: 12)).foregroundStyle(.gray)
                    }.padding(16).background(.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                } else {
                    Button { Task { dice = await v.mira(ya: true) ? "Tienes la última" : "Ahora no hay conexión con GitHub" } } label: { Text(v.mirando ? "Mirando…" : dice ?? "Buscar una versión nueva").font(.system(size: 14, weight: .semibold)).padding(.horizontal, 14).frame(height: 36).background(.gray.opacity(0.15), in: Capsule()) }.buttonStyle(.plain).disabled(v.mirando)
                }
                ForEach(v.todas) { n in
                    VStack(alignment: .leading, spacing: 8) { Text(n.v).font(.system(size: 17, weight: .bold).monospacedDigit()); lista(n.t) }
                }
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }.tint(.primary).onAppear { v.vistas() }
    }
    func lista(_ t: [String]) -> some View {
        VStack(alignment: .leading, spacing: 7) { ForEach(t, id: \.self) { s in HStack(alignment: .firstTextBaseline, spacing: 9) { Circle().fill(.gray).frame(width: 4, height: 4).offset(y: -3); Text(s).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true) } } }
    }
}
