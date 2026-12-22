import UIKit
import CoreImage

/// Pinta textos y subtítulos: por bloques, por palabras (karaoke) o por letras (máquina de escribir, ola).
final class TextRender {
    static let shared = TextRender()
    private let cache = NSCache<NSString, CIImage>()
    init() { cache.countLimit = 60 }

    struct Line { var range: NSRange; var width: CGFloat }
    struct Layout { var text: NSString; var lines: [Line]; var lineH: CGFloat; var width: CGFloat; var height: CGFloat; var font: UIFont; var attrs: [NSAttributedString.Key: Any] }

    static func font(_ name: String, _ size: CGFloat) -> UIFont { UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: .bold) }

    func layout(_ text: String, _ s: TextStyle, width W: CGFloat) -> Layout {
        let fs = max(4, CGFloat(s.size) * W), f = Self.font(s.font, fs)
        let str = (s.upper ? text.uppercased() : text) as NSString
        let at: [NSAttributedString.Key: Any] = [.font: f, .kern: CGFloat(s.spacing) * fs]
        let maxW = CGFloat(s.maxW) * W
        var lines: [Line] = []
        func w(_ r: NSRange) -> CGFloat { r.length == 0 ? 0 : ceil((str.substring(with: r) as NSString).size(withAttributes: at).width) }
        str.enumerateSubstrings(in: NSRange(location: 0, length: str.length), options: [.byParagraphs]) { _, para, _, _ in
            var start = para.location, end = para.location
            var words: [NSRange] = []
            var i = para.location
            while i < NSMaxRange(para) {
                let sp = str.rangeOfCharacter(from: .whitespaces, options: [], range: NSRange(location: i, length: NSMaxRange(para) - i))
                let e = sp.location == NSNotFound ? NSMaxRange(para) : sp.location
                words.append(NSRange(location: i, length: e - i)); i = e + 1
            }
            for q in words {
                let r = NSRange(location: start, length: NSMaxRange(q) - start)
                if w(r) > maxW, end > start {
                    let l = NSRange(location: start, length: end - start)
                    lines.append(Line(range: l, width: w(l))); start = q.location
                }
                end = NSMaxRange(q)
            }
            let l = NSRange(location: start, length: max(0, end - start))
            lines.append(Line(range: l, width: w(l)))
        }
        if lines.isEmpty { lines = [Line(range: NSRange(location: 0, length: 0), width: fs)] }
        let lh = ceil(f.lineHeight * CGFloat(s.lineGap))
        return Layout(text: str, lines: lines, lineH: lh, width: max(fs * 0.5, lines.map(\.width).max() ?? 0), height: lh * CGFloat(lines.count), font: f, attrs: at)
    }

    /// Tamaño en píxeles del bloque (para el marco de selección)
    func size(_ x: TextItem, canvas: CGSize) -> CGSize {
        let l = layout(x.text.isEmpty ? " " : x.text, x.style, width: canvas.width), p = pad(x.style, l)
        return CGSize(width: l.width + p.box * 2, height: l.height + p.box)
    }
    private func pad(_ s: TextStyle, _ l: Layout) -> (box: CGFloat, all: CGFloat) {
        let fs = l.font.pointSize
        return (fs * 0.32, fs * 0.9 + fs * CGFloat(s.glow) * 0.8)
    }

    func layer(_ x: TextItem, at t: Double, canvas: CGSize) -> CIImage? {
        var v = x.kfs.isEmpty ? x.xf : kfValue(x.kfs, base: x.xf, at: t)
        let pose = Anim.combined(in: x.animIn, out: x.animOut, loop: x.animLoop, t: t, dur: x.dur)
        v.opacity *= pose.opacity
        if v.opacity <= 0.001 || x.text.isEmpty { return nil }
        // Palabra que suena
        var word = -1
        if x.caption, x.style.hl != "no" { for (i, w) in x.words.enumerated() where t >= w.t - 0.02 { word = i } }
        let q = min(3, max(1, v.scale * pose.scale))           // más definición si se amplía
        let qs = (q * 4).rounded(.up) / 4
        let W = canvas.width * qs
        var popK = 0.0
        if x.style.hl == "salto" || x.style.hl == "una", word >= 0, word < x.words.count { popK = (min(1, max(0, (t - x.words[word].t) / 0.16)) * 6).rounded() / 6 }
        let ch = (pose.chars * Double((x.text as NSString).length)).rounded(.up)
        let wave = (pose.wave * 60).rounded() / 60
        var h = Hasher(); h.combine(x.text); h.combine(x.style); h.combine(x.words); h.combine(word); h.combine(popK); h.combine(ch); h.combine(wave); h.combine(W)
        let key = "\(h.finalize())" as NSString
        var img: CIImage
        if let c = cache.object(forKey: key) { img = c } else {
            guard let c = draw(x, W: W, word: word, popK: popK, chars: pose.chars < 1 ? Int(ch) : Int.max, wave: wave) else { return nil }
            cache.setObject(c, forKey: key); img = c
        }
        let e = img.extent
        if pose.blur > 0.01 { img = Renderer.shared.blurred(img, pose.blur * e.height * 0.12, clamp: false) }
        let s = v.scale * pose.scale / qs
        var m = CGAffineTransform(translationX: -e.midX, y: -e.midY)
        m = m.concatenating(.init(scaleX: s * pose.sx, y: s * pose.sy)).concatenating(.init(rotationAngle: -(v.rot + pose.rot) * .pi / 180))
        m = m.concatenating(.init(translationX: canvas.width * (0.5 + v.x + pose.dx), y: canvas.height * (0.5 - v.y - pose.dy)))
        img = img.transformed(by: m)
        return v.opacity < 0.999 ? Renderer.shared.fade(img, v.opacity) : img
    }

    static func ui(_ c: RGBA) -> UIColor { UIColor(red: c.r, green: c.g, blue: c.b, alpha: c.a) }

    private func draw(_ x: TextItem, W: CGFloat, word: Int, popK: Double, chars: Int, wave: Double) -> CIImage? {
        let s = x.style
        var text = x.text
        let single = x.caption && s.hl == "una" && !x.words.isEmpty
        if single { guard word >= 0, word < x.words.count else { return nil }; text = x.words[word].s }
        let l = layout(text, s, width: W), p = pad(s, l), fs = l.font.pointSize
        let size = CGSize(width: ceil(l.width + p.all * 2), height: ceil(l.height + p.all * 2))
        guard size.width < 8000, size.height < 8000 else { return nil }
        // Rango de cada palabra dentro del texto pintado
        var ranges: [NSRange] = []
        if x.caption && !x.words.isEmpty && !single {
            var from = 0
            for w in x.words {
                let ws = (s.upper ? w.s.uppercased() : w.s)
                let r = l.text.range(of: ws, options: [], range: NSRange(location: from, length: l.text.length - from))
                ranges.append(r); if r.location != NSNotFound { from = NSMaxRange(r) }
            }
        }
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = false; fmt.preferredRange = .standard
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { rc in
            let g = rc.cgContext
            func lineX(_ i: Int) -> CGFloat {
                let extra = l.width - l.lines[i].width
                return p.all + (s.align == 0 ? 0 : s.align == 1 ? extra / 2 : extra)
            }
            func attr(_ sub: String, _ c: RGBA) -> NSAttributedString {
                var a = l.attrs; a[.foregroundColor] = Self.ui(c); return NSAttributedString(string: sub, attributes: a)
            }
            let base = (l.lineH - l.font.lineHeight) / 2
            // Fondo
            if s.bg.a > 0.01 {
                Self.ui(s.bg).setFill()
                if s.bgPerLine {
                    for i in l.lines.indices where l.lines[i].width > 0 {
                        let r = CGRect(x: lineX(i) - p.box * 0.7, y: p.all + CGFloat(i) * l.lineH - fs * 0.04, width: l.lines[i].width + p.box * 1.4, height: l.lineH + fs * 0.08)
                        UIBezierPath(roundedRect: r, cornerRadius: r.height * 0.5 * CGFloat(s.bgRound)).fill()
                    }
                } else {
                    let r = CGRect(x: p.all - p.box, y: p.all - p.box * 0.5, width: l.width + p.box * 2, height: l.height + p.box)
                    UIBezierPath(roundedRect: r, cornerRadius: min(r.height, fs * 1.6) * 0.5 * CGFloat(s.bgRound)).fill()
                }
            }
            /// Un trozo de texto con contorno, sombra y brillo
            func piece(_ sub: String, _ at: CGPoint, _ c: RGBA) {
                let a = attr(sub, c)
                func body() {
                    if s.strokeW > 0.01 {
                        var st = l.attrs; st[.strokeColor] = Self.ui(s.strokeColor); st[.strokeWidth] = CGFloat(s.strokeW) * 26; st[.foregroundColor] = Self.ui(s.strokeColor)
                        g.setLineJoin(.round)
                        NSAttributedString(string: sub, attributes: st).draw(at: at)
                    }
                    a.draw(at: at)
                }
                if s.glow > 0.01 {
                    for k in [0.55, 0.25, 0.1] {
                        g.saveGState(); g.setShadow(offset: .zero, blur: fs * CGFloat(s.glow * k * 1.6), color: Self.ui(s.shadowColor).cgColor); body(); g.restoreGState()
                    }
                } else if s.shadow > 0.01 {
                    g.saveGState()
                    let hard = s.shadow > 0.95
                    g.setShadow(offset: CGSize(width: hard ? fs * 0.06 : 0, height: hard ? fs * 0.06 : fs * 0.03), blur: hard ? 0 : fs * 0.22 * CGFloat(s.shadow), color: Self.ui(s.shadowColor).withAlphaComponent(hard ? 1 : 0.8).cgColor)
                    g.beginTransparencyLayer(auxiliaryInfo: nil); body(); g.endTransparencyLayer(); g.restoreGState()
                } else { body() }
            }
            func off(_ i: Int, _ loc: Int) -> CGFloat {
                let r = l.lines[i].range; guard loc > r.location else { return 0 }
                return (l.text.substring(with: NSRange(location: r.location, length: loc - r.location)) as NSString).size(withAttributes: l.attrs).width
            }
            func scaled(_ rect: CGRect, _ k: CGFloat, dy: CGFloat = 0, _ f: () -> Void) {
                g.saveGState(); g.translateBy(x: rect.midX, y: rect.midY + dy); g.scaleBy(x: k, y: k); g.translateBy(x: -rect.midX, y: -rect.midY); f(); g.restoreGState()
            }
            let byWord = x.caption && s.hl != "no" && !single && !ranges.isEmpty
            for i in l.lines.indices {
                let r = l.lines[i].range, y = p.all + CGFloat(i) * l.lineH + base, x0 = lineX(i)
                if wave != 0 || chars != Int.max {
                    var k = r.location
                    while k < NSMaxRange(r) {
                        let cr = l.text.rangeOfComposedCharacterSequence(at: k)
                        defer { k = NSMaxRange(cr) }
                        if k >= chars { continue }
                        let sub = l.text.substring(with: cr), cx = x0 + off(i, cr.location)
                        let rect = CGRect(x: cx, y: y, width: (sub as NSString).size(withAttributes: l.attrs).width, height: l.font.lineHeight)
                        let n = Double(max(1, l.text.length))
                        if wave > 0 {           // entrada: cada letra llega un poco después
                            let q = min(1, max(0, ((1 - wave) * 1.6 - Double(cr.location) / n * 0.6)))
                            if q <= 0 { continue }
                            let e = Ease.f("elastico", q)
                            g.saveGState(); g.setAlpha(min(1, q * 3)); scaled(rect, CGFloat(max(0.05, e)), dy: fs * 0.5 * CGFloat(1 - e)) { piece(sub, rect.origin, s.color) }; g.restoreGState()
                        } else if wave < 0 {
                            let ph = (-wave - 1) * 2 * .pi - Double(cr.location) * 0.55
                            scaled(rect, 1, dy: fs * 0.14 * CGFloat(sin(ph))) { piece(sub, rect.origin, s.color) }
                        } else { piece(sub, rect.origin, s.color) }
                    }
                } else if byWord {
                    for (wi, wr) in ranges.enumerated() where wr.location != NSNotFound && wr.location >= r.location && NSMaxRange(wr) <= NSMaxRange(r) {
                        let sub = l.text.substring(with: wr), wx = x0 + off(i, wr.location)
                        let rect = CGRect(x: wx, y: y, width: (sub as NSString).size(withAttributes: l.attrs).width, height: l.font.lineHeight)
                        let on = wi == word
                        switch s.hl {
                        case "color": piece(sub, rect.origin, on ? s.hlText : s.color)
                        case "caja":
                            if on { Self.ui(s.hlColor).setFill(); UIBezierPath(roundedRect: rect.insetBy(dx: -fs * 0.14, dy: -fs * 0.0), cornerRadius: fs * 0.2).fill() }
                            piece(sub, rect.origin, on ? s.hlText : s.color)
                        case "salto": scaled(rect, on ? CGFloat(1 + 0.16 * sin(popK * .pi) + 0.06 * popK) : 1) { piece(sub, rect.origin, on ? s.hlText : s.color) }
                        case "revelar":
                            g.saveGState(); g.setAlpha(wi <= word ? 1 : 0.0); piece(sub, rect.origin, s.color); g.restoreGState()
                        default: piece(sub, rect.origin, s.color)
                        }
                    }
                } else if single {
                    let rect = CGRect(x: x0, y: y, width: l.lines[i].width, height: l.font.lineHeight)
                    scaled(rect, CGFloat(0.72 + 0.28 * Ease.f("sale", popK))) { piece(l.text.substring(with: r), rect.origin, s.color) }
                } else if r.length > 0 { piece(l.text.substring(with: r), CGPoint(x: x0, y: y), s.color) }
            }
        }
        guard let cg = out.cgImage else { return nil }
        return CIImage(cgImage: cg, options: [.colorSpace: NSNull()])
    }
}
