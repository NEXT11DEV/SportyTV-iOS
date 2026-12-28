import SwiftUI

struct DaySection: Identifiable {
    let id: String
    let title: String
    let items: [MatchItem]
}

private let isoParser: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f
}()

private let dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "ar")
    f.dateFormat = "EEEE d MMM"
    return f
}()

private let timeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f
}()

func parseDate(_ s: String?) -> Date? {
    guard let s = s, !s.isEmpty else { return nil }
    if let d = isoParser.date(from: s) { return d }
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f.date(from: s)
}

// MARK: - Match extensions

extension MatchItem {
    var title: String {
        "\(homeName ?? "المستضيف") ضد \(awayName ?? "الضيف")"
    }
    var homeColorValue: Color { Color(hex: homeColor) ?? Palette.accent }
    var awayColorValue: Color { Color(hex: awayColor) ?? Palette.accent2 }
    var leagueColorValue: Color { Color(hex: leagueColor) ?? Palette.gold }
    var isLive: Bool { status == "live" }
    var isFinished: Bool { status == "finished" }
    var homeLetters: String {
        if let s = homeShort, !s.isEmpty { return String(s.prefix(3)).uppercased() }
        return String((homeName ?? "H").prefix(2)).uppercased()
    }
    var awayLetters: String {
        if let s = awayShort, !s.isEmpty { return String(s.prefix(3)).uppercased() }
        return String((awayName ?? "A").prefix(2)).uppercased()
    }
    var statusText: String {
        if isLive {
            if let m = minute, m > 0 { return "مباشر \(m)'" }
            return "مباشر"
        }
        if isFinished { return "انتهت" }
        return "لم تبدأ"
    }
}

// MARK: - Team badge

struct TeamBadge: View {
    let letters: String
    var color: Color
    var size: CGFloat = 42

    var body: some View {
        XTVCrest(letters: letters, color: color, size: size)
    }
}

// MARK: - Screen

struct MatchesView: View {
    @EnvironmentObject var store: AppStore
    @State private var filter = 0   // 0 all, 1 live, 2 today

    private var sections: [DaySection] {
        var order: [String] = []
        var map: [String: [MatchItem]] = [:]
        for m in store.matches {
            if filter == 1 && !m.isLive { continue }
            let d = parseDate(m.kickoff)
            let key: String
            if let d = d {
                let f = DateFormatter()
                f.dateFormat = "yyyy-MM-dd"
                key = f.string(from: d)
            } else {
                key = "غير محدد"
            }
            if map[key] == nil {
                order.append(key)
                map[key] = []
            }
            map[key]?.append(m)
        }
        // ترتيب الأيام: اليوم أولاً، بعدها القادم بالترتيب الزمني، وبالآخر الماضي (الأحدث أولاً)
        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyy-MM-dd"
        let todayKey = dayFmt.string(from: Date())
        func rank(_ k: String) -> (Int, String) {
            if k == "غير محدد" { return (3, k) }
            if k == todayKey { return (0, "") }
            return k > todayKey ? (1, k) : (2, k)
        }
        let sortedKeys = order.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra.0 != rb.0 { return ra.0 < rb.0 }
            if ra.0 == 2 { return a > b }   // الماضي: الأحدث أولاً
            if ra.0 == 3 { return false }
            return a < b
        }
        return sortedKeys.map { k in
            var title = k
            if let d = isoParser.date(from: k + "T00:00:00Z") {
                title = dayFormatter.string(from: d)
            }
            let sortedItems = (map[k] ?? []).sorted { a, b in
                let ra = a.isLive ? 0 : (a.isFinished ? 2 : 1)
                let rb = b.isLive ? 0 : (b.isFinished ? 2 : 1)
                if ra != rb { return ra < rb }
                let da = parseDate(a.kickoff) ?? .distantFuture
                let db = parseDate(b.kickoff) ?? .distantFuture
                if da != db { return da < db }
                return (a.leagueName ?? "") < (b.leagueName ?? "")
            }
            return DaySection(id: k, title: title, items: sortedItems)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.bgGrad.ignoresSafeArea()
                VStack(spacing: 10) {
                    header
                    filterChips
                    content
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("المباريات")
                    .font(.custom("Tajawal-ExtraBold", size: 24))
                    .foregroundColor(.white)
                HStack(spacing: 6) {
                    Text("\(store.matches.count) مباراة")
                        .font(.custom("Tajawal-Medium", size: 11))
                        .foregroundColor(Palette.dim)
                    if store.matches.contains(where: { $0.isLive }) {
                        LiveDot()
                        Text("مباشر الآن")
                            .font(.custom("Tajawal-Medium", size: 11))
                            .foregroundColor(Palette.red)
                    }
                }
            }
            Spacer()
            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { filter = 0 } label: { TagChip(text: "الكل", selected: filter == 0) }.buttonStyle(.plain)
                Button { filter = 1 } label: { TagChip(text: "مباشر", selected: filter == 1) }.buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.matches.isEmpty {
            VStack(spacing: 10) {
                ProgressView().tint(Palette.accent2)
                Text("جارٍ تحميل المباريات…")
                    .font(.custom("Tajawal-Medium", size: 12))
                    .foregroundColor(Palette.dim)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if sections.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "sportscourt")
                    .font(.system(size: 36))
                    .foregroundColor(Palette.faint)
                Text("ما فيه مباريات حالياً")
                    .font(.custom("Tajawal-Bold", size: 15))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(sections) { sec in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Palette.brand)
                                    .frame(width: 4, height: 16)
                                Text(sec.title)
                                    .font(.custom("Tajawal-ExtraBold", size: 15))
                                    .foregroundColor(.white)
                                Text("\(sec.items.count)")
                                    .font(.custom("Tajawal-Bold", size: 10))
                                    .foregroundColor(Palette.dim)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.white.opacity(0.08)))
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 16)

                            ForEach(sec.items) { m in
                                NavigationLink {
                                    MatchDetailView(match: m)
                                } label: {
                                    MatchCard(match: m)
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
                .padding(.bottom, 110)
                .padding(.top, 2)
            }
            .refreshable { await store.refresh() }
        }
    }
}

// MARK: - Match card

struct MatchCard: View {
    let match: MatchItem

    private var timeText: String {
        if let d = parseDate(match.kickoff) {
            return timeFormatter.string(from: d)
        }
        return "--:--"
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                Circle()
                    .fill(match.leagueColorValue)
                    .frame(width: 8, height: 8)
                Text(match.leagueName ?? "مباراة")
                    .font(.custom("Tajawal-Bold", size: 12))
                    .foregroundColor(Palette.dim)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if match.isLive {
                    HStack(spacing: 4) {
                        LiveDot()
                        Text(match.statusText)
                            .font(.custom("Tajawal-Bold", size: 11))
                            .foregroundColor(Palette.red)
                    }
                } else if match.isFinished {
                    PillBadge(text: "انتهت", color: Palette.faint)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 10, weight: .bold))
                        Text(timeText)
                            .font(.custom("Tajawal-Bold", size: 11))
                    }
                    .foregroundColor(Palette.gold)
                }
            }

            HStack(alignment: .center, spacing: 10) {
                teamBlock(name: match.homeName ?? "المستضيف", letters: match.homeLetters, color: match.homeColorValue)

                VStack(spacing: 4) {
                    if let sh = match.scoreHome, let sa = match.scoreAway, (match.isFinished || match.isLive) {
                        Text("\(sh) - \(sa)")
                            .font(.custom("Tajawal-ExtraBold", size: 24))
                            .foregroundColor(.white)
                    } else {
                        Text(timeText)
                            .font(.custom("Tajawal-ExtraBold", size: 20))
                            .foregroundColor(.white)
                        Text(match.isFinished ? "انتهت" : "VS")
                            .font(.custom("Tajawal-Medium", size: 10))
                            .foregroundColor(Palette.faint)
                    }
                }
                .frame(width: 64)

                teamBlock(name: match.awayName ?? "الضيف", letters: match.awayLetters, color: match.awayColorValue)
            }

            if let v = match.venue, !v.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 10))
                    Text(v)
                        .font(.custom("Tajawal-Medium", size: 11))
                    Spacer(minLength: 0)
                }
                .foregroundColor(Palette.faint)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            match.leagueColorValue.opacity(0.16),
                            Color.white.opacity(0.045)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    match.isLive ? Palette.red.opacity(0.45) : Color.white.opacity(0.10),
                    lineWidth: 1
                )
        )
    }

    private func teamBlock(name: String, letters: String, color: Color) -> some View {
        VStack(spacing: 6) {
            TeamBadge(letters: letters, color: color, size: 44)
            Text(name)
                .font(.custom("Tajawal-Bold", size: 12))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Detail

struct MatchDetailView: View {
    let match: MatchItem
    @State private var playing = false

    /// روابط البث المتاحة للمباراة (مع البدائل)
    private var playSources: [PlaySource] {
        var out: [PlaySource] = []
        var seen = Set<String>()
        for s in match.stream?.sources ?? [] where !s.url.isEmpty {
            for (i, u) in XTVStream.variants(s.url).enumerated() {
                if seen.contains(u) { continue }
                seen.insert(u)
                let raw = (s.label ?? "").isEmpty ? "مصدر \(out.count + 1)" : (s.label ?? "")
                out.append(PlaySource(
                    id: u,
                    label: i == 0 ? raw : "\(raw) (بديل \(i))",
                    rank: 100 - out.count,
                    url: u,
                    embed: nil,
                    source: .cinemaBox
                ))
            }
        }
        return out
    }

    var body: some View {
        ZStack {
            Palette.bgGrad.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    scoreboard
                    if !playSources.isEmpty {
                        Button {
                            playing = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 15, weight: .bold))
                                Text(match.isLive ? "شاهد المباراة الآن" : "تشغيل المباراة")
                                    .font(.custom("Tajawal-ExtraBold", size: 15))
                                Spacer(minLength: 0)
                                if let q = match.stream?.sources?.first?.label, !q.isEmpty {
                                    Text(q)
                                        .font(.custom("Tajawal-Bold", size: 11))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Color.black.opacity(0.25)))
                                }
                            }
                            .foregroundColor(Palette.ink)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 16)
                            .frame(maxWidth: .infinity)
                            .background(
                                LinearGradient(
                                    colors: [Palette.accent, Palette.accent2],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .shadow(color: Palette.accent.opacity(0.35), radius: 12, y: 6)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                    }
                    if let v = match.venue, !v.isEmpty {
                        infoRow(icon: "mappin.and.ellipse", title: "الملعب", value: v)
                    }
                    if let g = match.groupName, !g.isEmpty {
                        infoRow(icon: "square.grid.2x2", title: "المجموعة", value: g)
                    }
                    if let r = match.round, r > 0 {
                        infoRow(icon: "flag.checkered", title: "الجولة", value: "\(r)")
                    }
                    if !match.eventList.isEmpty {
                        eventsBlock
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .fullScreenCover(isPresented: $playing) {
            PlayerScreen(
                title: match.title,
                sources: playSources,
                episode: nil,
                playIntro: false
            )
        }
        .navigationTitle("تفاصيل المباراة")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.bg, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private var scoreboard: some View {
        VStack(spacing: 16) {
            HStack(spacing: 6) {
                Circle().fill(match.leagueColorValue).frame(width: 9, height: 9)
                Text(match.leagueName ?? "مباراة")
                    .font(.custom("Tajawal-Bold", size: 13))
                    .foregroundColor(Palette.dim)
                if let c = match.leagueCity, !c.isEmpty {
                    Text("· \(c)")
                        .font(.custom("Tajawal-Medium", size: 12))
                        .foregroundColor(Palette.faint)
                }
                Spacer(minLength: 0)
            }

            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 8) {
                    TeamBadge(letters: match.homeLetters, color: match.homeColorValue, size: 68)
                    Text(match.homeName ?? "")
                        .font(.custom("Tajawal-Bold", size: 14))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 6) {
                    if let sh = match.scoreHome, let sa = match.scoreAway, (match.isFinished || match.isLive) {
                        Text("\(sh) - \(sa)")
                            .font(.custom("Tajawal-ExtraBold", size: 34))
                            .foregroundColor(.white)
                    } else if let d = parseDate(match.kickoff) {
                        Text(timeFormatter.string(from: d))
                            .font(.custom("Tajawal-ExtraBold", size: 28))
                            .foregroundColor(.white)
                        Text(dayFormatter.string(from: d))
                            .font(.custom("Tajawal-Medium", size: 12))
                            .foregroundColor(Palette.dim)
                    }
                    if match.isLive {
                        HStack(spacing: 4) {
                            LiveDot()
                            Text(match.statusText)
                                .font(.custom("Tajawal-Bold", size: 11))
                                .foregroundColor(Palette.red)
                        }
                    } else if match.isFinished {
                        PillBadge(text: "انتهت", color: Palette.faint)
                    } else if !match.isFinished {
                        PillBadge(text: "لم تبدأ", color: Palette.gold)
                    }
                }
                .frame(width: 96)

                VStack(spacing: 8) {
                    TeamBadge(letters: match.awayLetters, color: match.awayColorValue, size: 68)
                    Text(match.awayName ?? "")
                        .font(.custom("Tajawal-Bold", size: 14))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [match.homeColorValue.opacity(0.18), match.awayColorValue.opacity(0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private func infoRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Palette.accent2)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Palette.accent2.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.custom("Tajawal-Medium", size: 11))
                    .foregroundColor(Palette.faint)
                Text(value)
                    .font(.custom("Tajawal-Bold", size: 13))
                    .foregroundColor(.white)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .glass(14)
        .padding(.horizontal, 16)
    }

    private var eventsBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "أحداث المباراة", subtitle: "\(match.eventList.count) حدث")
            ForEach(Array(match.eventList.enumerated()), id: \.offset) { _, e in
                HStack(spacing: 10) {
                    Text(e.minute.map { "\($0)'" } ?? "")
                        .font(.custom("Tajawal-Bold", size: 12))
                        .foregroundColor(Palette.gold)
                        .frame(width: 34, alignment: .leading)
                    Image(systemName: eventIcon(e.type))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(eventColor(e.type))
                    Text(e.player ?? "")
                        .font(.custom("Tajawal-Bold", size: 13))
                        .foregroundColor(.white)
                    Spacer(minLength: 0)
                    Text(e.side == "home" ? (match.homeShort ?? match.homeName ?? "") : (match.awayShort ?? match.awayName ?? ""))
                        .font(.custom("Tajawal-Medium", size: 11))
                        .foregroundColor(Palette.dim)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glass(14)
                .padding(.horizontal, 16)
            }
        }
    }

    private func eventIcon(_ type: String?) -> String {
        switch type {
        case "goal": return "soccerball"
        case "yellow": return "rectangle.fill"
        case "red": return "rectangle.fill"
        default: return "circle.fill"
        }
    }

    private func eventColor(_ type: String?) -> Color {
        switch type {
        case "goal": return Palette.green
        case "yellow": return Palette.gold
        case "red": return Palette.red
        default: return Palette.dim
        }
    }
}
