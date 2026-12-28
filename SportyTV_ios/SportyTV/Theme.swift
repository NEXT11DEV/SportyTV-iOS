import SwiftUI

// MARK: - Design tokens
//
// هوية بصرية واحدة: أسود سينمائي + عاجي دافئ + لون أساسي واحد.
// كل الألوان قابلة للتغيير من لوحة التحكم عن بعد (Remote.swift).

enum Palette {

    // ---- dynamic (remote controlled) ----
    static var accent = Color(hex: "#FF4D2E") ?? Color.orange
    static var accent2 = Color(hex: "#FFB020") ?? Color.yellow

    // ---- static ----
    static let bg = Color(hex: "#08090B") ?? Color.black
    static let bgSoft = Color(hex: "#0F1115") ?? Color.black
    static let surface = Color(hex: "#14161B") ?? Color.black
    static let card = Color.white.opacity(0.045)
    static let stroke = Color.white.opacity(0.085)
    static let dim = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.34)
    static let gold = Color(hex: "#FFC857") ?? Color.yellow
    static let green = Color(hex: "#34D399") ?? Color.green
    static let red = Color(hex: "#FF3B30") ?? Color.red
    static let ink = Color(hex: "#0A0B0D") ?? Color.black

    static var brand: LinearGradient {
        LinearGradient(
            colors: [accent, accent.opacity(0.78)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var brandSoft: LinearGradient {
        LinearGradient(
            colors: [accent.opacity(0.20), accent.opacity(0.02)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var bgGrad: LinearGradient {
        LinearGradient(
            colors: [
                Color(hex: "#101218") ?? bg,
                bg,
                Color(hex: "#050506") ?? bg
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static let posterFade = LinearGradient(
        colors: [Color.black.opacity(0.0), Color.black.opacity(0.92)],
        startPoint: .center,
        endPoint: .bottom
    )

    static func apply(accentHex: String?, accent2Hex: String?) {
        if let a = accentHex, let c = Color(hex: a) { accent = c }
        if let a = accent2Hex, let c = Color(hex: a) { accent2 = c }
    }
}

// MARK: - Surfaces

struct GlassCard: ViewModifier {
    var radius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Palette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Palette.stroke, lineWidth: 1)
            )
    }
}

extension View {
    func glass(_ radius: CGFloat = 20) -> some View {
        modifier(GlassCard(radius: radius))
    }

    func surface(_ radius: CGFloat = 20) -> some View {
        modifier(GlassCard(radius: radius))
    }
}

// MARK: - Navigation / inputs

struct NavCircleButton: View {
    let icon: String
    var badge: Int = 0
    var tint: Color = .white

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if #available(iOS 26.0, *) {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(tint)
                        .frame(width: 40, height: 40)
                        .glassEffect(.regular.interactive(), in: .circle)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(tint)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                        .overlay(Circle().stroke(Palette.stroke, lineWidth: 1))
                }
            }
            if badge > 0 {
                Text("\(min(badge, 99))")
                    .font(.custom("Tajawal-ExtraBold", size: 9))
                    .foregroundColor(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Palette.accent))
                    .offset(x: 3, y: -3)
            }
        }
    }
}

// MARK: - Badges

struct SourceBadge: View {
    let source: MediaSource
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(source.color)
                .frame(width: compact ? 5 : 6, height: compact ? 5 : 6)
            Text("مكتبة")
                .font(.custom("Tajawal-Bold", size: compact ? 9 : 10))
                .foregroundColor(.white.opacity(0.92))
        }
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 3 : 4)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
    }
}

struct QualityChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.custom("Tajawal-ExtraBold", size: 9))
            .foregroundColor(Palette.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Palette.gold)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

struct PillBadge: View {
    let text: String
    var color: Color = Palette.accent2

    var body: some View {
        Text(text)
            .font(.custom("Tajawal-Bold", size: 10))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
            .overlay(Capsule().stroke(color.opacity(0.30), lineWidth: 1))
    }
}

/// شارة تقييم IMDb — ذهبية، واضحة، بدون مبالغة.
struct IMDbBadge: View {
    let rating: Double
    var votes: Int? = nil

    private var votesText: String {
        guard let v = votes, v > 0 else { return "" }
        if v >= 1_000_000 { return String(format: "%.1fM", Double(v) / 1_000_000) }
        if v >= 1_000 { return String(format: "%.0fK", Double(v) / 1_000) }
        return "\(v)"
    }

    var body: some View {
        HStack(spacing: 5) {
            Text("IMDb")
                .font(.custom("Tajawal-ExtraBold", size: 9))
                .foregroundColor(Palette.ink)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Palette.gold)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            Text(String(format: "%.1f", rating))
                .font(.custom("Tajawal-ExtraBold", size: 12))
                .foregroundColor(.white)
            if !votesText.isEmpty {
                Text(votesText)
                    .font(.custom("Tajawal-Medium", size: 10))
                    .foregroundColor(Palette.faint)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
    }
}

struct RatingPill: View {
    let text: String

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "star.fill").font(.system(size: 8))
            Text(text).font(.custom("Tajawal-ExtraBold", size: 10))
        }
        .foregroundColor(Palette.gold)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.66))
        .clipShape(Capsule())
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Rectangle()
                .fill(Palette.accent)
                .frame(width: 3, height: 16)
                .clipShape(Capsule())
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.custom("Tajawal-ExtraBold", size: 17))
                    .foregroundColor(.white)
                if let s = subtitle, !s.isEmpty {
                    Text(s)
                        .font(.custom("Tajawal-Medium", size: 11))
                        .foregroundColor(Palette.faint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
    }
}

struct TagChip: View {
    let text: String
    var selected: Bool = false

    var body: some View {
        Text(text)
            .font(.custom("Tajawal-Bold", size: 12))
            .foregroundColor(selected ? Palette.ink : .white.opacity(0.86))
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background(
                Group {
                    if selected {
                        Capsule().fill(Palette.accent)
                    } else {
                        Capsule().fill(Color.white.opacity(0.055))
                    }
                }
            )
            .overlay(
                Capsule().stroke(Color.white.opacity(selected ? 0 : 0.08), lineWidth: 1)
            )
    }
}

struct LiveDot: View {
    @State private var on = false

    var body: some View {
        Circle()
            .fill(Palette.red)
            .frame(width: 7, height: 7)
            .overlay(Circle().stroke(Palette.red.opacity(0.45), lineWidth: on ? 5 : 0))
            .onAppear {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    on = true
                }
            }
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(Palette.ink)
            .background(Palette.brand)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Palette.stroke, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

// MARK: - Color from hex

extension Color {
    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 8 { s = String(s.suffix(6)) }
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        self.init(
            red: Double((v >> 16) & 0xFF) / 255.0,
            green: Double((v >> 8) & 0xFF) / 255.0,
            blue: Double(v & 0xFF) / 255.0
        )
    }
}

// MARK: - Small helpers

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 1)
    }
}

struct LoadingLine: View {
    let text: String

    var body: some View {
        HStack(spacing: 9) {
            ProgressView().tint(Palette.accent)
            Text(text)
                .font(.custom("Tajawal-Medium", size: 12))
                .foregroundColor(Palette.dim)
        }
    }
}

struct EmptyNote: View {
    let icon: String
    let title: String
    var text: String = ""

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .light))
                .foregroundColor(Palette.faint)
            Text(title)
                .font(.custom("Tajawal-Bold", size: 14))
                .foregroundColor(.white.opacity(0.9))
            if !text.isEmpty {
                Text(text)
                    .font(.custom("Tajawal-Regular", size: 12))
                    .foregroundColor(Palette.faint)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }
}
