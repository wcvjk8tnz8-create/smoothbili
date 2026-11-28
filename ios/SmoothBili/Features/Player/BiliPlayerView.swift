import SwiftUI
import AVFoundation
import AVKit

// MARK: - 播放器视图层

struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer?

    func makeUIView(context: Context) -> PlayerUIView {
        PlayerUIView()
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.player = player
    }
}

final class PlayerUIView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    var player: AVPlayer? {
        get { playerLayer.player }
        set { playerLayer.player = newValue }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }
}

// MARK: - 播放状态模型

final class PlayerModel: ObservableObject {
    @Published private(set) var player: AVPlayer?
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var loading = false
    @Published var error: String?

    private var timeObserver: Any?
    private var itemObservation: NSKeyValueObservation?
    private var rateObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?

    func load(url: URL, autoplay: Bool, rate: Float) {
        cleanup()
        loading = true
        error = nil
        currentTime = 0
        duration = 0

        // AVFoundation 不允许 JS 式修改 Referer，这里用 AVURLAsset 的 header 选项注入。
        // 这是 undocumented key，但为业界通用做法；本项目走侧载分发，无 App Store 审核风险。
        // B 站 CDN 的鉴权参数已在 URL query 上，通常不需要带 SESSDATA。
        let headers: [String: String] = [
            "Referer": API.referer,
            "User-Agent": API.ua,
            "Origin": API.origin,
        ]
        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": headers,
        ])
        let item = AVPlayerItem(asset: asset)
        let p = AVPlayer(playerItem: item)
        p.rate = rate
        player = p

        itemObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] it, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                switch it.status {
                case .readyToPlay:
                    self.loading = false
                    let d = it.duration.seconds
                    self.duration = d.isFinite ? d : 0
                    if autoplay { self.play(rate: rate) }
                case .failed:
                    self.loading = false
                    let msg = it.error?.localizedDescription ?? "未知错误"
                    self.error = "播放失败：\(msg)。多为 CDN 拒绝或地址过期，返回重试即可。"
                default:
                    break
                }
            }
        }

        rateObservation = p.observe(\.rate, options: [.initial, .new]) { [weak self] pl, _ in
            DispatchQueue.main.async { self?.isPlaying = pl.rate > 0 }
        }

        timeObserver = p.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] t in
            guard let self else { return }
            let s = t.seconds
            if s.isFinite { self.currentTime = s }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            self?.isPlaying = false
        }
    }

    func play(rate: Float) {
        player?.rate = rate
        isPlaying = true
    }

    func toggle(rate: Float) {
        if isPlaying { pause() } else { play(rate: rate) }
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func seek(_ seconds: Double) {
        let t = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player?.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = max(0, seconds)
    }

    func setRate(_ rate: Float) {
        player?.rate = rate
    }

    func cleanup() {
        if let observer = timeObserver { player?.removeTimeObserver(observer) }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        itemObservation?.invalidate()
        itemObservation = nil
        rateObservation?.invalidate()
        rateObservation = nil
        player?.pause()
    }

    deinit { cleanup() }
}

// MARK: - SwiftUI 播放器

struct BiliPlayerView: View {
    let url: URL?
    let danmakus: [DanmakuItem]
    var onQualityChange: ((Int) -> Void)? = nil
    var onProgress: ((Int) -> Void)? = nil

    @StateObject private var model = PlayerModel()
    @AppStorage("smoothbili.autoplay") private var autoplay = true
    @AppStorage("smoothbili.rate") private var rate = 1.0
    @AppStorage("smoothbili.quality") private var quality = 64
    @AppStorage("smoothbili.danmaku.enabled") private var danmakuEnabled = true
    @AppStorage("smoothbili.danmaku.opacity") private var danmakuOpacity = 0.85
    @AppStorage("smoothbili.danmaku.fontSize") private var danmakuFontSize = 16.0
    @AppStorage("smoothbili.danmaku.area") private var danmakuArea = 0.75

    @State private var controlsVisible = true
    @State private var fullscreen = false
    @State private var lastReported = -1

    private let qualities = [16, 32, 64, 80, 112, 116]

    var body: some View {
        ZStack {
            Color.black
            PlayerSurface(player: model.player)

            DanmakuLayer(
                items: danmakus,
                currentTime: model.currentTime,
                enabled: danmakuEnabled,
                opacity: danmakuOpacity,
                fontSize: danmakuFontSize,
                area: danmakuArea
            )

            if model.loading {
                ProgressView().tint(.white).scaleEffect(1.2)
            }

            if let error = model.error {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.title)
                    Text(error)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                    Button("重试") { reload() }
                        .buttonStyle(.bordered)
                }
                .foregroundStyle(.white)
                .padding()
            }

            if controlsVisible {
                controlBar
                    .transition(.opacity)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) { controlsVisible.toggle() }
        }
        .onAppear { reload() }
        .onChange(of: url) { _, _ in reload() }
        .onChange(of: model.currentTime) { _, t in
            let sec = Int(t)
            if sec % 15 == 0, sec != lastReported {
                lastReported = sec
                onProgress?(sec)
            }
        }
        .onDisappear { model.cleanup() }
        .fullScreenCover(isPresented: $fullscreen) {
            FullscreenPlayer(model: model, danmakus: danmakus) { fullscreen = false }
        }
    }

    private var controlBar: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 8) {
                HStack {
                    Text(Format.duration(Int(model.currentTime)))
                    Slider(
                        value: Binding(
                            get: { model.duration > 0 ? min(model.currentTime, model.duration) : 0 },
                            set: { model.seek($0) }
                        ),
                        in: 0...max(model.duration, 1)
                    )
                    .tint(.white)
                    Text(Format.duration(Int(model.duration)))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white)

                HStack(spacing: 16) {
                    Button { model.toggle(rate: Float(rate)) } label: {
                        Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                    }

                    Menu {
                        ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { r in
                            Button {
                                rate = r
                                model.setRate(Float(r))
                            } label: {
                                Text(String(format: "%.2g×", r))
                            }
                        }
                    } label: {
                        Text(String(format: "%.2g×", rate))
                            .font(.caption)
                    }

                    if onQualityChange != nil {
                        Menu {
                            ForEach(qualities, id: \.self) { q in
                                Button {
                                    quality = q
                                    onQualityChange?(q)
                                } label: { Text(Format.quality(q)) }
                            }
                        } label: {
                            Text(Format.quality(quality))
                                .font(.caption)
                        }
                    }

                    Spacer()

                    Button {
                        danmakuEnabled.toggle()
                    } label: {
                        Image(systemName: danmakuEnabled ? "text.bubble.fill" : "text.bubble")
                    }

                    Button { fullscreen = true } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                }
                .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                LinearGradient(colors: [.clear, .black.opacity(0.75)],
                               startPoint: .top, endPoint: .bottom)
            )
        }
    }

    private func reload() {
        guard let url else { return }
        model.load(url: url, autoplay: autoplay, rate: Float(rate))
    }
}

// MARK: - 全屏

struct FullscreenPlayer: View {
    @ObservedObject var model: PlayerModel
    let danmakus: [DanmakuItem]
    let close: () -> Void
    @AppStorage("smoothbili.rate") private var rate = 1.0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            PlayerSurface(player: model.player)
                .ignoresSafeArea()
            DanmakuLayer(items: danmakus, currentTime: model.currentTime,
                         enabled: true, opacity: 0.85, fontSize: 20, area: 0.75)
            VStack {
                HStack {
                    Button { close() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }
                .padding()
                Spacer()
                HStack(spacing: 22) {
                    Button { model.toggle(rate: Float(rate)) } label: {
                        Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title)
                    }
                    Slider(
                        value: Binding(
                            get: { model.duration > 0 ? min(model.currentTime, model.duration) : 0 },
                            set: { model.seek($0) }
                        ),
                        in: 0...max(model.duration, 1)
                    )
                    Text(Format.duration(Int(model.duration)))
                        .font(.caption.monospacedDigit())
                }
                .foregroundStyle(.white)
                .padding()
                .background(.black.opacity(0.5))
            }
        }
        .statusBarHidden()
    }
}
