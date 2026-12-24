import SwiftUI
import Combine
import AVFoundation

enum K {   // colores de la casa
    static let bg = UIColor(red: 0.043, green: 0.063, blue: 0.078, alpha: 1)
    static let row = UIColor(red: 0.098, green: 0.118, blue: 0.137, alpha: 1)
    static let yellow = UIColor(red: 1, green: 0.83, blue: 0.1, alpha: 1)
    static let text = UIColor(red: 0.45, green: 0.24, blue: 0.96, alpha: 1)
    static let audio = UIColor(red: 0.82, green: 0.0, blue: 0.78, alpha: 1)
    static let fx = UIColor(red: 0.03, green: 0.56, blue: 0.62, alpha: 1)
    static let filt = UIColor(red: 0.18, green: 0.42, blue: 0.95, alpha: 1)
}

struct Timeline: UIViewRepresentable {
    let model: EditorModel
    var onAdd: () -> Void
    func makeUIView(context: Context) -> TimelineUIView { let v = TimelineUIView(model); v.onAdd = onAdd; return v }
    func updateUIView(_ v: TimelineUIView, context: Context) { v.onAdd = onAdd }
}

final class ItemView: UIView {
    let label = UILabel(), badge = UILabel(), wave = CAShapeLayer(), marks = CAShapeLayer(), dots = CAShapeLayer()
    var tiles: [Int: CALayer] = [:]
    var url: URL?
    var clip: Clip? { didSet { if clip != oldValue { segs = nil; tileKey = "" } } }
    /// En clips con curva: desde qué lado se cuentan las miniaturas (el que no se está moviendo)
    var alFinal = false { didSet { if alFinal != oldValue { tileKey = "" } } }
    private var segs: [(src: Double, srcEnd: Double, out: Double, outEnd: Double)]?, tileKey = ""
    var waveKey = ""
    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true; layer.cornerRadius = 5; layer.cornerCurve = .continuous
        label.font = .systemFont(ofSize: 11, weight: .semibold); label.textColor = .white
        badge.font = .systemFont(ofSize: 9, weight: .bold); badge.textColor = .white; badge.backgroundColor = UIColor.black.withAlphaComponent(0.55); badge.layer.cornerRadius = 3; badge.clipsToBounds = true; badge.textAlignment = .center
        wave.fillColor = UIColor.black.withAlphaComponent(0.28).cgColor
        dots.fillColor = K.yellow.cgColor; marks.fillColor = UIColor.white.cgColor; marks.strokeColor = UIColor.black.withAlphaComponent(0.5).cgColor; marks.lineWidth = 0.5
        layer.addSublayer(wave); layer.addSublayer(dots)
        addSubview(label); addSubview(badge); layer.addSublayer(marks); marks.zPosition = 5
        for l in [wave, dots, marks] { l.actions = ["path": NSNull(), "position": NSNull(), "bounds": NSNull()] }
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = CGRect(x: 8, y: 0, width: max(0, bounds.width - 12), height: bounds.height)
        let w = badge.text?.isEmpty ?? true ? 0 : badge.intrinsicContentSize.width + 8
        badge.frame = CGRect(x: 4, y: 4, width: w, height: 14)
    }
    /// Miniaturas solo de lo que se ve
    func showTiles(_ vis: CGRect, pps: CGFloat) {
        guard let c = clip, let url else { return }
        // Cada miniatura está clavada a un momento del original: al recortar no bailan
        let h = bounds.height, W = bounds.width, curva = c.media.kind == .video && (c.curve?.count ?? 0) > 1
        let rate = c.media.kind == .video && !curva ? c.srcDur / max(0.01, c.dur) : 1
        let x0: CGFloat = curva ? (alFinal ? (W / h).rounded(.up) * h - W : 0) : c.media.kind == .video ? CGFloat(c.srcStart / rate) * pps : 0
        let l0 = max(0, vis.minX), l1 = min(W, vis.maxX)
        guard h > 1, l1 > l0 - 2 * h else { return }
        let a = Int(floor((x0 + l0) / h)), b = max(a, Int(ceil((x0 + l1) / h)))
        let key = "\(a)|\(b)|\(x0)|\(W)|\(h)|\(pps)"
        if key == tileKey { return }
        tileKey = key
        if curva, segs == nil { segs = SpeedMap.segments(c) }
        for (i, l) in tiles where i < a || i >= b { l.removeFromSuperlayer(); tiles[i] = nil }
        guard a < b else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for i in a..<b {
            let l = tiles[i] ?? { let l = CALayer(); l.contentsGravity = .resizeAspectFill; l.masksToBounds = true; layer.insertSublayer(l, at: 0); tiles[i] = l; return l }()
            let x = CGFloat(i) * h - x0
            l.frame = CGRect(x: x, y: 0, width: h, height: h)
            var t = 0.0
            if curva, let segs { let o = Double((x + h / 2) / pps), s = segs.first { o <= $0.outEnd } ?? segs[segs.count - 1]; t = s.src + min(1, max(0, (o - s.out) / max(1e-6, s.outEnd - s.out))) * (s.srcEnd - s.src) }
            else if c.media.kind == .video { t = Double((CGFloat(i) + 0.5) * h / pps) * rate }
            // Una miniatura que llega tarde no puede tapar a la que ya toca
            let q = "\(url.lastPathComponent)@\((t * 4).rounded())"
            if l.name == q, l.contents != nil { continue }
            l.name = q
            if let im = Thumbs.shared.get(url, c.media.kind, min(max(0, t), max(0, c.media.duration)), { [weak l] im in if l?.name == q { l?.contents = im.cgImage } }) { l.contents = im.cgImage }
        }
        CATransaction.commit()
    }
    func clearTiles() { guard !tiles.isEmpty else { return }; tiles.values.forEach { $0.removeFromSuperlayer() }; tiles = [:]; tileKey = "" }
}

final class TimelineUIView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    let m: EditorModel
    var onAdd: () -> Void = {}
    private let scroll = UIScrollView(), content = UIView(), head = UIView(), plus = UIButton(type: .system)
    private var items: [Sel: ItemView] = [:], trans: [String: UIButton] = [:], heads: [UIButton] = [], rowBG: [UIView] = []
    private let hl = UIView(), hr = UIView(), border = CAShapeLayer()
    private var bag: Set<AnyCancellable> = []
    private var live: Project?          // lo que se ve mientras se arrastra
    private var base: Project?
    private var auto = false            // desplazamiento hecho por código
    private var rows: [String: CGFloat] = [:], contentH: CGFloat = 0
    private var pinch0: CGFloat = 60, snapped: Double?
    private var reorder: (id: String, order: [String], grab: CGFloat)?
    private var edgeGen: AVAssetImageGenerator?, edgeWant: (() -> Void)?, edgeBusy = false
    private var moveStart = CGPoint.zero, off0: CGFloat = 0, drag: Sel?
    private var p: Project { live ?? m.p }
    private var pps: CGFloat { m.pps }
    private let hSmall: CGFloat = 28, hOver: CGFloat = 40, hMain: CGFloat = 50, gap: CGFloat = 4

    init(_ model: EditorModel) {
        m = model; super.init(frame: .zero)
        backgroundColor = K.bg; clipsToBounds = true
        scroll.delegate = self; scroll.showsHorizontalScrollIndicator = false; scroll.showsVerticalScrollIndicator = false; scroll.alwaysBounceHorizontal = true
        scroll.isDirectionalLockEnabled = true; scroll.decelerationRate = .fast; scroll.contentInsetAdjustmentBehavior = .never
        addSubview(scroll); scroll.addSubview(content)
        head.backgroundColor = .white; head.layer.cornerRadius = 1; head.isUserInteractionEnabled = false; head.layer.shadowOpacity = 0.4; head.layer.shadowRadius = 2; head.layer.shadowOffset = .zero; addSubview(head)
        plus.backgroundColor = .white; plus.tintColor = .black; plus.layer.cornerRadius = 7; plus.setImage(UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)), for: .normal)
        plus.addAction(UIAction { [weak self] _ in self?.onAdd() }, for: .touchUpInside); plus.accessibilityLabel = "Añadir clips"; addSubview(plus)
        for (v, left) in [(hl, true), (hr, false)] {
            v.backgroundColor = K.yellow; v.layer.zPosition = 20
            v.layer.cornerRadius = 5; v.layer.maskedCorners = left ? [.layerMinXMinYCorner, .layerMinXMaxYCorner] : [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
            let bar = UIView(frame: CGRect(x: 6, y: 0, width: 2, height: 14)); bar.backgroundColor = .black; bar.layer.cornerRadius = 1; bar.tag = 9; v.addSubview(bar)
            let g = UIPanGestureRecognizer(target: self, action: #selector(trim)); g.maximumNumberOfTouches = 1; v.addGestureRecognizer(g); scroll.panGestureRecognizer.require(toFail: g); content.addSubview(v)
        }
        border.fillColor = nil; border.strokeColor = K.yellow.cgColor; border.lineWidth = 2; border.zPosition = 19; border.actions = ["path": NSNull()]; content.layer.addSublayer(border)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped)); scroll.addGestureRecognizer(tap)
        let dbl = UITapGestureRecognizer(target: self, action: #selector(doubled)); dbl.numberOfTapsRequired = 2; scroll.addGestureRecognizer(dbl)
        let lp = UILongPressGestureRecognizer(target: self, action: #selector(held)); lp.minimumPressDuration = 0.28; lp.delegate = self; scroll.addGestureRecognizer(lp)
        let pi = UIPinchGestureRecognizer(target: self, action: #selector(pinched)); pi.delegate = self; addGestureRecognizer(pi)
        m.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.setNeedsLayout() }.store(in: &bag)
        m.player.$time.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.follow() }.store(in: &bag)
    }
    required init?(coder: NSCoder) { nil }
    private var half: CGFloat { bounds.width / 2 }
    private var touching: Bool { scroll.isTracking || scroll.isDragging || scroll.isDecelerating }

    private func follow() {
        guard !touching, live == nil, reorder == nil else { return }
        auto = true; scroll.contentOffset.x = CGFloat(m.player.time) * pps - half; auto = false; visible()
    }
    func scrollViewDidScroll(_ s: UIScrollView) {
        visible()
        guard !auto, touching, live == nil, reorder == nil else { return }
        let fps = Double(m.p.fps), t = Double((s.contentOffset.x + half) / pps)
        m.player.seek(min(m.p.duration, max(0, (t * fps).rounded() / fps)))
    }

    // MARK: Colocación
    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        guard bounds.width > 0, reorder == nil else { return }
        reload()
        if live == nil { follow() }
    }
    private func lanes<X>(_ a: [X], _ f: (X) -> Int) -> Int { (a.map(f).max() ?? -1) + 1 }
    private func reload() {
        let q = p, starts = q.mainStarts()
        var y: CGFloat = 0; rows = [:]
        var bg: [(CGFloat, CGFloat, String)] = []
        func row(_ k: String, _ h: CGFloat, _ icon: String) { rows[k] = y; bg.append((y, h, icon)); y += h + gap }
        let hasCap = q.texts.contains { $0.caption }
        for i in (0..<lanes(q.texts, { $0.lane })).reversed() { row("t\(i)", hSmall, i == 0 && hasCap ? (q.hideCaptions ? "eye.slash" : "eye") : "textformat") }
        for i in (0..<lanes(q.layers, { $0.lane })).reversed() { row("l\(i)", hSmall, "sparkles") }
        for i in (0..<lanes(q.overlays, { $0.lane })).reversed() { row("o\(i)", hOver, "square.on.square") }
        for i in 0..<lanes(q.audios, { $0.lane }) { row("a\(i)", hSmall, "music.note") }
        row("m", hMain, q.muteMain ? "speaker.slash" : "speaker.wave.2")
        contentH = y
        let pad: CGFloat = 10, H = max(bounds.height, contentH + pad * 2), dy = contentH + pad * 2 <= bounds.height ? (bounds.height - contentH) * 0.5 : pad
        for k in rows.keys { rows[k]! += dy }
        let W = max(1, CGFloat(q.duration) * pps)
        content.frame = CGRect(x: 0, y: 0, width: W, height: H)
        scroll.contentInset = UIEdgeInsets(top: 0, left: half, bottom: 0, right: half)
        if scroll.contentSize != CGSize(width: W, height: H) { auto = true; let o = scroll.contentOffset; let grew = H != scroll.contentSize.height; scroll.contentSize = CGSize(width: W, height: H); scroll.contentOffset = CGPoint(x: o.x, y: grew ? max(0, H - bounds.height) : o.y); auto = false }
        head.frame = CGRect(x: half - 1, y: 0, width: 2.5, height: bounds.height)
        // Fondo y botones de cada pista
        while rowBG.count < bg.count { let v = UIView(); v.backgroundColor = K.row; content.insertSubview(v, at: 0); rowBG.append(v); let b = UIButton(type: .system); b.tintColor = UIColor(white: 0.65, alpha: 1); b.addTarget(self, action: #selector(headTap), for: .touchUpInside); content.addSubview(b); heads.append(b) }
        for (i, v) in rowBG.enumerated() {
            let on = i < bg.count; v.isHidden = !on; heads[i].isHidden = !on
            guard on else { continue }
            v.frame = CGRect(x: -half - 200, y: bg[i].0 + dy, width: half + 200, height: bg[i].1)
            heads[i].frame = CGRect(x: -52, y: bg[i].0 + dy, width: 44, height: bg[i].1); heads[i].accessibilityIdentifier = bg[i].2
            heads[i].setImage(UIImage(systemName: bg[i].2, withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)), for: .normal)
        }
        // Elementos
        var seen: Set<Sel> = []
        func item(_ s: Sel, _ x: Double, _ d: Double, _ key: String, _ h: CGFloat, inset: (CGFloat, CGFloat) = (0, 0)) -> ItemView {
            seen.insert(s)
            let v = items[s] ?? { let v = ItemView(frame: .zero); content.insertSubview(v, belowSubview: hl); items[s] = v; return v }()
            v.frame = CGRect(x: CGFloat(x) * pps + inset.0, y: rows[key] ?? 0, width: max(6, CGFloat(d) * pps - inset.0 - inset.1), height: h); v.alpha = drag == s ? (m.papelera == true ? 0.4 : 0.85) : 1; v.layer.zPosition = drag == s ? 10 : 0
            return v
        }
        for (i, c) in q.main.enumerated() {
            let a = CGFloat(q.transDur(i - 1) / 2) * pps, b = CGFloat(q.transDur(i) / 2) * pps
            clipView(item(.main(c.id), starts[i], c.dur, "m", hMain, inset: (a + (i > 0 ? 1 : 0), b + 1)), c)
        }
        for c in q.overlays { clipView(item(.overlay(c.id), c.start, c.dur, "o\(c.lane)", hOver), c) }
        for x in q.texts { let v = item(.text(x.id), x.start, x.dur, "t\(x.lane)", hSmall); v.backgroundColor = K.text; v.label.text = x.text.replacingOccurrences(of: "\n", with: " "); diamonds(v, x.kfs) }
        for l in q.layers {
            let v = item(.layer(l.id), l.start, l.dur, "l\(l.lane)", hSmall)
            v.backgroundColor = l.kind == "efecto" ? K.fx : K.filt
            v.label.text = l.fx.flatMap { Catalog.fxDef($0.id)?.name } ?? l.filter.map { f in Catalog.filterName(f.id) } ?? "Ajustes"
        }
        for a in q.audios { audioView(item(.audio(a.id), a.start, a.dur, "a\(a.lane)", hSmall), a) }
        for (s, v) in items where !seen.contains(s) { v.removeFromSuperview(); items[s] = nil }
        // Botones de transición
        var ts: Set<String> = []
        for i in q.main.indices.dropLast() {
            let c = q.main[i]; ts.insert(c.id)
            let b = trans[c.id] ?? { let b = UIButton(type: .system); b.layer.cornerRadius = 5; b.layer.zPosition = 12; b.addAction(UIAction { [weak self] _ in self?.m.sel = .trans(c.id); DispatchQueue.main.async { self?.m.panel = .transition } }, for: .touchUpInside); b.accessibilityLabel = "Transición"; content.addSubview(b); trans[c.id] = b; return b }()
            let x = CGFloat(starts[i + 1] + q.transDur(i) / 2) * pps, on = c.trans != nil
            b.frame = CGRect(x: x - 11, y: (rows["m"] ?? 0) + hMain / 2 - 11, width: 22, height: 22)
            b.isHidden = false; b.backgroundColor = m.sel == .trans(c.id) ? K.yellow : .white; b.tintColor = .black
            b.setImage(UIImage(systemName: on ? "bowtie.fill" : "minus", withConfiguration: UIImage.SymbolConfiguration(pointSize: on ? 10 : 9, weight: .black)), for: .normal)
            if !on { b.imageView?.transform = CGAffineTransform(rotationAngle: .pi / 2) } else { b.imageView?.transform = .identity }
        }
        for (k, b) in trans where !ts.contains(k) { b.removeFromSuperview(); trans[k] = nil }
        plus.frame = CGRect(x: bounds.width - 40, y: (rows["m"] ?? 0) + hMain / 2 - 15 - scroll.contentOffset.y, width: 30, height: 30)
        plus.isHidden = m.sel != nil
        // Selección
        if let s = m.sel, let v = items[s] {
            let f = v.frame
            hl.isHidden = false; hr.isHidden = false
            hl.frame = CGRect(x: f.minX - 14, y: f.minY, width: 14, height: f.height); hr.frame = CGRect(x: f.maxX, y: f.minY, width: 14, height: f.height)
            for h in [hl, hr] { h.viewWithTag(9)?.center = CGPoint(x: 7, y: f.height / 2); content.bringSubviewToFront(h) }
            border.path = UIBezierPath(rect: f.insetBy(dx: -1, dy: 1)).cgPath; border.isHidden = false
        } else { hl.isHidden = true; hr.isHidden = true; border.isHidden = true }
        visible()
    }
    private func clipView(_ v: ItemView, _ c: Clip) {
        let u = m.dir.appendingPathComponent(c.media.file)
        if v.url != u { v.clearTiles(); v.url = u }
        v.clip = c
        v.backgroundColor = UIColor(white: 0.2, alpha: 1); v.label.text = nil
        var b: [String] = []
        if c.media.kind == .video { if c.curve != nil { b.append("Curva") } else if abs(c.speed - 1) > 0.01 { b.append(String(format: "%g×", (c.speed * 100).rounded() / 100)) } }
        if c.reversedFrom != nil && c.media.kind == .video { b.append("◀︎") }
        if !c.fx.isEmpty { b.append("FX") }
        if c.cut != nil { b.append("Recorte") }
        if c.volume == 0 && c.media.hasAudio { b.append("Sin sonido") }
        v.badge.text = b.joined(separator: " · "); v.setNeedsLayout(); diamonds(v, c.kfs)
    }
    private func diamonds(_ v: ItemView, _ k: [Keyframe]) {
        let p = UIBezierPath(), y = v.bounds.height / 2, off = v.frame.minX
        _ = off
        for q in k { let x = CGFloat(q.t) * pps; p.move(to: CGPoint(x: x, y: y - 6)); p.addLine(to: CGPoint(x: x + 6, y: y)); p.addLine(to: CGPoint(x: x, y: y + 6)); p.addLine(to: CGPoint(x: x - 6, y: y)); p.close() }
        v.marks.path = p.cgPath
    }
    private func audioView(_ v: ItemView, _ a: AudioItem) {
        v.backgroundColor = a.kind == "voz" ? UIColor(red: 0.9, green: 0.32, blue: 0.1, alpha: 1) : a.kind == "efecto" ? UIColor(red: 0.62, green: 0.1, blue: 0.86, alpha: 1) : K.audio
        v.label.text = a.name
        let u = m.dir.appendingPathComponent(a.audioFile ?? a.file)
        let d = UIBezierPath(); for t in m.beatTimes(a) { d.append(UIBezierPath(ovalIn: CGRect(x: CGFloat(t - a.start) * pps - 2.5, y: v.bounds.height - 6, width: 5, height: 5))) }
        v.dots.path = d.cgPath
        let key = "\(u.lastPathComponent)|\(a.srcStart)|\(a.srcDur)|\(a.speed)|\(pps)|\(a.volume)"
        guard key != v.waveKey, let w = Thumbs.shared.wave(u, { [weak self] in self?.setNeedsLayout() }), !w.isEmpty else { return }
        v.waveKey = key
        let step: CGFloat = max(3, v.bounds.width / 5000), path = CGMutablePath(), H = v.bounds.height, mx = max(0.05, w.max() ?? 1)
        var x: CGFloat = 0
        while x < v.bounds.width {
            let i = Int((a.srcStart + Double(x / pps) * a.speed) * 50); if i >= w.count { break }
            let j = min(w.count, i + max(1, Int(Double(step / pps) * a.speed * 50)))
            let h = CGFloat((i >= 0 && i < j ? w[i..<j].max() ?? 0 : 0) / mx) * H * 0.8 * CGFloat(min(1, 0.4 + a.volume * 0.6))
            path.addRect(CGRect(x: x, y: H - h, width: step - 1, height: h)); x += step
        }
        v.wave.path = path
    }
    private func visible() {
        let vis = CGRect(x: scroll.contentOffset.x, y: 0, width: bounds.width, height: 10000)
        for (_, v) in items where v.clip != nil && v.url != nil {
            if v.frame.maxX < vis.minX - 200 || v.frame.minX > vis.maxX + 200 { v.clearTiles(); continue }
            v.showTiles(vis.offsetBy(dx: -v.frame.minX, dy: 0), pps: pps)
        }
        plus.frame.origin.y = (rows["m"] ?? 0) + hMain / 2 - 15 - scroll.contentOffset.y
    }
    @objc private func headTap(_ b: UIButton) {
        switch b.accessibilityIdentifier ?? "" {
        case "eye", "eye.slash": m.edit { $0.hideCaptions.toggle() }
        case "speaker.slash", "speaker.wave.2": m.edit { $0.muteMain.toggle() }
        default: break
        }
    }

    // MARK: Gestos
    override func hitTest(_ pt: CGPoint, with e: UIEvent?) -> UIView? {
        // Los tiradores se cogen aunque el dedo caiga un poco fuera
        if !hl.isHidden, live == nil {
            let q = convert(pt, to: content)
            if hr.frame.insetBy(dx: -10, dy: -8).offsetBy(dx: 4, dy: 0).contains(q) { return hr }
            if hl.frame.insetBy(dx: -10, dy: -8).offsetBy(dx: -4, dy: 0).contains(q) { return hl }
        }
        return super.hitTest(pt, with: e)
    }
    private func item(at pt: CGPoint) -> Sel? { items.filter { $0.value.frame.insetBy(dx: -2, dy: -2).contains(pt) }.min { $0.value.frame.width < $1.value.frame.width }?.key }
    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let s = item(at: g.location(in: content)); m.haptic.selectionChanged()
        if m.panel == .captionStyle, case .text? = s { m.sel = s; m.panel = .captionStyle; return }
        // Pegar ajustes: se puede cambiar de clip sin cerrar el panel
        if m.panel == .paste { if let s, s != m.sel, s.isClip { m.sel = s; m.panel = .paste }; return }
        m.sel = s == m.sel ? nil : s
    }
    @objc private func doubled(_ g: UITapGestureRecognizer) {
        if let s = item(at: g.location(in: content)), case .text = s { m.sel = s; m.newTextFocus = true; DispatchQueue.main.async { self.m.panel = .textEdit } }
    }
    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        if g.state == .began { pinch0 = m.pps }
        m.pps = min(600, max(6, pinch0 * g.scale))
        reload(); follow()
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { false }

    private func snap(_ t: Double, except: Sel?, _ on: Bool = true) -> Double {
        let q = m.p; var c: [Double] = [m.time], prin = false
        if case .main? = except { prin = true }
        if !prin {      // al recortar la pista principal lo demás se mueve con ella: solo sirven de imán el cabezal y la música
            c.append(0)
            for (i, s) in q.mainStarts().enumerated() { c.append(s + q.transDur(i - 1) / 2); c.append(s + q.main[i].dur) }
            for o in q.overlays where except != .overlay(o.id) { c += [o.start, o.start + o.dur] }
            for o in q.texts where except != .text(o.id) && !o.caption { c += [o.start, o.start + o.dur] }
            for o in q.layers where except != .layer(o.id) { c += [o.start, o.start + o.dur] }
        }
        if on { for o in q.audios where except != .audio(o.id) { c += [o.start, o.start + o.dur] + m.beatTimes(o) } }
        guard let b = c.min(by: { abs($0 - t) < abs($1 - t) }), abs(b - t) * Double(pps) < 8 else { snapped = nil; return t }
        if snapped != b { snapped = b; m.haptic.selectionChanged() }
        return b
    }
    @objc private func trim(_ g: UIPanGestureRecognizer) {
        guard let s = m.sel else { return }
        let left = g.view === hl
        switch g.state {
        case .began:
            m.player.pause(); m.player.borde = true; base = m.p; live = m.p; off0 = scroll.contentOffset.x; snapped = nil; edgeGen = nil
            items[s]?.alFinal = left
        case .changed:
            guard let b = base, let r = m.range(s) else { return }
            var d = Double(g.translation(in: self).x / pps)
            var isMain = false; if case .main = s { isMain = true }
            let e = left ? r.0 : r.0 + r.1; d = snap(e + d, except: s, !(isMain && left)) - e
            var q = b; var clip: Clip?
            Self.trim(&q, s, left, d) { clip = $0 }
            q = m.anchored(from: b, to: q)
            live = q; reload()
            if isMain && left, let i = b.main.firstIndex(where: { $0.id == s.id }), let j = q.main.firstIndex(where: { $0.id == s.id }) { auto = true; scroll.contentOffset.x = off0 + CGFloat(q.main[j].dur - b.main[i].dur) * pps; auto = false; visible() }
            if let c = clip, c.media.kind == .video { edge(q, c, left) }
        case .ended, .cancelled, .failed:
            m.player.borde = false; edgeWant = nil; edgeGen = nil
            let q = live, off = scroll.contentOffset.x
            live = nil; base = nil
            if var q, q != m.p {
                EditorModel.fixLanes(&q)
                // La línea se queda donde la has dejado: el cabezal pasa a marcar lo que tiene debajo
                m.player.time = min(q.duration, max(0, abs(off - off0) < 0.5 ? m.player.time : Double((off + half) / pps)))
                m.edit { $0 = q }
            }
            if !m.building { m.player.repaint() }
            UIView.animate(withDuration: 0.2) { self.setNeedsLayout(); self.layoutIfNeeded() }
        default: break
        }
    }
    /// El fotograma del borde, ya con sus filtros y efectos. Solo uno a la vez: siempre gana la última posición del dedo
    private func edge(_ q: Project, _ c: Clip, _ left: Bool) {
        edgeWant = { [weak self] in
            guard let s = self else { return }
            let g = s.edgeGen ?? {
                let g = AVAssetImageGenerator(asset: AVURLAsset(url: s.m.dir.appendingPathComponent(c.media.file))); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 1000, height: 1000)
                let tol = CMTime(value: 1, timescale: 12); g.requestedTimeToleranceBefore = tol; g.requestedTimeToleranceAfter = tol; s.edgeGen = g; return g
            }()
            s.edgeBusy = true
            g.generateCGImageAsynchronously(for: T(left ? c.srcStart : max(0, c.srcStart + c.srcDur - 0.04))) { im, _, _ in
                DispatchQueue.main.async {
                    s.edgeBusy = false
                    if let im, s.live != nil {
                        var n = q; n.texts = []; n.audios = []; n.layers = []; n.overlays = []
                        var k = c; k.trans = nil; k.start = 0; k.animIn = nil; k.animOut = nil; k.cut = nil; n.main = [k]
                        s.m.player.showEdge(n, dir: s.m.dir, clip: k.id, im, at: left ? 0 : max(0, k.dur - 0.002), size: q.canvasSize(short: s.m.previewShort))
                    }
                    if let w = s.edgeWant { s.edgeWant = nil; w() }
                }
            }
        }
        if !edgeBusy, let w = edgeWant { edgeWant = nil; w() }
    }
    static func trim(_ q: inout Project, _ s: Sel, _ left: Bool, _ dd: Double, _ still: (Clip) -> Void) {
        func clip(_ c: inout Clip, overlay: Bool) {
            let d0 = c.dur, rate = c.media.kind == .photo ? 1 : c.srcDur / d0
            var d = dd
            func claves(_ d: Double) {
                // El movimiento sigue igual en lo que queda: si se corta por medio, se guarda el valor justo del corte
                let v = kfValue(c.kfs, base: c.xf, at: d), s = kfVolume(c.kfs, base: c.volume, at: d), corta = d > 0.02 && c.kfs.contains { $0.t < d - 0.02 } && !c.kfs.contains { abs($0.t - d) <= 0.02 }
                let antes = c.kfs.last { $0.t < d }?.ease ?? "suave"
                c.kfs = (corta ? [Keyframe(t: 0, v: v, volume: s, ease: antes)] : []) + c.kfs.map { var k = $0; k.t -= d; return k }.filter { $0.t > -0.02 }
            }
            if c.media.kind == .video, (c.curve?.count ?? 0) > 1 {
                if left && overlay { d = max(d, -c.start) }
                SpeedMap.trim(&c, left: left, d)
                if left { d = d0 - c.dur; if overlay { c.start = max(0, c.start + d) }; claves(d) }
            } else if left {
                d = min(d, d0 - 0.1); if c.media.kind == .video { d = max(d, -c.srcStart / rate) }
                if overlay { d = max(d, -c.start) }
                if c.media.kind == .video { c.srcStart += d * rate }
                c.srcDur -= d * rate; if overlay { c.start += d }
                claves(d)
            } else {
                d = max(d, 0.1 - d0); if c.media.kind == .video { d = min(d, (c.media.duration - c.srcStart - c.srcDur) / rate) }
                c.srcDur += d * rate
            }
            still(c)
        }
        switch s {
        case .main(let i): if let k = q.main.firstIndex(where: { $0.id == i }) { clip(&q.main[k], overlay: false) }
        case .overlay(let i): if let k = q.overlays.firstIndex(where: { $0.id == i }) { clip(&q.overlays[k], overlay: true) }
        case .text(let i): if let k = q.texts.firstIndex(where: { $0.id == i }) {
            if left { let d = max(-q.texts[k].start, min(dd, q.texts[k].dur - 0.1)); q.texts[k].start += d; q.texts[k].dur -= d; q.texts[k].kfs = q.texts[k].kfs.map { var a = $0; a.t -= d; return a }; q.texts[k].words = q.texts[k].words.map { WordT(s: $0.s, t: $0.t - d, d: $0.d) } } else { q.texts[k].dur = max(0.1, q.texts[k].dur + dd) } }
        case .layer(let i): if let k = q.layers.firstIndex(where: { $0.id == i }) {
            if left { let d = max(-q.layers[k].start, min(dd, q.layers[k].dur - 0.1)); q.layers[k].start += d; q.layers[k].dur -= d } else { q.layers[k].dur = max(0.1, q.layers[k].dur + dd) } }
        case .audio(let i): if let k = q.audios.firstIndex(where: { $0.id == i }) {
            let a = q.audios[k]
            if left { let d = max(max(-a.start, -a.srcStart / a.speed), min(dd, a.dur - 0.1)); q.audios[k].start += d; q.audios[k].srcStart += d * a.speed; q.audios[k].srcDur -= d * a.speed }
            else { q.audios[k].srcDur = min(a.fileDur - a.srcStart, max(0.1, a.dur + dd) * a.speed) } }
        case .trans: break
        }
    }

    @objc private func held(_ g: UILongPressGestureRecognizer) {
        let pt = g.location(in: content), vp = g.location(in: self)
        switch g.state {
        case .began:
            guard let s = item(at: pt) else { return }
            m.papelera = false; m.player.pause(); UIImpactFeedbackGenerator(style: .medium).impactOccurred(); drag = s; moveStart = pt; base = m.p; snapped = nil
            if case .main(let id) = s { reorder = (id, m.p.main.map(\.id), vp.x); m.sel = nil; layoutReorder(vp, true) } else { m.sel = s; live = m.p; reload() }
        case .changed:
            guard let s = drag else { return }
            // La papelera está justo debajo de la línea de tiempo
            let tira = vp.y > bounds.height + 6; if m.papelera != tira { m.papelera = tira; if tira { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() } }
            items[s]?.alpha = tira ? 0.4 : 0.85
            if reorder != nil { layoutReorder(vp, false); return }
            guard let b = base, let r = m.range(s) else { return }
            var t = max(0, r.0 + Double((pt.x - moveStart.x) / pps))
            let a = snap(t, except: s); if a != t { t = a } else { let e = snap(t + r.1, except: s); if e != t + r.1 { t = max(0, e - r.1) } }
            var q = b
            func lane(_ k: String, _ h: CGFloat, _ l: Int, _ up: Bool) -> Int { let n = Int(((pt.y - moveStart.y) / (h + gap)).rounded()); return max(0, l + (up ? -n : n)) }
            switch s {
            case .overlay(let i): if let k = q.overlays.firstIndex(where: { $0.id == i }) { q.overlays[k].start = t; q.overlays[k].lane = min(lanes(b.overlays, { $0.lane }), lane("o", hOver, b.overlays[k].lane, true)) }
            case .text(let i): if let k = q.texts.firstIndex(where: { $0.id == i }) { q.texts[k].start = t; q.texts[k].lane = min(lanes(b.texts, { $0.lane }), lane("t", hSmall, b.texts[k].lane, true)) }
            case .layer(let i): if let k = q.layers.firstIndex(where: { $0.id == i }) { q.layers[k].start = t; q.layers[k].lane = min(lanes(b.layers, { $0.lane }), lane("l", hSmall, b.layers[k].lane, true)) }
            case .audio(let i): if let k = q.audios.firstIndex(where: { $0.id == i }) { q.audios[k].start = t; q.audios[k].lane = min(lanes(b.audios, { $0.lane }), lane("a", hSmall, b.audios[k].lane, false)) }
            default: break
            }
            live = q; reload()
        case .ended, .cancelled, .failed:
            let s = drag, tira = m.papelera == true && g.state == .ended; drag = nil; m.papelera = nil
            if tira, let s {
                reorder = nil; live = nil; base = nil; items.values.forEach { $0.clearTiles() }
                m.sel = s; m.delete(); setNeedsLayout(); return
            }
            if let r = reorder {
                reorder = nil
                UIView.animate(withDuration: 0.2) { self.setNeedsLayout() }
                if g.state == .ended { m.edit { q in let d = Dictionary(q.main.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }); q.main = r.order.compactMap { d[$0] } } }
                items.values.forEach { $0.clearTiles() }
            } else if var q = live { EditorModel.fixLanes(&q); live = nil; if g.state == .ended { m.edit { $0 = q } } }
            live = nil; base = nil; _ = s; setNeedsLayout()
        default: break
        }
    }
    /// Reordenar: los clips se encogen a cuadrados y siguen al dedo
    private func layoutReorder(_ vp: CGPoint, _ first: Bool) {
        guard var r = reorder else { return }
        let w: CGFloat = hMain + 6, y = rows["m"] ?? 0, n = r.order.count, total = CGFloat(n) * w
        let x0 = total < bounds.width - 40 ? (bounds.width - total) / 2 : 20 - (total - bounds.width + 40) * min(1, max(0, (vp.x - 40) / max(1, bounds.width - 80)))
        let at = min(n - 1, max(0, Int((vp.x - x0) / w)))
        if let k = r.order.firstIndex(of: r.id), k != at { r.order.remove(at: k); r.order.insert(r.id, at: at); m.haptic.selectionChanged(); reorder = r }
        for b in trans.values { b.isHidden = true }
        UIView.animate(withDuration: 0.18) {
            for (i, id) in r.order.enumerated() {
                guard let v = self.items[.main(id)] else { continue }
                let on = id == r.id, x = self.scroll.contentOffset.x + (on ? vp.x - self.hMain / 2 : x0 + CGFloat(i) * w)
                v.frame = CGRect(x: x, y: y - (on ? 12 : 0), width: self.hMain, height: self.hMain); v.layer.zPosition = on ? 10 : 0
            }
        }
        for id in r.order { if let v = items[.main(id)] { v.showTiles(v.bounds, pps: pps) } }
    }
}
