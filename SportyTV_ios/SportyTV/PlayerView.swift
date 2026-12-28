import SwiftUI
import Combine
import AVFoundation
import AVKit

// MARK: - Playback position store

enum PlaybackProgress {
    private static let prefix = "xtv_pos_"

    static func key(for title: String, episode: MediaEpisode?) -> String {
        let epID = episode?.id ?? "main"
        return prefix + title + "_" + epID
    }

    static func load(for key: String) -> Double {
        let v = UserDefaults.standard.double(forKey: key)
        return (v.isFinite && v >= 15) ? v : 0
    }

    static func save(_ seconds: Double, duration: Double, for key: String) {
        guard seconds.isFinite, duration.isFinite, duration > 60 else { return }
        if seconds < 15 || seconds > duration * 0.94 {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set(seconds, forKey: key)
        }
    }

    static func clear(for key: String) {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

// MARK: - AirPlay Route Picker

struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = .white
        v.activeTintColor = UIColor(Palette.accent2)
        v.prioritizesVideoDevices = true
        return v
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

// MARK: - Pre-Roll Intro Sting Overlay (before every movie & series)

struct PreRollIntroOverlay: View {
    let title: String
    let subtitle: String?
    let onFinish: () -> Void

    @StateObject private var sound = IntroSoundPlayer()
    @AppStorage("xtv_intro_muted") private var muted = false

    @State private var logoScale: CGFloat = 0.65
    @State private var logoOpacity: Double = 0
    @State private var glowScale: CGFloat = 0.6
    @State private var ringScale: CGFloat = 0.72
    @State private var ringOpacity: Double = 0
    @State private var textOpacity: Double = 0
    @State private var textOffset: CGFloat = 14
    @State private var sheenOffset: CGFloat = -200
    @State private var fadeOut: Double = 1
    @State private var finished = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.02, blue: 0.03),
                    Color(red: 0.07, green: 0.04, blue: 0.03),
                    Color.black
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 1.0, green: 0.36, blue: 0.16).opacity(0.38),
                            Color(red: 1.0, green: 0.68, blue: 0.12).opacity(0.14),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 8,
                        endRadius: 200
                    )
                )
                .frame(width: 400, height: 400)
                .scaleEffect(glowScale)
                .blur(radius: 18)

            Circle()
                .stroke(
                    LinearGradient(
                        colors: [Color(red: 1.0, green: 0.55, blue: 0.22).opacity(0.6), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 2
                )
                .frame(width: 170, height: 170)
                .scaleEffect(ringScale)
                .opacity(ringOpacity)

            VStack(spacing: 18) {
                Image("intro_logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 108, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(
                        LinearGradient(
                            colors: [Color.clear, Color.white.opacity(0.34), Color.clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 64)
                        .rotationEffect(.degrees(22))
                        .offset(x: sheenOffset)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .stroke(Color.white.opacity(0.24), lineWidth: 1.1)
                    )
                    .shadow(color: Color(red: 1.0, green: 0.36, blue: 0.16).opacity(0.45), radius: 24, y: 8)
                    .scaleEffect(logoScale)
                    .opacity(logoOpacity)

                VStack(spacing: 5) {
                    Text("XTV BOX")
                        .font(.custom("Tajawal-ExtraBold", size: 22))
                        .tracking(3.5)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.white, Color(red: 1.0, green: 0.85, blue: 0.72)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    Text(title)
                        .font(.custom("Tajawal-Bold", size: 15))
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(1)
                        .padding(.horizontal, 28)
                    if let sub = subtitle, !sub.isEmpty {
                        Text(sub)
                            .font(.custom("Tajawal-Medium", size: 12))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                }
                .opacity(textOpacity)
                .offset(y: textOffset)
            }

            VStack {
                HStack {
                    Button {
                        muted.toggle()
                        if muted { sound.stop() }
                    } label: {
                        Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white.opacity(0.78))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                    }
                    Spacer()
                    Button {
                        finishNow()
                    } label: {
                        Text("تخطّي")
                            .font(.custom("Tajawal-Bold", size: 12))
                            .foregroundColor(.white.opacity(0.82))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                Spacer()
            }
        }
        .opacity(fadeOut)
        .contentShape(Rectangle())
        .onTapGesture {
            finishNow()
        }
        .onAppear {
            sound.play(muted: muted)

            withAnimation(.spring(response: 0.68, dampingFraction: 0.72)) {
                logoScale = 1.0
                logoOpacity = 1.0
            }
            withAnimation(.easeOut(duration: 0.9)) {
                glowScale = 1.16
            }
            ringOpacity = 0.72
            withAnimation(.easeOut(duration: 1.05).delay(0.15)) {
                ringScale = 1.85
                ringOpacity = 0.0
            }
            withAnimation(.easeOut(duration: 0.65).delay(0.28)) {
                textOpacity = 1.0
                textOffset = 0
            }
            withAnimation(.easeInOut(duration: 0.85).delay(0.42)) {
                sheenOffset = 200
            }

            Task {
                try? await Task.sleep(nanoseconds: 2_850_000_000)
                await MainActor.run {
                    finishNow()
                }
            }
        }
        .onDisappear {
            sound.stop()
        }
    }

    private func finishNow() {
        guard !finished else { return }
        finished = true
        withAnimation(.easeOut(duration: 0.30)) {
            fadeOut = 0
        }
        Task {
            try? await Task.sleep(nanoseconds: 310_000_000)
            await MainActor.run {
                sound.stop()
                onFinish()
            }
        }
    }
}

// MARK: - Engine

final class PlayerEngine: ObservableObject {
    let player = AVPlayer()
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var buffering = false
    @Published var failed = false
    @Published var ready = false

    private var timeObserver: Any?
    private var obs: [NSKeyValueObservation] = []
    private var endObserver: NSObjectProtocol?
    private var progressKey: String?
    private var pendingResume: Double = 0
    private var lastSavedAt: Double = 0

    init() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // ignore audio session failures
        }
        player.automaticallyWaitsToMinimizeStalling = true

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] t in
            guard let self = self else { return }
            let s = t.seconds
            if s.isFinite && s >= 0 {
                self.currentTime = s
            }
            if let d = self.player.currentItem?.duration.seconds, d.isFinite, d > 0 {
                self.duration = d
            }
            if let key = self.progressKey, abs(self.currentTime - self.lastSavedAt) >= 5 {
                self.lastSavedAt = self.currentTime
                PlaybackProgress.save(self.currentTime, duration: self.duration, for: key)
            }
        }
    }

    deinit {
        if let key = progressKey {
            PlaybackProgress.save(currentTime, duration: duration, for: key)
        }
        if let o = timeObserver {
            player.removeTimeObserver(o)
        }
        if let e = endObserver {
            NotificationCenter.default.removeObserver(e)
        }
        for o in obs { o.invalidate() }
    }

    func load(_ url: URL, progressKey: String? = nil) {
        self.progressKey = progressKey
        self.pendingResume = progressKey.map { PlaybackProgress.load(for: $0) } ?? 0
        self.lastSavedAt = 0
        failed = false
        ready = false
        let item = AVPlayerItem(url: url)
        if let e = endObserver {
            NotificationCenter.default.removeObserver(e)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.isPlaying = false
            if let key = self.progressKey {
                PlaybackProgress.clear(for: key)
            }
        }
        obs.forEach { $0.invalidate() }
        obs = []
        obs.append(player.observe(\.timeControlStatus, options: [.new, .initial]) { [weak self] p, _ in
            DispatchQueue.main.async {
                self?.isPlaying = (p.timeControlStatus == .playing)
                self?.buffering = (p.timeControlStatus == .waitingToPlayAtSpecifiedRate)
            }
        })
        obs.append(item.observe(\.status, options: [.new]) { [weak self] it, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch it.status {
                case .readyToPlay:
                    self.ready = true
                    self.failed = false
                    if self.pendingResume > 0 {
                        let target = self.pendingResume
                        self.pendingResume = 0
                        let d = it.duration.seconds
                        if !d.isFinite || target < d * 0.94 {
                            self.seek(to: target)
                        }
                    }
                case .failed:
                    self.failed = true
                default:
                    break
                }
            }
        })
        player.replaceCurrentItem(with: item)
        player.play()
    }

    func saveProgressNow() {
        if let key = progressKey {
            PlaybackProgress.save(currentTime, duration: duration, for: key)
        }
    }

    func toggle() {
        if isPlaying {
            player.pause()
        } else {
            player.play()
        }
    }

    func seek(to seconds: Double) {
        let t = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func skip(_ delta: Double) {
        let target = min(max(0, currentTime + delta), max(duration, 0))
        seek(to: target)
    }

    func setRate(_ r: Float) {
        if isPlaying {
            player.rate = r
        } else {
            player.playImmediately(atRate: r)
        }
    }
}

// MARK: - AVPlayer container

final class PlayerContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    var videoGravity: AVLayerVideoGravity = .resizeAspect

    func makeUIView(context: Context) -> PlayerContainerView {
        let v = PlayerContainerView()
        v.backgroundColor = .black
        v.playerLayer.player = player
        v.playerLayer.videoGravity = videoGravity
        return v
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        if uiView.playerLayer.videoGravity != videoGravity {
            uiView.playerLayer.videoGravity = videoGravity
        }
    }
}

// MARK: - Unified Full-Screen Player

struct PlayerScreen: View {
    let title: String
    let sources: [PlaySource]
    let episode: MediaEpisode?
    var playIntro: Bool = true

    @Environment(\.dismiss) private var dismiss
    @AppStorage("xtv_movie_intro_enabled") private var movieIntroEnabled = true
    @State private var index = 0
    @State private var sniffedDirectURL: String? = nil
    @State private var showingIntro = false
    @State private var introResolved = false

    private var current: PlaySource? {
        if sources.isEmpty { return nil }
        return sources[min(index, sources.count - 1)]
    }

    private var progressKey: String {
        PlaybackProgress.key(for: title, episode: episode)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if !showingIntro {
                if let sniffed = sniffedDirectURL, let url = URL(string: sniffed) {
                    AVPlayerScreen(
                        url: url,
                        title: title,
                        sources: sources,
                        index: $index,
                        episode: episode,
                        progressKey: progressKey,
                        onClose: { dismiss() },
                        onBackToWeb: { sniffedDirectURL = nil }
                    )
                    .id("sniffed_" + sniffed)
                } else if let src = current {
                    if let embed = src.embed {
                        WebPlayerScreen(
                            urlString: embed,
                            title: title,
                            onClose: { dismiss() },
                            sources: sources,
                            currentIndex: min(index, max(0, sources.count - 1)),
                            onSelectSource: { i in
                                sniffedDirectURL = nil
                                index = i
                            },
                            onStreamDetected: { directURL in
                                sniffedDirectURL = directURL
                            }
                        )
                        .id(embed)
                    } else if let u = src.url, let url = URL(string: u) {
                        AVPlayerScreen(
                            url: url,
                            title: title,
                            sources: sources,
                            index: $index,
                            episode: episode,
                            progressKey: progressKey,
                            onClose: { dismiss() }
                        )
                        .id(u)
                    } else {
                        notFoundView
                    }
                } else {
                    notFoundView
                }
            }

            if showingIntro {
                PreRollIntroOverlay(
                    title: title,
                    subtitle: episode?.title
                ) {
                    showingIntro = false
                }
                .zIndex(50)
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if !introResolved {
                introResolved = true
                if playIntro && movieIntroEnabled && !sources.isEmpty {
                    showingIntro = true
                }
            }
        }
    }

    private var notFoundView: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(Palette.gold)
            Text("ما فيه رابط تشغيل")
                .font(.custom("Tajawal-Bold", size: 17))
                .foregroundColor(.white)
            Button("إغلاق") { dismiss() }
                .foregroundColor(.black)
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .background(Palette.brand)
                .clipShape(Capsule())
        }
    }
}

// MARK: - Custom AVPlayer UI

struct AVPlayerScreen: View {
    let url: URL
    let title: String
    let sources: [PlaySource]
    @Binding var index: Int
    var episode: MediaEpisode? = nil
    var progressKey: String? = nil
    let onClose: () -> Void
    var onBackToWeb: (() -> Void)? = nil

    @StateObject private var engine = PlayerEngine()
    @State private var controlsVisible = true
    @State private var locked = false
    @State private var hideTask: Task<Void, Never>? = nil
    @State private var sliderValue: Double = 0
    @State private var isDragging = false
    @State private var rate: Float = 1.0
    @State private var fillScreen = false
    @State private var skipToast: String? = nil
    @State private var toastTask: Task<Void, Never>? = nil
    @State private var brightnessStart: CGFloat? = nil
    @State private var brightnessHUD: CGFloat? = nil

    private var total: Double {
        engine.duration > 0 ? engine.duration : max(sliderValue, 1)
    }

    var body: some View {
        ZStack {
            PlayerLayerView(
                player: engine.player,
                videoGravity: fillScreen ? .resizeAspectFill : .resizeAspect
            )
            .ignoresSafeArea()

            // Tap / double-tap layer
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 16)
                        .onChanged { value in
                            guard !locked else { return }
                            let w = UIScreen.main.bounds.width
                            if value.startLocation.x < w * 0.45 && abs(value.translation.height) > abs(value.translation.width) {
                                if brightnessStart == nil {
                                    brightnessStart = UIScreen.main.brightness
                                }
                                let delta = -value.translation.height / 240.0
                                let next = min(max((brightnessStart ?? 0.5) + delta, 0.05), 1.0)
                                UIScreen.main.brightness = next
                                brightnessHUD = next
                            }
                        }
                        .onEnded { _ in
                            brightnessStart = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    brightnessHUD = nil
                                }
                            }
                        }
                )
                .simultaneousGesture(
                    SpatialTapGesture(count: 2)
                        .onEnded { value in
                            guard !locked else { return }
                            let w = UIScreen.main.bounds.width
                            if value.location.x < w / 3 {
                                engine.skip(-10)
                                flashToast("-10 ث")
                            } else if value.location.x > w * 2 / 3 {
                                engine.skip(10)
                                flashToast("+10 ث")
                            } else {
                                engine.toggle()
                            }
                            showControls()
                        }
                )
                .simultaneousGesture(
                    TapGesture().onEnded {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            controlsVisible.toggle()
                        }
                        if controlsVisible { scheduleHide() }
                    }
                )

            // Brightness HUD
            if let b = brightnessHUD {
                HStack(spacing: 8) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Palette.gold)
                    Text("\(Int(b * 100))%")
                        .font(.custom("Tajawal-Bold", size: 13).monospacedDigit())
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(Color.black.opacity(0.72)))
                .allowsHitTesting(false)
            }

            if let toast = skipToast {
                Text(toast)
                    .font(.custom("Tajawal-ExtraBold", size: 16))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.68)))
                    .transition(.scale.combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            if engine.buffering && !engine.failed {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: Palette.accent2))
                    .scaleEffect(1.4)
            }

            if engine.failed {
                VStack(spacing: 12) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 34))
                        .foregroundColor(Palette.gold)
                    Text("تعذّر تشغيل هذا المصدر")
                        .font(.custom("Tajawal-Bold", size: 15))
                        .foregroundColor(.white)
                    HStack(spacing: 10) {
                        Button("إعادة المحاولة") {
                            engine.load(url, progressKey: progressKey)
                        }
                        .font(.custom("Tajawal-Bold", size: 13))
                        .foregroundColor(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(Palette.brand)
                        .clipShape(Capsule())

                        if sources.count > 1 {
                            Button("المصدر التالي") {
                                index = (index + 1) % sources.count
                            }
                            .font(.custom("Tajawal-Bold", size: 13))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                        }
                    }
                }
            }

            if controlsVisible {
                if locked {
                    VStack {
                        HStack {
                            Spacer()
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    locked = false
                                }
                                scheduleHide()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "lock.fill")
                                    Text("فتح القفل")
                                }
                                .font(.custom("Tajawal-Bold", size: 12))
                                .foregroundColor(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Palette.gold))
                            }
                            Spacer()
                        }
                        .padding(.top, 18)
                        Spacer()
                    }
                    .transition(.opacity)
                } else {
                    controlsOverlay
                        .transition(.opacity)
                }
            }
        }
        .background(Color.black)
        .statusBarHidden(true)
        .onAppear {
            engine.load(url, progressKey: progressKey)
            scheduleHide()
        }
        .onDisappear {
            hideTask?.cancel()
            toastTask?.cancel()
            engine.saveProgressNow()
            engine.player.pause()
        }
        .onChange(of: engine.currentTime) { value in
            if !isDragging {
                sliderValue = value
            }
        }
    }

    private var controlsOverlay: some View {
        VStack(spacing: 0) {
            // top bar
            HStack(spacing: 10) {
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.custom("Tajawal-Bold", size: 14))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text("مشغل XTV BOX")
                        .font(.custom("Tajawal-Medium", size: 10))
                        .foregroundColor(Palette.dim)
                }
                Spacer(minLength: 4)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        fillScreen.toggle()
                    }
                    showControls()
                } label: {
                    Image(systemName: fillScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        locked = true
                        controlsVisible = true
                    }
                    scheduleHide()
                } label: {
                    Image(systemName: "lock.open")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                }

                if let back = onBackToWeb {
                    Button {
                        back()
                    } label: {
                        Image(systemName: "globe")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                    }
                }

                AirPlayButton()
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.black.opacity(0.55)))

                if sources.count > 1 {
                    Menu {
                        ForEach(sources.indices, id: \.self) { i in
                            Button {
                                switchSource(i)
                            } label: {
                                if i == index {
                                    Label(sources[i].label, systemImage: "checkmark")
                                } else {
                                    Text(sources[i].label)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "slider.horizontal.3")
                            Text(currentLabel)
                        }
                        .font(.custom("Tajawal-Bold", size: 11))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(
                LinearGradient(
                    colors: [Color.black.opacity(0.75), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            Spacer()

            // center controls
            HStack(spacing: 36) {
                Button {
                    engine.skip(-10)
                    flashToast("-10 ث")
                    showControls()
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(.white)
                        .frame(width: 60, height: 60)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                }

                Button {
                    engine.toggle()
                    showControls()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(.black)
                        .frame(width: 76, height: 76)
                        .background(Circle().fill(Palette.brand))
                        .shadow(color: Palette.accent.opacity(0.5), radius: 14, y: 4)
                }

                Button {
                    engine.skip(10)
                    flashToast("+10 ث")
                    showControls()
                } label: {
                    Image(systemName: "goforward.10")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(.white)
                        .frame(width: 60, height: 60)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                }
            }

            Spacer()

            // bottom bar
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    Text(timeText(sliderValue))
                        .font(.custom("Tajawal-Medium", size: 11).monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: 48, alignment: .leading)

                    Slider(
                        value: Binding(
                            get: { min(max(sliderValue, 0), total) },
                            set: { sliderValue = $0 }
                        ),
                        in: 0...total,
                        onEditingChanged: { editing in
                            isDragging = editing
                            if !editing {
                                engine.seek(to: sliderValue)
                                scheduleHide()
                            }
                        }
                    )
                    .tint(Palette.accent2)

                    Text(timeText(total))
                        .font(.custom("Tajawal-Medium", size: 11).monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: 48, alignment: .trailing)
                }

                HStack(spacing: 12) {
                    Menu {
                        ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { r in
                            Button {
                                rate = Float(r)
                                engine.setRate(Float(r))
                            } label: {
                                Text(String(format: "%.2gx", r))
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "speedometer")
                            Text(String(format: "%.2gx", rate))
                        }
                        .font(.custom("Tajawal-Bold", size: 12))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            fillScreen.toggle()
                        }
                        showControls()
                    } label: {
                        Text(fillScreen ? "ملء الشاشة" : "مناسب")
                            .font(.custom("Tajawal-Bold", size: 11))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }

                    if episode != nil {
                        Button {
                            engine.skip(85)
                            flashToast("تخطّي المقدمة +85 ث")
                            showControls()
                        } label: {
                            Text("تخطّي المقدمة")
                                .font(.custom("Tajawal-Bold", size: 11))
                                .foregroundColor(.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Palette.accent2))
                        }
                    }

                    Spacer()

                    Text("جودة: \(currentLabel)")
                        .font(.custom("Tajawal-Bold", size: 11))
                        .foregroundColor(Palette.gold)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 18)
            .padding(.top, 10)
            .background(
                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.75)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    private var currentLabel: String {
        if sources.indices.contains(index) {
            return sources[index].label
        }
        return "تلقائي"
    }

    private func switchSource(_ i: Int) {
        engine.saveProgressNow()
        index = i
    }

    private func flashToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) {
            skipToast = text
        }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 750_000_000)
            if Task.isCancelled { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.2)) {
                    skipToast = nil
                }
            }
        }
    }

    private func showControls() {
        withAnimation(.easeInOut(duration: 0.2)) {
            controlsVisible = true
        }
        scheduleHide()
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4 * 1_000_000_000)
            if Task.isCancelled { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.25)) {
                    controlsVisible = false
                }
            }
        }
    }

    private func timeText(_ s: Double) -> String {
        if !s.isFinite || s <= 0 { return "0:00" }
        let total = Int(s)
        let h = total / 3600
        let m = (total % 3600) / 60
        let sec = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, sec)
        }
        return String(format: "%d:%02d", m, sec)
    }
}
