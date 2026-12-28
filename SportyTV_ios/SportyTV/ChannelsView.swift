import SwiftUI
import UIKit

struct ChannelGroup: Identifiable {
    let name: String
    let items: [Channel]
    var id: String { name }
}

extension Channel {
    var tint: Color { Color(hex: color) ?? Palette.accent2 }
    var badgeName: String { "ch_\(chanId)" }
    var isLive: Bool { status == "live" }

    var isSports: Bool {
        let g = (groupName ?? "")
        let n = name
        return g.contains("beIN") || g.contains("رياضة") || g.contains("Sport")
            || n.contains("beIN") || n.contains("Sport")
    }
}

// MARK: - Logo

struct ChannelLogo: View {
    let channel: Channel
    var size: CGFloat = 54

    private var resolvedLogo: UIImage? {
        let cid = channel.chanId.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates = [
            "ch_\(cid)",
            "ch_\(cid.lowercased())",
            cid,
            cid.lowercased()
        ]
        for name in candidates where !name.isEmpty {
            if let img = UIImage(named: name) { return img }
        }
        return nil
    }

    private var fallbackBlock: some View {
        VStack(spacing: 1) {
            Image(systemName: channel.isSports ? "sportscourt.fill" : "tv.fill")
                .font(.system(size: size * 0.22, weight: .bold))
                .foregroundColor(.white.opacity(0.85))
            Text(monogram)
                .font(.custom("Tajawal-ExtraBold", size: size * 0.24))
                .foregroundColor(.white)
        }
    }

    private var monogram: String {
        let parts = channel.name.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "." })
        let letters = parts.compactMap { $0.first }.map(String.init)
        let s = letters.joined().prefix(3).uppercased()
        return s.isEmpty ? "TV" : String(s)
    }

    private var remoteLogo: String? {
        guard let r = channel.logo?.trimmingCharacters(in: .whitespacesAndNewlines),
              r.hasPrefix("http") else { return nil }
        return r
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [channel.tint.opacity(0.30), Color.white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let img = resolvedLogo {
                Image(uiImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(size * 0.10)
            } else if let urlString = remoteLogo, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().interpolation(.high).scaledToFit().padding(size * 0.10)
                    } else {
                        fallbackBlock
                    }
                }
            } else {
                fallbackBlock
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

// MARK: - Screen

struct ChannelsView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var activeGroup = "الكل"

    private var groupNames: [String] {
        var seen: [String] = []
        for c in store.channels {
            let g = (c.groupName ?? "").isEmpty ? "قنوات" : (c.groupName ?? "")
            if !seen.contains(g) { seen.append(g) }
        }
        return ["الكل"] + seen
    }

    private var filtered: [Channel] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return store.channels.filter { c in
            if activeGroup != "الكل" {
                let g = (c.groupName ?? "").isEmpty ? "قنوات" : (c.groupName ?? "")
                if g != activeGroup { return false }
            }
            if q.isEmpty { return true }
            return c.name.localizedCaseInsensitiveContains(q)
        }
    }

    private var grouped: [ChannelGroup] {
        var order: [String] = []
        var map: [String: [Channel]] = [:]
        for c in filtered {
            let g = (c.groupName ?? "").isEmpty ? "قنوات" : (c.groupName ?? "")
            if map[g] == nil {
                order.append(g)
                map[g] = []
            }
            map[g]?.append(c)
        }
        return order.map { ChannelGroup(name: $0, items: map[$0] ?? []) }
    }

    private var liveCount: Int {
        store.channels.filter { $0.isLive }.count
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.bgGrad.ignoresSafeArea()
                VStack(spacing: 10) {
                    if let ann = store.config?.announcement, !ann.isEmpty {
                        Text(ann)
                            .font(.custom("Tajawal-Medium", size: 12))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(Palette.accent.opacity(0.25))
                    }

                    header
                    searchBar
                    groupChips

                    if store.channels.isEmpty {
                        loadingBlock
                    } else if filtered.isEmpty {
                        emptyBlock
                    } else {
                        list
                    }
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("القنوات")
                    .font(.custom("Tajawal-ExtraBold", size: 24))
                    .foregroundColor(.white)
                HStack(spacing: 6) {
                    Text("\(store.channels.count) قناة")
                        .font(.custom("Tajawal-Medium", size: 11))
                        .foregroundColor(Palette.dim)
                    LiveDot()
                    Text("\(liveCount) مباشر")
                        .font(.custom("Tajawal-Medium", size: 11))
                        .foregroundColor(Palette.red)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Palette.faint)
            TextField("دوّر على قناة…", text: $query)
                .font(.custom("Tajawal-Medium", size: 14))
                .foregroundColor(.white)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Palette.faint)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
        .padding(.horizontal, 16)
    }

    private var groupChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(groupNames, id: \.self) { g in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { activeGroup = g }
                    } label: {
                        TagChip(text: g, selected: activeGroup == g)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
    }

    private var loadingBlock: some View {
        VStack(spacing: 10) {
            ProgressView().tint(Palette.accent2)
            Text("جارٍ تحميل القنوات…")
                .font(.custom("Tajawal-Medium", size: 12))
                .foregroundColor(Palette.dim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyBlock: some View {
        VStack(spacing: 10) {
            Image(systemName: "tv.slash")
                .font(.system(size: 36))
                .foregroundColor(Palette.faint)
            Text("ما لقينا قناة بهذا الاسم")
                .font(.custom("Tajawal-Bold", size: 15))
                .foregroundColor(.white)
            Text("جرّب كلمة ثانية أو بدّل المجموعة")
                .font(.custom("Tajawal-Regular", size: 12))
                .foregroundColor(Palette.dim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(grouped) { g in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Palette.brand)
                                .frame(width: 4, height: 16)
                            Text(g.name)
                                .font(.custom("Tajawal-ExtraBold", size: 15))
                                .foregroundColor(.white)
                            Text("\(g.items.count)")
                                .font(.custom("Tajawal-Bold", size: 10))
                                .foregroundColor(Palette.dim)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.white.opacity(0.08)))
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16)

                        if g.name == "beIN SPORTS" || g.items.first?.isSports == true {
                            LazyVGrid(
                                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                spacing: 10
                            ) {
                                ForEach(g.items) { c in
                                    NavigationLink {
                                        ChannelPlayerView(channel: c)
                                    } label: {
                                        SportsChannelCard(channel: c)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(g.items) { c in
                                    NavigationLink {
                                        ChannelPlayerView(channel: c)
                                    } label: {
                                        ChannelRow(channel: c)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                }
            }
            .padding(.bottom, 110)
            .padding(.top, 4)
        }
    }
}

// MARK: - Cards

struct SportsChannelCard: View {
    let channel: Channel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                ChannelLogo(channel: channel, size: 70)
                Spacer(minLength: 0)
                if channel.isLive {
                    LiveDot()
                }
            }

            Text(channel.name)
                .font(.custom("Tajawal-Bold", size: 13))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            HStack(spacing: 6) {
                if let q = channel.quality, !q.isEmpty {
                    QualityChip(text: q)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Palette.ink)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Palette.accent))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [channel.tint.opacity(0.20), Color.white.opacity(0.035)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.09), lineWidth: 1)
        )
    }
}

struct ChannelRow: View {
    let channel: Channel

    private var subText: String {
        var parts: [String] = []
        if let g = channel.groupName, !g.isEmpty { parts.append(g) }
        if let q = channel.quality, !q.isEmpty { parts.append(q) }
        parts.append(channel.isLive ? "مباشر" : "متوقف")
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            ChannelLogo(channel: channel, size: 58)

            VStack(alignment: .leading, spacing: 3) {
                Text(channel.name)
                    .font(.custom("Tajawal-Bold", size: 14))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(subText)
                    .font(.custom("Tajawal-Medium", size: 11))
                    .foregroundColor(Palette.dim)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if channel.isLive {
                LiveDot()
            }
            Image(systemName: "chevron.left")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Palette.faint)
        }
        .padding(10)
        .glass(16)
    }
}
