import SwiftUI

struct PlayTarget: Identifiable {
    let id = UUID()
    let title: String
    let sources: [PlaySource]
    let episode: MediaEpisode?
}

struct DownloadTarget: Identifiable {
    let id = UUID()
    let title: String
    let sources: [PlaySource]
}

struct DetailView: View {
    @EnvironmentObject var catalog: CatalogService
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var store: AppStore
    let item: CatalogItem

    @State private var extras: TitleExtras? = nil
    @State private var loadingExtras = false

    @State private var downloadTarget: DownloadTarget? = nil

    @State private var episodes: [MediaEpisode] = []
    @State private var loadingEpisodes = false
    @State private var loadingPlay = false
    @State private var playNote = ""
    @State private var playing: PlayTarget? = nil
    @State private var qualities: [String] = []
    @State private var alternatives: [CatalogItem] = []
    @State private var loadingAlts = false

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    hero
                    infoBlock
                    actionBlock
                    if !playNote.isEmpty {
                        Text(playNote)
                            .font(.custom("Tajawal-Regular", size: 12))
                            .foregroundColor(Palette.dim)
                            .padding(.horizontal, 16)
                    }
                    creditsBlock
                    if item.isSeries {
                        episodesBlock
                    }
                    if item.source == .vodu {
                        alternativesBlock
                    }
                }
                .padding(.bottom, 60)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.bg, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task {
            await prepare()
        }
        .fullScreenCover(item: $playing) { target in
            PlayerScreen(title: target.title, sources: target.sources, episode: target.episode)
        }
        .sheet(item: $downloadTarget) { t in
            DownloadSheet(title: t.title, sources: t.sources)
                .environmentObject(downloads)
        }
    }

    // MARK: - Hero

    private var hero: some View {
        ZStack(alignment: .bottom) {
            XTVImage(urlString: item.backdrop ?? item.poster, title: item.title, isSeries: item.isSeries)
                .frame(height: 300)
            .frame(maxWidth: .infinity)
            .clipped()

            LinearGradient(
                colors: [.clear, Palette.bg.opacity(0.7), Palette.bg],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 300)

            HStack(alignment: .bottom, spacing: 14) {
                XTVImage(urlString: item.poster, title: item.title, isSeries: item.isSeries, corner: 16)
                    .frame(width: 108, height: 160)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.5), radius: 12, y: 6)

                VStack(alignment: .leading, spacing: 7) {
                    SourceBadge(source: item.source)
                    Text(item.title)
                        .font(.custom("Tajawal-ExtraBold", size: 21))
                        .foregroundColor(.white)
                        .lineLimit(2)
                    HStack(spacing: 8) {
                        if let y = item.year, y > 0 {
                            Text(String(y)).font(.custom("Tajawal-Medium", size: 12)).foregroundColor(Palette.dim)
                        }
                        if let r = item.ratingText {
                            HStack(spacing: 3) {
                                Image(systemName: "star.fill").font(.system(size: 10))
                                Text(r).font(.custom("Tajawal-Bold", size: 12))
                            }
                            .foregroundColor(Palette.gold)
                        }
                        Text(item.isSeries ? "مسلسل" : "فلم")
                            .font(.custom("Tajawal-Medium", size: 12))
                            .foregroundColor(Palette.dim)
                    }
                    if !qualities.isEmpty {
                        HStack(spacing: 5) {
                            ForEach(qualities, id: \.self) { q in
                                QualityChip(text: q)
                            }
                        }
                    }
                }
                .padding(.bottom, 6)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .frame(height: 330)
    }

    private var placeholder: some View {
        ZStack {
            Color.white.opacity(0.06)
            Image(systemName: item.isSeries ? "tv" : "film")
                .foregroundColor(Palette.faint)
        }
    }

    // MARK: - Info

    private var allGenres: [String] {
        if let g = extras?.genres, !g.isEmpty { return g }
        return item.genres
    }

    private var overviewText: String {
        if let o = extras?.overview, !o.isEmpty { return o }
        return item.overview ?? ""
    }

    private var infoBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            // التقييم (IMDb) + المدة + البلد
            HStack(spacing: 8) {
                if let ex = extras, let r = ex.rating, r > 0 {
                    IMDbBadge(rating: r, votes: ex.votes)
                } else if let r = item.ratingText {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill").font(.system(size: 9))
                        Text(r).font(.custom("Tajawal-Bold", size: 12))
                    }
                    .foregroundColor(Palette.gold)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.06)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
                }
                if let rt = extras?.runtime, rt > 0 {
                    metaChip(runtimeLine(rt))
                }
                if let c = extras?.countries.first, !c.isEmpty {
                    metaChip(c)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)

            if let tag = extras?.tagline, !tag.isEmpty {
                Text(tag)
                    .font(.custom("Tajawal-Medium", size: 12))
                    .foregroundColor(Palette.accent2)
                    .padding(.horizontal, 16)
            }

            if !allGenres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(allGenres, id: \.self) { g in
                            Text(g)
                                .font(.custom("Tajawal-Medium", size: 11))
                                .foregroundColor(.white.opacity(0.88))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.white.opacity(0.06)))
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            if !overviewText.isEmpty {
                Text(overviewText)
                    .font(.custom("Tajawal-Regular", size: 13))
                    .foregroundColor(Palette.dim)
                    .lineSpacing(4)
                    .padding(.horizontal, 16)
            }

            Text(item.source.note)
                .font(.custom("Tajawal-Medium", size: 11))
                .foregroundColor(Palette.faint)
                .padding(.horizontal, 16)
        }
    }

    private func runtimeLine(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 { return "\(h) س \(m) د" }
        return "\(m) د"
    }

    private func metaChip(_ text: String) -> some View {
        Text(text)
            .font(.custom("Tajawal-Medium", size: 11))
            .foregroundColor(Palette.dim)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.05)))
            .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    // MARK: - طاقم العمل (يقود لأعمالهم الثانية داخل التطبيق)

    @ViewBuilder
    private var creditsBlock: some View {
        if let ex = extras {
            if !ex.cast.isEmpty && (store.remote.showCast ?? true) {
                CastRail(cast: ex.cast)
            }
            if !ex.directors.isEmpty {
                CrewLine(title: "الإخراج", people: ex.directors)
            }
            if !ex.writers.isEmpty {
                CrewLine(title: "التأليف", people: ex.writers)
            }
        } else if loadingExtras {
            HStack(spacing: 8) {
                Spacer()
                LoadingLine(text: "جارٍ جلب طاقم العمل والتقييم…")
                Spacer()
            }
            .padding(.vertical, 6)
        }
    }

    // MARK: - Actions

    private var actionBlock: some View {
        HStack(spacing: 10) {
            if !item.isSeries {
                Button {
                    Task { await playMovie() }
                } label: {
                    HStack(spacing: 8) {
                        if loadingPlay {
                            ProgressView().tint(.black)
                        } else {
                            Image(systemName: "play.fill")
                        }
                        Text(loadingPlay ? "جارٍ التحضير…" : "شاهد الآن")
                            .font(.custom("Tajawal-ExtraBold", size: 15))
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Palette.brand)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .disabled(loadingPlay)
            }

            if !item.isSeries {
                Button {
                    Task { await prepareMovieDownload() }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 16))
                        Text("تنزيل")
                            .font(.custom("Tajawal-Bold", size: 10))
                            .lineLimit(1)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: CGFloat(78))
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.white.opacity(0.10), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    library.toggleFavorite(item)
                }
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: library.isFavorite(item) ? "heart.fill" : "heart")
                        .font(.system(size: 16, weight: .bold))
                    Text(library.isFavorite(item) ? "بمفضلتي" : "مفضلة")
                        .font(.custom("Tajawal-Bold", size: 10))
                        .lineLimit(1)
                }
                .foregroundColor(library.isFavorite(item) ? Palette.red : .white)
                .frame(maxWidth: item.isSeries ? CGFloat.infinity : CGFloat(84))
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(
                            library.isFavorite(item) ? Palette.red.opacity(0.6) : Color.white.opacity(0.10),
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Episodes

    private var episodesBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "الحلقات", subtitle: episodes.isEmpty ? nil : "\(episodes.count) حلقة")
            if loadingEpisodes {
                HStack(spacing: 10) {
                    ProgressView().tint(Palette.accent2)
                    Text("جارٍ جلب الحلقات…")
                        .font(.custom("Tajawal-Regular", size: 12))
                        .foregroundColor(Palette.dim)
                }
                .padding(.horizontal, 16)
            } else if episodes.isEmpty {
                Text(item.source == .vodu ? "ما فيه حلقات متاحة لهذا العمل حالياً — جرّب تشغيله من تحت." : "ما فيه حلقات متاحة حالياً لهذا العمل.")
                    .font(.custom("Tajawal-Regular", size: 12))
                    .foregroundColor(Palette.dim)
                    .padding(.horizontal, 16)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(episodes) { ep in
                        HStack(spacing: 6) {
                        Button {
                            Task { await playEpisode(ep) }
                        } label: {
                            HStack(spacing: 12) {
                                Group {
                                    if let img = ep.image, let u = URL(string: img) {
                                        AsyncImage(url: u) { phase in
                                            if let i = phase.image {
                                                i.resizable().scaledToFill()
                                            } else {
                                                Color.white.opacity(0.07)
                                            }
                                        }
                                    } else {
                                        Color.white.opacity(0.07)
                                    }
                                }
                                .frame(width: 96, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(ep.title)
                                        .font(.custom("Tajawal-Bold", size: 13))
                                        .foregroundColor(.white)
                                        .lineLimit(2)
                                    HStack(spacing: 6) {
                                        Text("حلقة \(ep.number)")
                                            .font(.custom("Tajawal-Medium", size: 11))
                                            .foregroundColor(Palette.faint)
                                        if let d = ep.duration, d > 0 {
                                            Text(durationText(d))
                                                .font(.custom("Tajawal-Medium", size: 11))
                                                .foregroundColor(Palette.faint)
                                        }
                                    }
                                    if !ep.qualities.isEmpty {
                                        Text(ep.qualities.joined(separator: " • "))
                                            .font(.custom("Tajawal-ExtraBold", size: 10))
                                            .foregroundColor(Palette.gold)
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(Palette.accent2)
                            }
                            .padding(10)
                            .glass(14)
                        }
                        .buttonStyle(.plain)

                        Button {
                            Task { await prepareEpisodeDownload(ep) }
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: "arrow.down.circle")
                                    .font(.system(size: 20))
                                Text("تنزيل")
                                    .font(.custom("Tajawal-Bold", size: 9))
                            }
                            .foregroundColor(Palette.accent2)
                            .padding(.vertical, 12)
                            .padding(.horizontal, 8)
                            .glass(14)
                        }
                        .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
        }
    }

    private func durationText(_ s: Double) -> String {
        let total = Int(s)
        let h = total / 3600
        let m = (total % 3600) / 60
        if h > 0 { return "\(h) س \(m) د" }
        return "\(m) د"
    }

    // MARK: - Vodu alternatives

    private var alternativesBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: "شغّله بطريقة ثانية",
                subtitle: "ندوّر نفس العمل بمصادر ثانية تشتغل"
            )
            if loadingAlts {
                ProgressView().tint(Palette.accent2).padding(.horizontal, 16)
            } else if alternatives.isEmpty {
                Button {
                    Task { await loadAlternatives() }
                } label: {
                    Text("دوّر عليه")
                        .font(.custom("Tajawal-Bold", size: 13))
                        .foregroundColor(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Palette.brand)
                        .clipShape(Capsule())
                }
                .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(alternatives) { alt in
                            NavigationLink {
                                DetailView(item: alt)
                            } label: {
                                PosterCard(item: alt)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    // MARK: - Loading

    private func prepare() async {
        if item.isSeries {
            loadingEpisodes = true
            episodes = await catalog.episodes(for: item)
            loadingEpisodes = false
        } else {
            // Pre-fetch qualities for the movie so the chips show up
            let eps = await catalog.episodes(for: item)
            episodes = eps
            let srcs = await catalog.sources(for: item, episode: eps.first)
            qualities = orderedQualityLabels(srcs)
        }
        Task { await loadExtras() }
    }

    private func loadExtras() async {
        guard (store.remote.showRatings ?? true) else { return }
        loadingExtras = true
        let ex = await ExtrasService.shared.extras(for: item)
        if let ex = ex {
            extras = ex
        }
        loadingExtras = false
    }

    private func orderedQualityLabels(_ srcs: [PlaySource]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for s in srcs.sorted(by: { $0.rank > $1.rank }) {
            if seen.insert(s.label).inserted {
                out.append(s.label)
            }
        }
        return Array(out.prefix(4))
    }

    private func playMovie() async {
        loadingPlay = true
        playNote = ""
        var eps = episodes
        if eps.isEmpty {
            eps = await catalog.episodes(for: item)
        }
        // نجرّب رابط التشغيل أولاً حتى لو المصدر ما عطى حلقات (مسماري يعطي روابط ويب مباشرة للفيلم)
        var srcs = await catalog.sources(for: item, episode: eps.first)

        if srcs.isEmpty {
            // ما في رابط — التطبيق يفحص الشبكة لحاله ويدوّر نسخة تشتغل عند أي مزوّد متاح
            if let found = await catalog.autoFindPlayable(title: item.title) {
                loadingPlay = false
                qualities = orderedQualityLabels(found.sources)
                library.recordWatch(item, episode: eps.first)
                playing = PlayTarget(title: item.title, sources: found.sources, episode: nil)
                return
            }
            loadingPlay = false
            playNote = "ما لقينا رابط تشغيل لهذا العمل — جرّب تدوّر عليه باسم ثاني."
            return
        }
        loadingPlay = false
        qualities = orderedQualityLabels(srcs)
        library.recordWatch(item, episode: eps.first)
        playing = PlayTarget(title: item.title, sources: srcs, episode: eps.first)
    }

    private func playEpisode(_ ep: MediaEpisode) async {
        playNote = ""
        var srcs = await catalog.sources(for: item, episode: ep)
        if srcs.isEmpty {
            // فحص تلقائي: يدوّر الحلقة عند مزوّد ثاني شغّال
            if let found = await catalog.autoFindPlayable(title: item.title) {
                srcs = await catalog.sources(for: found.item, episode: ep)
                if srcs.isEmpty {
                    let altEps = await catalog.episodes(for: found.item)
                    if let match = altEps.first(where: { $0.number == ep.number }) ?? altEps.first {
                        srcs = await catalog.sources(for: found.item, episode: match)
                    }
                }
            }
            if srcs.isEmpty {
                playNote = "ما قدرنا نجيب رابط لهذه الحلقة."
                return
            }
        }
        library.recordWatch(item, episode: ep)
        playing = PlayTarget(title: "\(item.title) — \(ep.title)", sources: srcs, episode: ep)
    }

    private func prepareMovieDownload() async {
        playNote = ""
        var eps = episodes
        if eps.isEmpty {
            eps = await catalog.episodes(for: item)
        }
        let srcs = await catalog.sources(for: item, episode: eps.first)
        let downloadable = srcs.filter { ($0.url ?? "").isEmpty == false }
        if downloadable.isEmpty {
            playNote = "ما فيه رابط تنزيل متاح لهذا العمل."
            return
        }
        downloadTarget = DownloadTarget(title: item.title, sources: downloadable)
    }

    private func prepareEpisodeDownload(_ ep: MediaEpisode) async {
        playNote = ""
        let srcs = await catalog.sources(for: item, episode: ep)
        let downloadable = srcs.filter { ($0.url ?? "").isEmpty == false }
        if downloadable.isEmpty {
            playNote = "ما فيه رابط تنزيل لهذه الحلقة."
            return
        }
        downloadTarget = DownloadTarget(title: "\(item.title) — \(ep.title)", sources: downloadable)
    }

    private func loadAlternatives() async {
        loadingAlts = true
        alternatives = await catalog.findElsewhere(title: item.title)
        loadingAlts = false
    }
}
