import SwiftUI
import AVFoundation

final class Cam: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    let s = AVCaptureSession(), out = AVCaptureMovieFileOutput()
    private let q = DispatchQueue(label: "pips.cam")
    private var dev: AVCaptureDevice?, input: AVCaptureDeviceInput?
    @Published var recording = false
    @Published var clips: [(url: URL, dur: Double)] = []
    @Published var zoom: CGFloat = 1
    @Published var zooms: [CGFloat] = [1]
    @Published var torch = false
    @Published var denied = false
    @Published var front = false
    @Published var hd4 = false
    @Published var fps = 30
    @Published var elapsed = 0.0
    private var base: CGFloat = 1          // 1× del usuario en la escala del aparato
    func start() {
        Task {
            let v = await AVCaptureDevice.requestAccess(for: .video); _ = await AVCaptureDevice.requestAccess(for: .audio)
            await MainActor.run { denied = !v }
            guard v else { return }
            try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            q.async { self.setup(); self.s.startRunning() }
        }
    }
    func stop() { q.async { self.s.stopRunning() } }
    func reconfigure() { q.async { self.setup() } }
    private func setup() {
        s.beginConfiguration(); defer { s.commitConfiguration() }
        s.sessionPreset = .inputPriority
        s.inputs.forEach { s.removeInput($0) }
        let types: [AVCaptureDevice.DeviceType] = front ? [.builtInTrueDepthCamera, .builtInWideAngleCamera] : [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        guard let d = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: front ? .front : .back).devices.first, let i = try? AVCaptureDeviceInput(device: d), s.canAddInput(i) else { return }
        s.addInput(i); dev = d; input = i
        if let a = AVCaptureDevice.default(for: .audio), let ai = try? AVCaptureDeviceInput(device: a), s.canAddInput(ai) { s.addInput(ai) }
        if !s.outputs.contains(out), s.canAddOutput(out) { s.addOutput(out); out.maxRecordedDuration = CMTime(value: 600, timescale: 1) }
        // Formato: 8 bits (SDR) con la resolución y los fps pedidos
        let W: Int32 = hd4 ? 3840 : 1920
        let f = d.formats.filter { let z = CMVideoFormatDescriptionGetDimensions($0.formatDescription), t = CMFormatDescriptionGetMediaSubType($0.formatDescription); return z.width == W && z.width * 9 == z.height * 16 && t == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange && $0.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= Double(self.fps) } }
        if let g = f.min(by: { ($0.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0) < ($1.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0) }), (try? d.lockForConfiguration()) != nil {
            d.activeFormat = g; d.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps)); d.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
            let sw = d.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
            base = d.deviceType == .builtInTripleCamera || d.deviceType == .builtInDualWideCamera ? (sw.first ?? 2) : 1
            d.videoZoomFactor = base; d.unlockForConfiguration()
            var z = [1 as CGFloat]; if base > 1 { z.insert(1 / base, at: 0) }; if d.position == .back { z.append(2); if let t = sw.dropFirst().first { z.append(t / base) } }
            let zs = Array(Set(z.map { ($0 * 10).rounded() / 10 })).sorted()
            DispatchQueue.main.async { self.zooms = zs; self.zoom = 1; self.torch = false }
        }
        if let c = out.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .auto }
            if front, c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = true }
        }
    }
    func flip() { front.toggle(); reconfigure() }
    func setZoom(_ z: CGFloat, ramp: Bool = true) {
        guard let d = dev, (try? d.lockForConfiguration()) != nil else { return }
        let f = min(min(d.maxAvailableVideoZoomFactor, base * 15), max(d.minAvailableVideoZoomFactor, z * base))
        if ramp { d.ramp(toVideoZoomFactor: f, withRate: 12) } else { d.videoZoomFactor = f }
        d.unlockForConfiguration(); zoom = f / base
    }
    func setTorch(_ on: Bool) { guard let d = dev, d.hasTorch, (try? d.lockForConfiguration()) != nil else { return }; d.torchMode = on ? .on : .off; d.unlockForConfiguration(); torch = on }
    func focus(_ p: CGPoint) {
        guard let d = dev, (try? d.lockForConfiguration()) != nil else { return }
        if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = p; d.focusMode = .continuousAutoFocus }
        if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = p; d.exposureMode = .continuousAutoExposure }
        d.unlockForConfiguration()
    }
    func toggle() {
        if out.isRecording { out.stopRecording(); return }
        guard s.isRunning, out.connection(with: .video) != nil else { return }
        out.startRecording(to: FileManager.default.temporaryDirectory.appendingPathComponent(newID() + ".mov"), recordingDelegate: self); recording = true; elapsed = 0
    }
    func fileOutput(_ o: AVCaptureFileOutput, didFinishRecordingTo u: URL, from c: [AVCaptureConnection], error: Error?) {
        let ok = error == nil || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false), d = o.recordedDuration.seconds
        DispatchQueue.main.async { self.recording = false; if ok { self.clips.append((u, d.isFinite && d > 0 ? d : self.elapsed)) } }
    }
}

struct CamPreview: UIViewRepresentable {
    let cam: Cam
    final class V: UIView { override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }; var pl: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer } }
    func makeUIView(context: Context) -> V {
        let v = V(); v.pl.session = cam.s; v.pl.videoGravity = .resizeAspectFill
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(C.tap))); v.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(C.pinch))); return v
    }
    func updateUIView(_ v: V, context: Context) {}
    func makeCoordinator() -> C { C(cam) }
    final class C: NSObject {
        let cam: Cam; var z0: CGFloat = 1; init(_ c: Cam) { cam = c }
        @objc func tap(_ g: UITapGestureRecognizer) { if let v = g.view as? V { cam.focus(v.pl.captureDevicePointConverted(fromLayerPoint: g.location(in: v))) } }
        @objc func pinch(_ g: UIPinchGestureRecognizer) { if g.state == .began { z0 = cam.zoom }; cam.setZoom(z0 * g.scale, ramp: false) }
    }
}

struct CameraView: View {
    let done: ([URL]) -> Void
    @StateObject private var cam = Cam()
    @State private var grid = false
    @State private var timer = 0
    @State private var count: Int?
    @State private var prompter = false
    @State private var script = UserDefaults.standard.string(forKey: "guion") ?? ""
    @State private var editScript = false
    @State private var scroll = 0.0
    @AppStorage("guionVel") private var vel = 0.4
    @AppStorage("guionLetra") private var letra = 0.4
    let tick = Timer.publish(every: 1 / 30.0, on: .main, in: .common).autoconnect()
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                ZStack {
                    CamPreview(cam: cam)
                    if grid { GeometryReader { g in Path { p in for k in 1...2 { let x = g.size.width * Double(k) / 3, y = g.size.height * Double(k) / 3; p.move(to: .init(x: x, y: 0)); p.addLine(to: .init(x: x, y: g.size.height)); p.move(to: .init(x: 0, y: y)); p.addLine(to: .init(x: g.size.width, y: y)) } }.stroke(.white.opacity(0.4), lineWidth: 0.7) }.allowsHitTesting(false) }
                    if prompter { tele }
                    if let c = count { Text("\(c)").font(.system(size: 120, weight: .heavy)).shadow(radius: 10) }
                    if cam.denied { VStack(spacing: 10) { Text("Activa la cámara para PipsVids en Ajustes del iPhone").multilineTextAlignment(.center); Button("Abrir Ajustes") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }.fontWeight(.bold) }.padding(40) }
                    VStack { Spacer(); if !cam.front { HStack(spacing: 6) { ForEach(cam.zooms, id: \.self) { z in let on = abs(cam.zoom - z) < 0.06; Button { cam.setZoom(z) } label: { Text(String(format: "%g", z) + (on ? "×" : "")).font(.system(size: 12, weight: .bold)).foregroundStyle(on ? Color.acc : .white).frame(width: 36, height: 36).background(.black.opacity(0.45), in: Circle()) } } }.padding(.bottom, 14) } }
                }
                .aspectRatio(9 / 16, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(alignment: .top) { topBar }
                .overlay(alignment: .trailing) { if !cam.recording { side } }
                Spacer(minLength: 0); bottom.padding(.vertical, 10); Spacer(minLength: 0)
            }
        }
        .foregroundStyle(.white).preferredColorScheme(.dark).statusBarHidden()
        .onAppear { cam.start(); UIApplication.shared.isIdleTimerDisabled = true }.onDisappear { cam.stop(); UIApplication.shared.isIdleTimerDisabled = false; UserDefaults.standard.set(script, forKey: "guion") }
        .onReceive(tick) { _ in if cam.recording { cam.elapsed += 1 / 30.0; if prompter { scroll += 0.4 + vel * 2.6 } } }
        .sheet(isPresented: $editScript) { VStack(spacing: 12) { HStack { Text("Teleprompter").font(.headline); Spacer(); Button("Listo") { editScript = false; prompter = !script.isEmpty; scroll = 0 }.fontWeight(.bold) }; TextEditor(text: $script).scrollContentBackground(.hidden).padding(8).background(Color.chip, in: RoundedRectangle(cornerRadius: 12)); Row(name: "Velocidad", value: vel) { vel = $0 }; Row(name: "Letra", value: letra) { letra = $0 }; if prompter { Button("Ocultar", role: .destructive) { prompter = false; editScript = false } } }.padding(18).presentationDetents([.medium, .large]).presentationBackground(Color.panel) }
    }
    var topBar: some View {
        HStack {
            Button { if cam.recording { cam.toggle() }; done([]) } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .bold)).frame(width: 44, height: 44) }.accessibilityLabel("Cerrar").opacity(cam.recording ? 0 : 1)
            Spacer()
            Text(clock(cam.elapsed)).font(.system(size: 15, weight: .bold).monospacedDigit()).padding(.horizontal, 10).padding(.vertical, 5).background(cam.recording ? Color.red : .black.opacity(0.35), in: Capsule())
            Spacer(); Color.clear.frame(width: 44, height: 44)
        }.padding(8)
    }
    var side: some View {
        VStack(spacing: 4) {
            sideBtn("arrow.triangle.2.circlepath.camera", "Girar") { cam.flip() }
            if !cam.front { sideBtn(cam.torch ? "bolt.fill" : "bolt.slash.fill", "Luz", cam.torch) { cam.setTorch(!cam.torch) } }
            sideBtn("timer", timer == 0 ? "Sin espera" : "\(timer) s", timer > 0) { timer = timer == 0 ? 3 : timer == 3 ? 10 : 0 }
            sideBtn("grid", "Guías", grid) { grid.toggle() }
            sideBtn("text.alignleft", "Guion", prompter) { editScript = true }
            sideBtn(cam.hd4 ? "4k.tv" : "tv", cam.hd4 ? "4K" : "1080p", cam.hd4) { cam.hd4.toggle(); cam.reconfigure() }
            sideBtn("film", "\(cam.fps) fps") { cam.fps = cam.fps == 24 ? 30 : cam.fps == 30 ? 60 : 24; cam.reconfigure() }
        }.padding(.trailing, 8)
    }
    func sideBtn(_ i: String, _ n: String, _ on: Bool = false, _ f: @escaping () -> Void) -> some View { Button(action: f) { VStack(spacing: 3) { Image(systemName: i).font(.system(size: 19, weight: .semibold)).frame(height: 24); Text(n).font(.system(size: 9, weight: .semibold)) }.foregroundStyle(on ? Color.acc : .white).shadow(color: .black.opacity(0.5), radius: 3).frame(width: 54, height: 48) } }
    var tele: some View {
        VStack { GeometryReader { g in Text(script).font(.system(size: 18 + letra * 24, weight: .bold)).multilineTextAlignment(.center).frame(width: g.size.width - 32).fixedSize(horizontal: false, vertical: true).offset(x: 16, y: 60 - scroll).shadow(radius: 3) }.frame(height: 250).clipped().background(.black.opacity(0.4)).mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.15), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)).padding(.top, 54); Spacer() }.allowsHitTesting(false)
    }
    var bottom: some View {
        HStack {
            VStack { if let l = cam.clips.last { Text("\(cam.clips.count) clip\(cam.clips.count == 1 ? "" : "s") · \(clock(cam.clips.reduce(0) { $0 + $1.dur }))").font(.system(size: 11, weight: .semibold)); Button { try? FileManager.default.removeItem(at: l.url); cam.clips.removeLast() } label: { Image(systemName: "delete.left").font(.system(size: 20)).frame(width: 44, height: 34) }.accessibilityLabel("Borrar el último") } }.frame(maxWidth: .infinity).opacity(cam.recording ? 0 : 1)
            Button(action: shoot) { ZStack { Circle().stroke(.white, lineWidth: 5).frame(width: 78); RoundedRectangle(cornerRadius: cam.recording ? 8 : 33).fill(.red).frame(width: cam.recording ? 34 : 64, height: cam.recording ? 34 : 64) } }.animation(.snappy, value: cam.recording).accessibilityLabel(cam.recording ? "Parar" : "Grabar")
            VStack { if !cam.clips.isEmpty { Button { done(cam.clips.map(\.url)) } label: { Text("Editar").font(.system(size: 15, weight: .bold)).foregroundStyle(.black).frame(width: 84, height: 42).background(.white, in: Capsule()) } } }.frame(maxWidth: .infinity).opacity(cam.recording ? 0 : 1)
        }.buttonStyle(.plain)
    }
    func shoot() {
        if cam.recording || timer == 0 { if !cam.recording { scroll = 0 }; cam.toggle(); return }
        guard count == nil else { count = nil; return }
        count = timer
        Task { while let c = count { try? await Task.sleep(nanoseconds: 1_000_000_000); if count == nil { return }; if c <= 1 { count = nil; scroll = 0; cam.toggle(); return }; count = c - 1 } }
    }
}
