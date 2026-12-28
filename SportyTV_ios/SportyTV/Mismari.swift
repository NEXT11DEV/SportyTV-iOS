import Foundation

/// Mismari TV — TMDB proxy with Arabic metadata, playback via embedded web player.
enum MismariAPI {
    static let base = "https://tv.mismari.com/api/"
    static let imgBase = "https://image.tmdb.org/t/p/w500"

    /// مصادر المشاهدة احتياطياً — embedmaster مات (403) فصارت الأولوية للبدائل الشغّالة.
    static var embedBases: [String] = [
        "https://vidsrc.to/embed",
        "https://vidlink.pro",
        "https://www.2embed.cc/embed",
        "https://embedmaster.link/v2hjbhl4mhsbg2fkov"
    ]

    /// توافق مع النسخ القديمة (قيمة واحدة من لوحة المالك).
    static var embedBase: String { embedBases.first ?? "" }

    static func applyEmbedBase(_ url: String?) {
        guard let raw = url?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, raw.hasPrefix("http") else { return }
        applyEmbedBases([raw])
    }

    /// قائمة مصادر المشاهدة من لوحة المالك (أول واحد هو المستخدم، الباقي بدائل).
    static func applyEmbedBases(_ list: [String]?) {
        guard let list = list else { return }
        let cleaned = list
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
            .filter { $0.hasPrefix("http") }
        if !cleaned.isEmpty { embedBases = cleaned }
    }

    private static func buildEmbed(base: String, tmdbID: Int, isSeries: Bool, season: Int, episode: Int) -> String {
        let b = base.lowercased()
        if b.contains("2embed") {
            return isSeries ? "https://www.2embed.cc/embedtv/\(tmdbID)&s=\(season)&e=\(episode)"
                            : "https://www.2embed.cc/embed/\(tmdbID)"
        }
        if b.contains("vidlink") {
            return isSeries ? "\(base)/tv/\(tmdbID)/\(season)/\(episode)" : "\(base)/movie/\(tmdbID)"
        }
        if b.contains("embedmaster") || b.contains("vidsrc") {
            return isSeries ? "\(base)/tv/\(tmdbID)/\(season)/\(episode)" : "\(base)/movie/\(tmdbID)"
        }
        // أي مزود ثاني: نفس نمط movie/{id} و tv/{id}/{s}/{e}
        return isSeries ? "\(base)/tv/\(tmdbID)/\(season)/\(episode)" : "\(base)/movie/\(tmdbID)"
    }
    static let lang = "ar"

    private static let userAgents = [
        "XTVBOX/2.1 (iPhone; iOS 17.0)",
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    ]

    private static func getJSON(_ path: String) async -> Any? {
        for ua in userAgents {
            guard let url = URL(string: base + path) else { return nil }
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("ar,en;q=0.8", forHTTPHeaderField: "Accept-Language")
            req.setValue(ua, forHTTPHeaderField: "User-Agent")
            guard let (data, resp) = try? await URLSession.shared.data(for: req) else { continue }
            if let http = resp as? HTTPURLResponse, http.statusCode >= 400 { continue }
            if data.isEmpty { continue }
            // لو جاء صفحة كلاودفلير (HTML) نجرّب يوزر إيجنت ثاني
            if let obj = try? JSONSerialization.jsonObject(with: data) { return obj }
        }
        return nil
    }

    private static func posterURL(_ p: String?) -> String? {
        guard let p = p, !p.isEmpty else { return nil }
        if p.hasPrefix("http") { return p }
        return imgBase + p
    }

    private static func toItem(_ d: [String: Any], isSeries: Bool) -> CatalogItem? {
        guard let id = d["id"] as? Int else { return nil }
        let title = (d["title"] as? String) ?? (d["name"] as? String) ?? ""
        if title.isEmpty { return nil }
        let date = (d["release_date"] as? String) ?? (d["first_air_date"] as? String) ?? ""
        let year = Int(date.prefix(4))
        let genres = (d["genres"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
        return CatalogItem(
            key: "ms-\(isSeries ? "tv" : "mv")-\(id)",
            source: .mismari,
            rawID: "\(isSeries ? "tv" : "movie")-\(id)",
            title: title,
            year: year,
            rating: d["vote_average"] as? Double,
            poster: posterURL(d["poster_path"] as? String),
            backdrop: posterURL(d["backdrop_path"] as? String),
            overview: d["overview"] as? String,
            isSeries: isSeries,
            genres: genres
        )
    }

    static func homeRaw() async -> [CatalogSection] {
        var out: [CatalogSection] = []

        async let trendingObj = getJSON("trending/all?lang=\(lang)")
        async let moviesObj = getJSON("movies/popular?lang=\(lang)")
        async let nowObj = getJSON("movies/now-playing?lang=\(lang)")
        async let tvObj = getJSON("tv/popular?lang=\(lang)")

        let (t, m, n, tv) = await (trendingObj, moviesObj, nowObj, tvObj)

        if let t = t as? [String: Any], let results = t["results"] as? [[String: Any]] {
            let items = results.compactMap { d -> CatalogItem? in
                let mt = (d["media_type"] as? String) ?? ""
                if mt == "tv" { return toItem(d, isSeries: true) }
                if mt == "movie" { return toItem(d, isSeries: false) }
                return nil
            }
            if !items.isEmpty {
                out.append(CatalogSection(id: "ms-trending", title: "الأكثر رواجاً", items: Array(items.prefix(20))))
            }
        }
        if let m = m as? [String: Any], let results = m["results"] as? [[String: Any]] {
            let items = results.compactMap { toItem($0, isSeries: false) }
            if !items.isEmpty {
                out.append(CatalogSection(id: "ms-movies", title: "أفلام شائعة", items: Array(items.prefix(20))))
            }
        }
        if let n = n as? [String: Any], let results = n["results"] as? [[String: Any]] {
            let items = results.compactMap { toItem($0, isSeries: false) }
            if !items.isEmpty {
                out.append(CatalogSection(id: "ms-now", title: "في السينما الآن", items: Array(items.prefix(20))))
            }
        }
        if let tv = tv as? [String: Any], let results = tv["results"] as? [[String: Any]] {
            let items = results.compactMap { toItem($0, isSeries: true) }
            if !items.isEmpty {
                out.append(CatalogSection(id: "ms-tv", title: "مسلسلات شائعة", items: Array(items.prefix(20))))
            }
        }
        return out
    }

    static func search(_ q: String) async -> [CatalogItem] {
        let enc = XTVText.queryEncoded(q)
        guard let obj = await getJSON("search?q=\(enc)&lang=\(lang)") as? [String: Any] else { return [] }
        let movies = (obj["movies"] as? [[String: Any]])?.compactMap { toItem($0, isSeries: false) } ?? []
        let tv = (obj["tvShows"] as? [[String: Any]])?.compactMap { toItem($0, isSeries: true) } ?? []
        return movies + tv
    }

    /// Episode list for a series (all seasons).
    static func episodes(tmdbID: Int) async -> [MediaEpisode] {
        guard let detail = await getJSON("tv/\(tmdbID)?lang=\(lang)") as? [String: Any] else { return [] }
        let seasons = (detail["seasons"] as? [[String: Any]]) ?? []
        var out: [MediaEpisode] = []
        for s in seasons {
            guard let num = s["season_number"] as? Int, num > 0 else { continue }
            let rawSeason = await getJSON("tv/\(tmdbID)/season/\(num)?lang=\(lang)")
            guard let seasonObj = rawSeason as? [String: Any] else { continue }
            let eps = (seasonObj["episodes"] as? [[String: Any]]) ?? []
            for e in eps {
                guard let epNum = e["episode_number"] as? Int else { continue }
                let name = (e["name"] as? String) ?? "الحلقة \(epNum)"
                let still = posterURL(e["still_path"] as? String)
                let runtime = (e["runtime"] as? Double) ?? Double((e["runtime"] as? Int) ?? 0)
                out.append(MediaEpisode(
                    id: "ms-tv-\(tmdbID)-s\(num)e\(epNum)",
                    number: epNum,
                    title: "م\(num) • \(name)",
                    image: still,
                    duration: runtime > 0 ? runtime * 60 : nil,
                    files: []
                ))
            }
        }
        return out
    }

    private static func seasonEpisode(from episode: MediaEpisode?) -> (Int, Int)? {
        guard let ep = episode else { return nil }
        let last = ep.id.components(separatedBy: "-").last ?? ""
        let cleaned = last.replacingOccurrences(of: "s", with: "")
        let parts = cleaned.components(separatedBy: "e")
        guard parts.count >= 2, let s = Int(parts[0]), let e = Int(parts[1]) else { return nil }
        return (s, e)
    }

    /// كل روابط المشاهدة المتاحة (الأول = الأساسي، والباقي بدائل).
    static func embedURLs(for item: CatalogItem, episode: MediaEpisode?) -> [String] {
        guard let tmdbID = Int(item.rawID.replacingOccurrences(of: "movie-", with: "").replacingOccurrences(of: "tv-", with: "")) else {
            return []
        }
        if item.isSeries {
            guard let (sNum, eNum) = seasonEpisode(from: episode) else { return [] }
            return embedBases.map { buildEmbed(base: $0, tmdbID: tmdbID, isSeries: true, season: sNum, episode: eNum) }
        }
        return embedBases.map { buildEmbed(base: $0, tmdbID: tmdbID, isSeries: false, season: 1, episode: 1) }
    }

    /// رابط واحد (توافق مع الكود القديم).
    static func embedURL(for item: CatalogItem, episode: MediaEpisode?) -> String? {
        embedURLs(for: item, episode: episode).first
    }

    static func reachable() async -> Bool {
        let o = await getJSON("trending/all?lang=\(lang)")
        return o != nil
    }
}
