import Foundation

/// HI TV — مصدر ثابت (JSON على CDN) يشتغل على كل الشبكات.
/// كونفيغ واحد + ملف فهرس (index) لكل قسم + ملف تفصيل لكل عمل.
/// البحث يصير محلياً على الفهرس المخزّن بالجهاز = فوري وبدون أي API بحث.
enum HiTVAPI {

    static var configURL = "https://pub-bd11a2db91ff49d2ae0206026cec5cd5.r2.dev/main.json"

    static func applyConfig(_ url: String?) {
        guard let raw = url?.trimmingCharacters(in: .whitespacesAndNewlines),
              raw.hasPrefix("http"), raw.hasSuffix(".json") else { return }
        configURL = raw
    }

    // MARK: - Models

    struct Category: Codable, Hashable {
        let id: String
        let name: String
        let index_file: String?
        let details_folder: String?
    }

    struct Config: Codable {
        let app_name: String?
        let version: String?
        let api_base_url: String?
        let categories: [Category]?
    }

    // MARK: - Networking (كاش + مهلة قصيرة)

    private static let cacheDir: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let d = base.appendingPathComponent("hitv", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private static func fetch(_ url: URL, timeout: TimeInterval = 12) async -> Data? {
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("XTVBOX/2.4 (iPhone; iOS 17.0)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return nil }
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 { return nil }
        if data.isEmpty { return nil }
        return data
    }

    private static func key(_ s: String) -> String {
        return s.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
    }

    /// يجيب JSON من الكاش إذا أقل من ١٢ ساعة، وإلا من الشبكة ويحدّث الكاش.
    private static func cachedJSON(_ urlString: String, ttl: TimeInterval = 12 * 3600) async -> Any? {
        let file = cacheDir.appendingPathComponent(key(urlString) + ".json")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
           let date = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(date) < ttl,
           let data = try? Data(contentsOf: file),
           let obj = try? JSONSerialization.jsonObject(with: data) {
            return obj
        }
        guard let url = URL(string: urlString), let data = await fetch(url) else {
            // الشبكة فشلت — نرجع الكاش القديم إذا موجود
            if let data = try? Data(contentsOf: file),
               let obj = try? JSONSerialization.jsonObject(with: data) {
                return obj
            }
            return nil
        }
        try? data.write(to: file)
        return try? JSONSerialization.jsonObject(with: data)
    }

    static var base: String = "https://pub-bd11a2db91ff49d2ae0206026cec5cd5.r2.dev"

    static func config() async -> Config? {
        guard let obj = await cachedJSON(configURL) as? [String: Any] else { return nil }
        if let b = obj["api_base_url"] as? String, b.hasPrefix("http") { base = b }
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let cfg = try? JSONDecoder().decode(Config.self, from: data) else { return nil }
        return cfg
    }

    static func reachable() async -> Bool {
        guard let cfg = await config() else { return false }
        return !(cfg.categories ?? []).isEmpty
    }

    // MARK: - Index (عناصر كل قسم)

    struct HTItem {
        let category: String
        let id: String
        let title: String
        let poster: String?
        let overview: String?
        let year: Int?
        let genres: [String]
        let isSeries: Bool
        let detailFile: String
    }

    private static var indexCache: [String: [HTItem]] = [:]

    private static func firstArray(_ obj: Any) -> [[String: Any]] {
        if let a = obj as? [[String: Any]] { return a }
        if let d = obj as? [String: Any] {
            for (_, v) in d {
                if let a = v as? [[String: Any]], !a.isEmpty { return a }
            }
        }
        return []
    }

    private static func parseItem(_ d: [String: Any], category: String) -> HTItem? {
        let id = FlexJSON.firstString(d, ["id"]) ?? ""
        let title = FlexJSON.firstString(d, ["title", "name"]) ?? ""
        if id.isEmpty || title.isEmpty { return nil }
        let poster = FlexJSON.firstString(d, ["cover_url", "poster", "image", "cover"])
        let overview = FlexJSON.firstString(d, ["description", "overview", "story"])
        let year = FlexJSON.firstInt(d, ["year"])
        let genres = (d["genres"] as? [String]) ?? []
        let type = (FlexJSON.firstString(d, ["type"]) ?? "").lowercased()
        let isSeries = type != "movie" && type != "film"
        let detail = FlexJSON.firstString(d, ["detail_file"]) ?? "\(id).json"
        return HTItem(category: category, id: id, title: title, poster: poster, overview: overview,
                      year: year, genres: genres, isSeries: isSeries, detailFile: detail)
    }

    static func index(for cat: Category) async -> [HTItem] {
        if let cached = indexCache[cat.id] { return cached }
        guard let file = cat.index_file, !file.isEmpty else { return [] }
        let base = await self.base
        let url = "\(base)/\(file)"
        guard let obj = await cachedJSON(url) else { return [] }
        let arr = firstArray(obj)
        let items = arr.compactMap { parseItem($0, category: cat.id) }
        indexCache[cat.id] = items
        return items
    }

    private static func toCatalog(_ it: HTItem) -> CatalogItem {
        CatalogItem(
            key: "ht-\(it.category)-\(it.id)",
            source: .hiTV,
            rawID: "\(it.category)|\(it.id)|\(it.detailFile)",
            title: it.title,
            year: it.year,
            rating: nil,
            poster: it.poster,
            backdrop: it.poster,
            overview: it.overview,
            isSeries: it.isSeries,
            genres: it.genres
        )
    }

    // MARK: - Home

    static func homeRaw() async -> [CatalogSection] {
        guard let cfg = await config() else { return [] }
        var out: [CatalogSection] = []
        await withTaskGroup(of: (Category, [HTItem]).self) { group in
            for c in (cfg.categories ?? []) {
                group.addTask { (c, await index(for: c)) }
            }
            var buckets: [(Category, [HTItem])] = []
            for await r in group { buckets.append(r) }
            for (c, items) in buckets where !items.isEmpty {
                let mapped = items.prefix(30).map { toCatalog($0) }
                out.append(CatalogSection(id: "ht-\(c.id)", title: c.name, items: Array(mapped)))
            }
        }
        return out
    }

    // MARK: - Search (محلي ١٠٠٪ — فوري)

    static func search(_ q: String) async -> [CatalogItem] {
        let needle = XTVText.normalize(q)
        guard !needle.isEmpty else { return [] }
        guard let cfg = await config() else { return [] }
        var pool: [CatalogItem] = []
        for c in (cfg.categories ?? []) {
            let items = await index(for: c)
            for it in items where XTVText.score(title: it.title, needle: needle) > 0 {
                pool.append(toCatalog(it))
            }
        }
        return Array(XTVSearch.rank(pool, needle: needle).prefix(40))
    }

    // MARK: - Detail / Episodes

    private static func detail(_ rawID: String) async -> (title: String, units: [[String: Any]]) {
        let parts = rawID.split(separator: "|").map(String.init)
        guard parts.count >= 3 else { return ("", []) }
        let folder = parts[0]
        let file = parts[2]
        guard let cfg = await config(), let cat = (cfg.categories ?? []).first(where: { $0.id == folder }),
              let dfolder = cat.details_folder else { return ("", []) }
        let url = "\(base)/\(dfolder)/\(file)"
        guard let obj = await cachedJSON(url, ttl: 6 * 3600) else { return ("", []) }
        var title = ""
        var units: [[String: Any]] = []
        if let d = obj as? [String: Any] {
            for (_, v) in d {
                guard let sub = v as? [String: Any] else { continue }
                if let t = sub["title"] as? String, title.isEmpty { title = t }
                if let u = sub["units"] as? [[String: Any]], !u.isEmpty {
                    units = u
                    if let t = sub["title"] as? String { title = t }
                }
            }
        }
        return (title, units)
    }

    static func episodes(rawID: String) async -> [MediaEpisode] {
        let (_, units) = await detail(rawID)
        var out: [MediaEpisode] = []
        for (i, u) in units.enumerated() {
            let title = FlexJSON.firstString(u, ["title"]) ?? "الحلقة \(i + 1)"
            let num = parseNumber(title) ?? (units.count - i)
            var files: [EpisodeFile] = []
            for s in (u["servers"] as? [[String: Any]] ?? []) {
                guard let embed = FlexJSON.firstString(s, ["embed_url", "url"]), embed.hasPrefix("http") else { continue }
                let q = FlexJSON.firstString(s, ["quality"]) ?? FlexJSON.firstString(s, ["name"]) ?? "HD"
                files.append(EpisodeFile(url: embed, quality: q))
            }
            if files.isEmpty { continue }
            out.append(MediaEpisode(id: "\(rawID)#\(i)", number: num, title: title, image: nil, duration: nil, files: files))
        }
        out.sort { $0.number < $1.number }
        return out
    }

    private static func parseNumber(_ s: String) -> Int? {
        let digits = s.compactMap { $0.isNumber ? $0 : nil }
        guard !digits.isEmpty else { return nil }
        return Int(String(digits))
    }

    /// كل المصادر هنا embed — نحوّلها لـ PlaySource للاعب الويب.
    static func sources(rawID: String, episode: MediaEpisode?) async -> [PlaySource] {
        var ep = episode
        if ep == nil {
            ep = await episodes(rawID: rawID).first
        }
        guard let files = ep?.files, !files.isEmpty else { return [] }
        var list: [PlaySource] = []
        for (i, f) in files.enumerated() {
            list.append(PlaySource(
                id: f.url,
                label: "سيرفر \(i + 1)",
                rank: 100 - i,
                url: nil,
                embed: f.url,
                source: .hiTV
            ))
        }
        return list
    }
}
