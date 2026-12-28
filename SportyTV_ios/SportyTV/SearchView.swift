import SwiftUI

enum SearchScope: String, CaseIterable, Identifiable {
    case all = "الكل"
    case media = "أفلام ومسلسلات"
    case matches = "المباريات"
    case channels = "القنوات"
    var id: String { rawValue }
}

struct SearchView: View {
    @EnvironmentObject var catalog: CatalogService
    @EnvironmentObject var store: AppStore

    @State private var query = ""
    @State private var results: [CatalogItem] = []
    @State private var searching = false
    @State private var searched = false
    @State private var scope: SearchScope = .all
    @State private var searchTask: Task<Void, Never>? = nil

    private var q: String { query.trimmingCharacters(in: .whitespaces) }

    private var filtered: [CatalogItem] { results }

    private var channelHits: [Channel] {
        guard !q.isEmpty else { return [] }
        let needle = XTVText.normalize(q)
        return Array(store.channels.filter {
            $0.name.localizedCaseInsensitiveContains(q) || XTVText.matches($0.name, needle)
        }.prefix(16))
    }

    private var matchHits: [MatchItem] {
        guard !q.isEmpty else { return [] }
        let needle = XTVText.normalize(q)
        return Array(store.matches.filter {
            XTVText.matches($0.homeName ?? "", needle)
                || XTVText.matches($0.awayName ?? "", needle)
                || XTVText.matches($0.leagueName ?? "", needle)
        }.sorted { a, b in
            let ra = a.isLive ? 0 : (a.isFinished ? 2 : 1)
            let rb = b.isLive ? 0 : (b.isFinished ? 2 : 1)
            return ra < rb
        }.prefix(20))
    }

    private var titleHits: [MediaTitle] {
        guard !q.isEmpty else { return [] }
        let needle = XTVText.normalize(q)
        return Array(store.titles.filter {
            XTVText.matches($0.titleAr ?? "", needle) || XTVText.matches($0.titleEn ?? "", needle)
        }.prefix(12))
    }

    private var visibleCount: Int {
        switch scope {
        case .all: return filtered.count + channelHits.count + matchHits.count + titleHits.count
        case .media: return filtered.count + titleHits.count
        case .matches: return matchHits.count
        case .channels: return channelHits.count
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.bgGrad.ignoresSafeArea()
                VStack(spacing: 10) {
                    header
                    searchBar
                    scopeRow
                    content
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        HStack {
            Text("البحث")
                .font(.custom("Tajawal-ExtraBold", size: 24))
                .foregroundColor(.white)
            Spacer()
            if !q.isEmpty && !searching {
                Text("\(visibleCount) نتيجة")
                    .font(.custom("Tajawal-Medium", size: 12))
                    .foregroundColor(Palette.dim)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Palette.faint)
            TextField("دوّر على فلم، مسلسل، مباراة، قناة…", text: $query)
                .font(.custom("Tajawal-Medium", size: 15))
                .foregroundColor(.white)
                .submitLabel(.search)
                .onSubmit {
                    searchTask?.cancel()
                    Task { await runSearch(q) }
                }
            if !query.isEmpty {
                Button {
                    query = ""
                    results = []
                    searched = false
                    searching = false
                    searchTask?.cancel()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Palette.faint)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
        .padding(.horizontal, 16)
        .onChange(of: query) { newValue in
            scheduleSearch(newValue)
        }
    }

    private var scopeRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchScope.allCases) { sc in
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { scope = sc }
                    } label: {
                        let count = scopeCount(sc)
                        HStack(spacing: 5) {
                            Text(sc.rawValue)
                                .font(.custom("Tajawal-Bold", size: 12))
                            if !q.isEmpty && count > 0 {
                                Text("\(count)")
                                    .font(.custom("Tajawal-Bold", size: 10))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(scope == sc ? Color.black.opacity(0.22) : Color.white.opacity(0.12)))
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(scope == sc ? Palette.accent : Color.white.opacity(0.07)))
                        .foregroundColor(scope == sc ? Palette.ink : .white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func scopeCount(_ sc: SearchScope) -> Int {
        switch sc {
        case .all: return filtered.count + channelHits.count + matchHits.count + titleHits.count
        case .media: return filtered.count + titleHits.count
        case .matches: return matchHits.count
        case .channels: return channelHits.count
        }
    }

    @ViewBuilder
    private var content: some View {
        if q.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "sparkle.magnifyingglass")
                    .font(.system(size: 44))
                    .foregroundColor(Palette.faint)
                Text("اكتب أي شي ودوّر")
                    .font(.custom("Tajawal-Bold", size: 16))
                    .foregroundColor(.white)
                Text("أفلام • مسلسلات • مباريات • قنوات — بحث فوري بكل المحتوى")
                    .font(.custom("Tajawal-Regular", size: 12))
                    .foregroundColor(Palette.dim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if searching && visibleCount == 0 && scope != .matches && scope != .channels {
            VStack(spacing: 12) {
                ProgressView().tint(Palette.accent2)
                Text("جارٍ البحث بكل المحتوى…")
                    .font(.custom("Tajawal-Medium", size: 13))
                    .foregroundColor(Palette.dim)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !searched && visibleCount == 0 {
            VStack(spacing: 10) {
                ProgressView().tint(Palette.accent2)
                Text("جارٍ البحث…")
                    .font(.custom("Tajawal-Medium", size: 13))
                    .foregroundColor(Palette.dim)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if visibleCount == 0 && !searching && searched {
            VStack(spacing: 10) {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 42))
                    .foregroundColor(Palette.faint)
                Text("ما لقينا نتيجة لـ «\(q)»")
                    .font(.custom("Tajawal-Bold", size: 15))
                    .foregroundColor(.white)
                Text("جرّب كلمة ثانية، أو الاسم بالانجليزي، أو بدّل القسم")
                    .font(.custom("Tajawal-Regular", size: 12))
                    .foregroundColor(Palette.dim)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if (scope == .all || scope == .matches) && !matchHits.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "المباريات", subtitle: "\(matchHits.count) نتيجة")
                            ForEach(matchHits) { m in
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

                    if (scope == .all || scope == .channels) && !channelHits.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "القنوات", subtitle: "\(channelHits.count) نتيجة")
                            ForEach(channelHits) { c in
                                NavigationLink {
                                    ChannelPlayerView(channel: c)
                                } label: {
                                    ChannelRow(channel: c)
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 16)
                            }
                        }
                    }

                    if (scope == .all || scope == .media) && !filtered.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: "أفلام ومسلسلات", subtitle: "\(filtered.count) نتيجة")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 16) {
                                ForEach(filtered) { item in
                                    NavigationLink {
                                        DetailView(item: item)
                                    } label: {
                                        PosterCard(item: item)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    if (scope == .all || scope == .media) && !titleHits.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "مكتبة الأفلام والمسلسلات", subtitle: "\(titleHits.count) نتيجة")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 12)], spacing: 14) {
                                ForEach(titleHits) { t in
                                    NavigationLink {
                                        TitleDetailView(title: t)
                                    } label: {
                                        TitleCardView(title: t)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    if searching && (scope == .all || scope == .media) {
                        HStack(spacing: 8) {
                            ProgressView().tint(Palette.accent2)
                            Text("يدوّر بعد بباقي المصادر…")
                                .font(.custom("Tajawal-Medium", size: 12))
                                .foregroundColor(Palette.dim)
                        }
                        .padding(.horizontal, 16)
                    }

                }
                .padding(.top, 4)
                .padding(.bottom, 110)
            }
        }
    }

    private func scheduleSearch(_ text: String) {
        searchTask?.cancel()
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty {
            results = []
            searched = false
            searching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            await runSearch(t)
        }
    }

    private func runSearch(_ text: String) async {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        searching = true
        searched = true
        await catalog.searchStreaming(t) { partial in
            if self.q == t { results = partial }
        }
        searching = false
    }
}
