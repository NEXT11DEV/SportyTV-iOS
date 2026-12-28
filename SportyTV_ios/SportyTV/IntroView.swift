import SwiftUI
import AVFoundation

@MainActor
final class IntroSoundPlayer: ObservableObject {
    private var player: AVAudioPlayer?

    func play(muted: Bool) {
        guard !muted else { return }
        guard let url = Bundle.main.url(forResource: "xtv_intro", withExtension: "wav") else { return }
        do {
            // ambient: ما يقطع صوت Spotify أو المكالمات
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.volume = 0.85
            p.prepareToPlay()
            p.play()
            self.player = p
        } catch {
            // تجاهل بصمت لو الجهاز صامت
        }
    }

    func stop() {
        player?.stop()
        player = nil
    }
}

struct IntroView: View {
    var soundAllowed: Bool = true
    let onFinish: () -> Void

    @StateObject private var sound = IntroSoundPlayer()
    @AppStorage("xtv_intro_muted") private var muted = false

    @State private var logoScale: CGFloat = 0.62
    @State private var logoOpacity: Double = 0
    @State private var glowScale: CGFloat = 0.55
    @State private var glowOpacity: Double = 0
    @State private var ringScale: CGFloat = 0.72
    @State private var ringOpacity: Double = 0
    @State private var textOffset: CGFloat = 18
    @State private var textOpacity: Double = 0
    @State private var sheenOffset: CGFloat = -220
    @State private var fadeOut: Double = 1

    var body: some View {
        ZStack {
            // Deep obsidian cinema backdrop
            LinearGradient(
                colors: [Color(red: 0.03, green: 0.03, blue: 0.04), Color(red: 0.07, green: 0.04, blue: 0.03), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // Ambient warm coral/amber radial bloom
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 1.0, green: 0.36, blue: 0.16).opacity(0.42),
                            Color(red: 1.0, green: 0.68, blue: 0.12).opacity(0.16),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 210
                    )
                )
                .frame(width: 420, height: 420)
                .scaleEffect(glowScale)
                .opacity(glowOpacity)
                .blur(radius: 18)

            // Expanding cinematic shockwave ring
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [Color(red: 1.0, green: 0.55, blue: 0.22).opacity(0.65), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 2
                )
                .frame(width: 190, height: 190)
                .scaleEffect(ringScale)
                .opacity(ringOpacity)

            VStack(spacing: 22) {
                ZStack {
                    Image("intro_logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 128, height: 128)
                        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                        .overlay(
                            // Metallic light sweep across emblem
                            LinearGradient(
                                colors: [Color.clear, Color.white.opacity(0.32), Color.clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: 72)
                            .rotationEffect(.degrees(22))
                            .offset(x: sheenOffset)
                            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 30, style: .continuous)
                                .stroke(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.28), Color(red: 1.0, green: 0.45, blue: 0.18).opacity(0.35), Color.white.opacity(0.06)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.2
                                )
                        )
                        .shadow(color: Color(red: 1.0, green: 0.36, blue: 0.16).opacity(0.45), radius: 28, y: 10)
                }
                .scaleEffect(logoScale)
                .opacity(logoOpacity)

                VStack(spacing: 6) {
                    Text("XTV BOX")
                        .font(.custom("Tajawal-ExtraBold", size: 32))
                        .tracking(4)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.white, Color(red: 1.0, green: 0.85, blue: 0.72)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    Text("أفلام • مسلسلات • بث مباشر")
                        .font(.custom("Tajawal-Medium", size: 13))
                        .foregroundColor(.white.opacity(0.62))
                }
                .offset(y: textOffset)
                .opacity(textOpacity)
            }

            // Mute & Skip subtle controls
            VStack {
                HStack {
                    Button {
                        muted.toggle()
                        if muted { sound.stop() }
                    } label: {
                        Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white.opacity(0.75))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    Spacer()
                    Button {
                        finishNow()
                    } label: {
                        Text("تخطّي")
                            .font(.custom("Tajawal-Bold", size: 12))
                            .foregroundColor(.white.opacity(0.75))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                Spacer()
            }
            .opacity(fadeOut)
        }
        .opacity(fadeOut)
        .contentShape(Rectangle())
        .onTapGesture {
            finishNow()
        }
        .onAppear {
            sound.play(muted: muted || !soundAllowed)

            withAnimation(.spring(response: 0.72, dampingFraction: 0.72)) {
                logoScale = 1.0
                logoOpacity = 1.0
            }
            withAnimation(.easeOut(duration: 0.95)) {
                glowScale = 1.18
                glowOpacity = 1.0
            }
            withAnimation(.easeOut(duration: 1.1).delay(0.18)) {
                ringScale = 1.85
                ringOpacity = 0.0
            }
            ringOpacity = 0.75

            withAnimation(.easeOut(duration: 0.75).delay(0.32)) {
                textOffset = 0
                textOpacity = 1.0
            }
            withAnimation(.easeInOut(duration: 0.85).delay(0.45)) {
                sheenOffset = 220
            }

            Task {
                try? await Task.sleep(nanoseconds: 2_350_000_000)
                await MainActor.run {
                    finishNow()
                }
            }
        }
    }

    private func finishNow() {
        guard fadeOut > 0.5 else { return }
        withAnimation(.easeOut(duration: 0.32)) {
            fadeOut = 0
        }
        Task {
            try? await Task.sleep(nanoseconds: 340_000_000)
            await MainActor.run {
                sound.stop()
                onFinish()
            }
        }
    }
}
