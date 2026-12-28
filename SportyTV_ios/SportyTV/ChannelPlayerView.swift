import SwiftUI
import AVKit
import UIKit

struct PlayerBox: UIViewControllerRepresentable {
    let url: URL
    var fillsScreen: Bool = false

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = AVPlayer(url: url)
        vc.allowsPictureInPicturePlayback = true
        vc.videoGravity = fillsScreen ? .resizeAspectFill : .resizeAspect
        vc.player?.play()
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        let target: AVLayerVideoGravity = fillsScreen ? .resizeAspectFill : .resizeAspect
        if uiViewController.videoGravity != target {
            uiViewController.videoGravity = target
        }
    }
}

struct ChannelPlayerView: View {
    @EnvironmentObject var store: AppStore
    let channel: Channel
    @State private var sourceIdx: Int = 0
    @State private var fillsScreen: Bool = false

    private var sources: [StreamSource] {
        let base = store.resolveSources(channel.sources)
        var out: [StreamSource] = []
        var seen = Set<String>()
        for s in base {
            for (i, u) in XTVStream.variants(s.url).enumerated() {
                if seen.contains(u) { continue }
                seen.insert(u)
                let raw = (s.label ?? "")
                let label = i == 0 ? (raw.isEmpty ? "مصدر 1" : raw) : "بديل \(i)"
                out.append(StreamSource(label: label, type: s.type, url: u, network: s.network))
            }
        }
        return out
    }

    var body: some View {
        ZStack {
            Palette.bgGrad.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    playerBlock
                        .padding(.horizontal, 12)
                        .padding(.top, 6)

                    // Quick control bar
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { fillsScreen.toggle() }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: fillsScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 12, weight: .bold))
                                Text(fillsScreen ? "ملائمة" : "ملء الشاشة")
                                    .font(.custom("Tajawal-Bold", size: 12))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        if sources.count > 1 {
                            Button {
                                sourceIdx = (sourceIdx + 1) % sources.count
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.system(size: 12, weight: .bold))
                                    Text("تبديل المصدر (\(sourceIdx + 1)/\(sources.count))")
                                        .font(.custom("Tajawal-Bold", size: 12))
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Palette.accent.opacity(0.24)))
                                .overlay(Capsule().stroke(Palette.accent.opacity(0.45), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)

                    HStack(spacing: 12) {
                        ChannelLogo(channel: channel, size: 58)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(channel.name)
                                .font(.custom("Tajawal-ExtraBold", size: 19))
                                .foregroundColor(.white)
                                .lineLimit(2)
                            HStack(spacing: 6) {
                                if channel.isLive {
                                    HStack(spacing: 4) {
                                        LiveDot()
                                        Text("مباشر")
                                            .font(.custom("Tajawal-Bold", size: 11))
                                            .foregroundColor(Palette.red)
                                    }
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Palette.red.opacity(0.14)))
                                }
                                if let q = channel.quality, !q.isEmpty {
                                    Text(q)
                                        .font(.custom("Tajawal-Bold", size: 10))
                                        .foregroundColor(.black)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Palette.gold)
                                        .clipShape(Capsule())
                                }
                                if let g = channel.groupName, !g.isEmpty {
                                    Text(g)
                                        .font(.custom("Tajawal-Medium", size: 11))
                                        .foregroundColor(Palette.dim)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .glass(18)
                    .padding(.horizontal, 16)

                    if sources.count > 1 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("المصادر المتاحة")
                                .font(.custom("Tajawal-Bold", size: 12))
                                .foregroundColor(Palette.dim)
                                .padding(.horizontal, 16)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(0..<sources.count, id: \.self) { i in
                                        Button {
                                            sourceIdx = i
                                        } label: {
                                            Text(sources[i].label?.isEmpty == false ? (sources[i].label ?? "مصدر") : "مصدر \(i + 1)")
                                                .font(.custom("Tajawal-Bold", size: 12))
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 8)
                                                .background(
                                                    Capsule().fill(i == sourceIdx ? Palette.accent2.opacity(0.95) : Color.white.opacity(0.07))
                                                )
                                                .overlay(
                                                    Capsule().stroke(i == sourceIdx ? Color.clear : Color.white.opacity(0.12), lineWidth: 1)
                                                )
                                                .foregroundColor(i == sourceIdx ? .black : .white)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("وضع الشبكة")
                            .font(.custom("Tajawal-Bold", size: 12))
                            .foregroundColor(Palette.dim)
                        HStack(spacing: 8) {
                            ForEach(NetMode.allCases) { m in
                                Button {
                                    store.setNetMode(m)
                                    sourceIdx = 0
                                } label: {
                                    Text(m.label)
                                        .font(.custom("Tajawal-Bold", size: 12))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule().fill(store.netMode == m ? Palette.accent.opacity(0.9) : Color.white.opacity(0.07))
                                        )
                                        .foregroundColor(.white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)
                    .glass(16)
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 40)
            }
        }
        .navigationTitle(channel.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.bg, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    @ViewBuilder
    private var playerBlock: some View {
        ZStack(alignment: .topTrailing) {
            if sources.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "antenna.radiowaves.left.and.right.slash")
                        .font(.system(size: 32))
                        .foregroundColor(Palette.faint)
                    Text("ما فيه بث متاح لهالقناة حالياً.")
                        .font(.custom("Tajawal-Medium", size: 13))
                        .foregroundColor(Palette.dim)
                }
                .frame(maxWidth: .infinity, minHeight: 215)
                .background(Color.black.opacity(0.65))
            } else if let url = URL(string: sources[min(sourceIdx, sources.count - 1)].url) {
                PlayerBox(url: url, fillsScreen: fillsScreen)
                    .id(url.absoluteString)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .background(Color.black)
            }

            if channel.isLive && !sources.isEmpty {
                HStack(spacing: 5) {
                    LiveDot()
                    Text("LIVE")
                        .font(.custom("Tajawal-ExtraBold", size: 10))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.60)))
                .overlay(Capsule().stroke(Palette.red.opacity(0.55), lineWidth: 1))
                .padding(10)
                .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
    }
}
