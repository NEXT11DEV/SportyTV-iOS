import Foundation
import SwiftUI
import Combine

// MARK: - Favorite model (light snapshot of CatalogItem, persisted locally)

struct FavoriteItem: Codable, Identifiable, Hashable {
    let key: String
    let sourceRaw: String
    let rawID: String
    let title: String
    let year: Int?
    let rating: Double?
    let poster: String?
    let backdrop: String?
    let overview: String?
    let isSeries: Bool
    let genres: [String]
    let addedAt: Double

    var id: String { key }

    var source: MediaSource {
        MediaSource(rawValue: sourceRaw) ?? .cinemaBox
    }

    var catalogItem: CatalogItem {
        CatalogItem(
            key: key,
            source: source,
            rawID: rawID,
            title: title,
            year: year,
            rating: rating,
            poster: poster,
            backdrop: backdrop,
            overview: overview,
            isSeries: isSeries,
            genres: genres
        )
    }

    init(item: CatalogItem) {
        self.key = item.key
        self.sourceRaw = item.source.rawValue
        self.rawID = item.rawID
        self.title = item.title
        self.year = item.year
        self.rating = item.rating
        self.poster = item.poster
        self.backdrop = item.backdrop
        self.overview = item.overview
        self.isSeries = item.isSeries
        self.genres = item.genres
        self.addedAt = Date().timeIntervalSince1970
    }
}

// MARK: - Watch history / continue watching

struct WatchProgress: Codable, Identifiable, Hashable {
    let key: String
    let sourceRaw: String
    let rawID: String
    let title: String
    let poster: String?
    let backdrop: String?
    let isSeries: Bool
    let episodeNumber: Int?
    let episodeTitle: String?
    var updatedAt: Double

    var id: String { key }

    var source: MediaSource {
        MediaSource(rawValue: sourceRaw) ?? .cinemaBox
    }

    var catalogItem: CatalogItem {
        CatalogItem(
            key: key,
            source: source,
            rawID: rawID,
            title: title,
            year: nil,
            rating: nil,
            poster: poster,
            backdrop: backdrop,
            overview: nil,
            isSeries: isSeries,
            genres: []
        )
    }

    var episodeLine: String {
        if isSeries {
            if let n = episodeNumber {
                return "الحلقة \(n)"
            }
            return "مسلسل"
        }
        return "فلم"
    }

    init(item: CatalogItem, episode: MediaEpisode?) {
        self.key = item.key
        self.sourceRaw = item.source.rawValue
        self.rawID = item.rawID
        self.title = item.title
        self.poster = item.poster
        self.backdrop = item.backdrop
        self.isSeries = item.isSeries
        self.episodeNumber = episode?.number
        self.episodeTitle = episode?.title
        self.updatedAt = Date().timeIntervalSince1970
    }
}

// MARK: - Store

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var favorites: [FavoriteItem] = []
    @Published private(set) var progress: [WatchProgress] = []

    private let defaults = UserDefaults.standard
    private let favKey = "sptv_favorites_v1"
    private let progressKey = "sptv_progress_v1"
    private let maxProgress = 40

    init() {
        load()
    }

    // MARK: Favorites

    func isFavorite(_ item: CatalogItem) -> Bool {
        favorites.contains { $0.key == item.key }
    }

    func toggleFavorite(_ item: CatalogItem) {
        if let idx = favorites.firstIndex(where: { $0.key == item.key }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(FavoriteItem(item: item), at: 0)
        }
        saveFavorites()
    }

    func removeFavorite(_ item: CatalogItem) {
        favorites.removeAll { $0.key == item.key }
        saveFavorites()
    }

    func clearFavorites() {
        favorites = []
        saveFavorites()
    }

    // MARK: Watch history

    func recordWatch(_ item: CatalogItem, episode: MediaEpisode?) {
        progress.removeAll { $0.key == item.key }
        progress.insert(WatchProgress(item: item, episode: episode), at: 0)
        if progress.count > maxProgress {
            progress = Array(progress.prefix(maxProgress))
        }
        saveProgress()
    }

    func removeProgress(_ item: CatalogItem) {
        progress.removeAll { $0.key == item.key }
        saveProgress()
    }

    func clearProgress() {
        progress = []
        saveProgress()
    }

    /// The next episode to resume for a series, if we know the last watched one.
    func resumeEpisodeNumber(for item: CatalogItem) -> Int? {
        guard let p = progress.first(where: { $0.key == item.key }) else { return nil }
        return p.episodeNumber
    }

    // MARK: Persistence

    private func load() {
        let dec = JSONDecoder()
        if let data = defaults.data(forKey: favKey),
           let list = try? dec.decode([FavoriteItem].self, from: data) {
            favorites = list
        }
        if let data = defaults.data(forKey: progressKey),
           let list = try? dec.decode([WatchProgress].self, from: data) {
            progress = list
        }
    }

    private func saveFavorites() {
        let enc = JSONEncoder()
        if let data = try? enc.encode(favorites) {
            defaults.set(data, forKey: favKey)
        }
    }

    private func saveProgress() {
        let enc = JSONEncoder()
        if let data = try? enc.encode(progress) {
            defaults.set(data, forKey: progressKey)
        }
    }
}

// MARK: - Cards

struct WatchCard: View {
    let progress: WatchProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let p = progress.poster, let u = URL(string: p) {
                        AsyncImage(url: u) { phase in
                            if let img = phase.image {
                                img.resizable().scaledToFill()
                            } else {
                                placeholder
                            }
                        }
                    } else {
                        placeholder
                    }
                }
                .frame(width: 122, height: 180)
                .clipped()

                LinearGradient(colors: [.clear, Color.black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                    .frame(width: 122, height: 70)

                HStack(spacing: 4) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(progress.episodeLine)
                        .font(.custom("Tajawal-ExtraBold", size: 10))
                        .lineLimit(1)
                }
                .foregroundColor(Palette.accent2)
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
            }
            .frame(width: 122, height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
            .overlay(alignment: .topLeading) {
                SourceBadge(source: progress.source, compact: true)
                    .padding(6)
            }

            Text(progress.title)
                .font(.custom("Tajawal-Medium", size: 12))
                .foregroundColor(.white)
                .lineLimit(1)

            Text(timeAgo(progress.updatedAt))
                .font(.custom("Tajawal-Medium", size: 10))
                .foregroundColor(Palette.faint)
                .lineLimit(1)
        }
        .frame(width: 122, alignment: .leading)
    }

    private var placeholder: some View {
        ZStack {
            Color.white.opacity(0.06)
            Image(systemName: progress.isSeries ? "tv" : "film")
                .foregroundColor(Palette.faint)
        }
    }
}

func timeAgo(_ ts: Double) -> String {
    let date = Date(timeIntervalSince1970: ts)
    let f = RelativeDateTimeFormatter()
    f.locale = Locale(identifier: "ar")
    f.unitsStyle = .short
    return f.localizedString(for: date, relativeTo: Date())
}

// MARK: - Library screen (favorites + history)

struct LibraryView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @State private var tab = 0
    @State private var playingDownload: DownloadItem? = nil

    private let grid = [GridItem(.adaptive(minimum: 110), spacing: 12)]

    var body: some View {
        ZStack {
            Palette.bgGrad.ignoresSafeArea()
            VStack(spacing: 12) {
                Picker("", selection: $tab) {
                    Text("مفضلتي").tag(0)
                    Text("آخر ما شفت").tag(1)
                    Text("التحميلات").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 4)

                if tab == 0 {
                    favoritesTab
                } else if tab == 1 {
                    historyTab
                } else {
                    downloadsTab
                }
            }
        }
        .fullScreenCover(item: $playingDownload) { item in
            PlayerScreen(
                title: item.title,
                sources: [downloads.playSource(for: item)],
                episode: nil
            )
        }
        .navigationTitle("مكتبتي")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.bg, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    // MARK: Favorites

    @ViewBuilder
    private var favoritesTab: some View {
        if library.favorites.isEmpty {
            emptyState(
                icon: "heart",
                title: "ما عندك مفضلة بعد",
                text: "افتح أي فلم أو مسلسل ودوس على القلب ❤️ ليضاف هنا."
            )
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("\(library.favorites.count) عمل")
                            .font(.custom("Tajawal-Medium", size: 12))
                            .foregroundColor(Palette.dim)
                        Spacer()
                        Button {
                            library.clearFavorites()
                        } label: {
                            Text("مسح الكل")
                                .font(.custom("Tajawal-Bold", size: 12))
                                .foregroundColor(Palette.red)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)

                    LazyVGrid(columns: grid, spacing: 16) {
                        ForEach(library.favorites) { fav in
                            NavigationLink {
                                DetailView(item: fav.catalogItem)
                            } label: {
                                PosterCard(item: fav.catalogItem)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    library.removeFavorite(fav.catalogItem)
                                } label: {
                                    Label("إزالة من المفضلة", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 110)
            }
        }
    }

    // MARK: History

    @ViewBuilder
    private var historyTab: some View {
        if library.progress.isEmpty {
            emptyState(
                icon: "clock",
                title: "ما في سجل مشاهدة",
                text: "أي عمل تشغله يظهر هنا حتى تكمل عليه بسرعة."
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    HStack {
                        Text("\(library.progress.count) عمل")
                            .font(.custom("Tajawal-Medium", size: 12))
                            .foregroundColor(Palette.dim)
                        Spacer()
                        Button {
                            library.clearProgress()
                        } label: {
                            Text("مسح السجل")
                                .font(.custom("Tajawal-Bold", size: 12))
                                .foregroundColor(Palette.red)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)

                    ForEach(library.progress) { p in
                        HStack(spacing: 12) {
                            NavigationLink {
                                DetailView(item: p.catalogItem)
                            } label: {
                                HStack(spacing: 12) {
                                    Group {
                                        if let s = p.poster, let u = URL(string: s) {
                                            AsyncImage(url: u) { phase in
                                                if let img = phase.image {
                                                    img.resizable().scaledToFill()
                                                } else {
                                                    Color.white.opacity(0.07)
                                                }
                                            }
                                        } else {
                                            Color.white.opacity(0.07)
                                        }
                                    }
                                    .frame(width: 64, height: 92)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(p.title)
                                            .font(.custom("Tajawal-Bold", size: 14))
                                            .foregroundColor(.white)
                                            .lineLimit(2)
                                        Text(p.episodeLine)
                                            .font(.custom("Tajawal-Medium", size: 12))
                                            .foregroundColor(Palette.accent2)
                                        Text(timeAgo(p.updatedAt))
                                            .font(.custom("Tajawal-Medium", size: 11))
                                            .foregroundColor(Palette.faint)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            .buttonStyle(.plain)

                            Button {
                                library.removeProgress(p.catalogItem)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(Palette.faint)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .glass(16)
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 110)
            }
        }
    }

    // MARK: Downloads

    @ViewBuilder
    private var downloadsTab: some View {
        if downloads.items.isEmpty {
            emptyState(
                icon: "arrow.down.circle",
                title: "ما عندك تنزيلات",
                text: "من أي فلم أو حلقة دوس «تنزيل» واختر الجودة — تنزل وتشتغل بدون إنترنت."
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(downloads.items) { item in
                        HStack(spacing: 12) {
                            if item.isDone {
                                Button {
                                    playingDownload = item
                                } label: {
                                    HStack(spacing: 12) {
                                        downloadThumb(item, done: true)
                                        downloadInfo(item)
                                        Spacer(minLength: 0)
                                        Image(systemName: "play.circle.fill")
                                            .font(.system(size: 22))
                                            .foregroundColor(Palette.accent2)
                                    }
                                }
                                .buttonStyle(.plain)
                            } else {
                                downloadThumb(item, done: false)
                                downloadInfo(item)
                                Spacer(minLength: 0)
                                if item.state == "downloading" {
                                    Button {
                                        downloads.cancel(item)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.white)
                                            .frame(width: 32, height: 32)
                                            .background(Circle().fill(Color.white.opacity(0.08)))
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Button {
                                        downloads.retry(item)
                                    } label: {
                                        Image(systemName: "arrow.clockwise")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.black)
                                            .frame(width: 32, height: 32)
                                            .background(Circle().fill(Palette.gold))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            if item.isDone {
                                Button {
                                    downloads.remove(item)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 12))
                                        .foregroundColor(Palette.faint)
                                        .frame(width: 32, height: 32)
                                        .background(Circle().fill(Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                        .glass(16)
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 110)
            }
        }
    }

    private func downloadThumb(_ item: DownloadItem, done: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(item.source.color.opacity(0.22))
            Image(systemName: done ? "film.fill" : "arrow.down")
                .font(.system(size: 18))
                .foregroundColor(done ? .white : Palette.accent2)
        }
        .frame(width: 52, height: 68)
    }

    private func downloadInfo(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title)
                .font(.custom("Tajawal-Bold", size: 13))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if item.state == "downloading" {
                ProgressView(value: downloads.progress[item.id] ?? 0)
                    .tint(Palette.accent2)
                    .frame(width: 140)
            } else if item.state == "done" {
                Text("جاهز • \(item.quality)")
                    .font(.custom("Tajawal-Bold", size: 11))
                    .foregroundColor(Palette.green)
            } else {
                Text("فشل — جرّب مرة ثانية")
                    .font(.custom("Tajawal-Medium", size: 11))
                    .foregroundColor(Palette.red)
            }
        }
    }

    private func emptyState(icon: String, title: String, text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundColor(Palette.faint)
            Text(title)
                .font(.custom("Tajawal-Bold", size: 16))
                .foregroundColor(.white)
            Text(text)
                .font(.custom("Tajawal-Regular", size: 12))
                .foregroundColor(Palette.dim)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
