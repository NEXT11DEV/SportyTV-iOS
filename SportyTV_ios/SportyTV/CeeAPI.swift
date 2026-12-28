import Foundation

/// CEE (cee.buzz) — مكتبة أفلام ومسلسلات عربية.
/// الـ API نفس عائلة سينمانا (api/android) لكن بمضيف مختلف — نفس المنطق الدفاعي:
/// مهلة قصيرة، قاطع فشل، وتحليل JSON متسامح حتى ما يعلّق البحث أبداً.
enum CeeAPI {

    static var bases = [
        "https://cee.buzz/api/android/",
        "https://www.cee.buzz/api/android/"
    ]

    static func applyBases(_ list: [String]?) {
        guard let list = list, !list.isEmpty else { return }
        let cleaned = list
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.hasPrefix("http") }
            .map { $0.hasSuffix("/") ? $0 : $0 + "/" }
        if !cleaned.isEmpty {
            bases = cleaned
            activeBase = nil
            failures = 0
            lastFailure = nil
        }
    }

    static let posterBase = "https://cnth2.cee.buzz/poster-images/"

    private static var activeBase: String? = nil

    // قاطع الفشل: لو فشل مرتين نوقف نسأله نص ساعة (نفس سلوك سينمانا)
    private static var failures = 0
    private static var lastFailure: Date? = nil

    static var isAvailable: Bool {
        if failures < 4 { return true }
        if let d = lastFailure, Date().timeIntervalSince(d) < 45 { return false }
        failures = 0
        lastFailure = nil
        return true
    }

    private static func noteFailure() {
        failures += 1
        lastFailure = Date()
    }

    private static func noteSuccess() {
        failures = 0
        lastFailure = nil
    }

    // MARK: - Networking

    private static let userAgents = [
        "XTVBOX/2.2 (iPhone; iOS 17.0)",
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    ]

    private static func request(_ path: String, base: String, timeout: TimeInterval) async -> Data? {
        guard let url = URL(string: base + path) else { return nil }
        // نجرب يوزر-إيجنتين فقط لو الأول رجّع صفحة HTML (تحدي كلاودفلير)؛
        // إذا الشبكة نفسها فشلت/انتهت المهلة نرجع فوراً بدل ما نضاعف الانتظار.
        for (idx, ua) in userAgents.enumerated() {
            var req = URLRequest(url: url)
            req.timeoutInterval = timeout
            req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
            req.setValue("ar,en;q=0.8", forHTTPHeaderField: "Accept-Language")
            req.setValue(ua, forHTTPHeaderField: "User-Agent")
            req.setValue("https://cee.buzz/", forHTTPHeaderField: "Referer")
            req.setValue("https://cee.buzz", forHTTPHeaderField: "Origin")
            guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return nil }
            let http = resp as? HTTPURLResponse
            if let h = http, h.statusCode >= 400 {
                // 403/503 غالباً كلاودفلير — نعيد بيوزر-إيجنت المتصفح مرة وحدة
                if idx == 0 && (h.statusCode == 403 || h.statusCode == 503) { continue }
                return nil
            }
            if data.isEmpty { return nil }
            if let first = data.first, first == 0x3C {
                // HTML — لو عندنا يوزر-إيجنت ثاني نجرّب، وإلا نلغي
                if idx == 0 { continue }
                return nil
            }
            return data
        }
        return nil
    }

    /// يرجّع (JSON, هل السيرفر رد أصلاً) — عشان نتوقف بسرعة لو المصدر مواصل أصلاً
    private static func jsonResult(_ path: String, timeout: TimeInterval = 7) async -> (obj: Any?, reachable: Bool) {
        var order = bases
        if let ab = activeBase, let i = bases.firstIndex(of: ab) {
            order.remove(at: i)
            order.insert(ab, at: 0)
        }
        var anyAnswer = false
        for b in order {
            if let d = await request(path, base: b, timeout: timeout) {
                anyAnswer = true
                if activeBase != b { activeBase = b }
                noteSuccess()
                if let obj = try? JSONSerialization.jsonObject(with: d) {
                    return (obj, true)
                }
            }
        }
        if !anyAnswer { noteFailure() }
        return (nil, anyAnswer)
    }

    private static func json(_ path: String, timeout: TimeInterval = 7) async -> Any? {
        return await jsonResult(path, timeout: timeout).obj
    }

    // MARK: - Mapping

    private static func imageURL(_ raw: String?) -> String? {
        guard let r = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty else { return nil }
        if r.hasPrefix("http") { return r }
        if r.hasPrefix("//") { return "https:" + r }
        return posterBase + r
    }

    private static func isSeriesDict(_ d: [String: Any]) -> Bool {
        if let k = FlexJSON.firstInt(d, ["videoKind", "kind"]) {
            return k == 2
        }
        if let s = FlexJSON.firstString(d, ["videoKind", "kind"])?.lowercased() {
            return s == "2" || s.contains("series") || s.contains("مسلسل")
        }
        // لو عنده بيانات مواسم/حلقات — مسلسل
        if d["season"] != nil || d["episodeNummer"] != nil { return true }
        return false
    }

    private static func toItem(_ d: [String: Any]) -> CatalogItem? {
        guard let id = FlexJSON.firstInt(d, ["nb", "id", "videoID", "videoId"]) else { return nil }
        let title = FlexJSON.firstString(d, ["ar_title", "en_title", "other_title", "title", "name"]) ?? ""
        if title.isEmpty { return nil }
        let poster = imageURL(FlexJSON.firstString(d, ["imgObjUrl", "imgMediumThumbObjUrl", "imgThumbObjUrl", "imgMediumThumb", "poster", "image"]))
        let backdrop = imageURL(FlexJSON.firstString(d, ["imgObjUrl", "imgMediumThumbObjUrl", "imgThumbObjUrl", "background", "backdrop"]))
        let year = FlexJSON.firstInt(d, ["year", "productionYear"])
        let rating = FlexJSON.firstDouble(d, ["rate", "imdb", "stars", "rating"])
        let story = FlexJSON.firstString(d, ["ar_content", "en_content", "story", "description", "overview"])
        let genres = (d["categories"] as? [[String: Any]] ?? []).compactMap { c in
            FlexJSON.firstString(c, ["ar_title", "en_title", "title"])
        }
        return CatalogItem(
            key: "cee-\(id)",
            source: .cee,
            rawID: String(id),
            title: title,
            year: year,
            rating: rating,
            poster: poster,
            backdrop: backdrop,
            overview: story,
            isSeries: isSeriesDict(d),
            genres: genres
        )
    }

    /// يستخرج قائمة الفيديوات من الرد بدون ما يخلط التصنيفات الداخلية معها.
    private static func itemDicts(_ obj: Any) -> [[String: Any]] {
        if let arr = obj as? [[String: Any]] { return arr }
        if let d = obj as? [String: Any] {
            for k in ["data", "items", "results", "videos", "content", "movies", "series", "list"] {
                if let arr = d[k] as? [[String: Any]] { return arr }
                if let sub = d[k] as? [String: Any] {
                    for k2 in ["data", "items", "results", "videos", "content", "list"] {
                        if let arr = sub[k2] as? [[String: Any]] { return arr }
                    }
                }
            }
            if d["nb"] != nil { return [d] }
        }
        // احتياط: أي كائن فيه nb + عنوان + بيانات فيلم/مسلسل (بدون التصنيفات)
        let all = FlexJSON.allDicts(obj)
        return all.filter { d in
            guard d["nb"] != nil else { return false }
            let hasTitle = (d["ar_title"] as? String)?.isEmpty == false || (d["title"] as? String)?.isEmpty == false
            let hasMedia = d["imgObjUrl"] != nil || d["imgMediumThumbObjUrl"] != nil || d["year"] != nil || d["kind"] != nil
            return hasTitle && hasMedia
        }
    }

    private static func mapItems(_ obj: Any) -> [CatalogItem] {
        var seen = Set<String>()
        var out: [CatalogItem] = []
        for d in itemDicts(obj) {
            guard let it = toItem(d) else { continue }
            if seen.insert(it.key).inserted { out.append(it) }
        }
        return out
    }

    // MARK: - Home

    private static func fetchItems(_ path: String, timeout: TimeInterval = 7) async -> [CatalogItem] {
        guard let obj = await json(path, timeout: timeout) else { return [] }
        return mapItems(obj)
    }

    static func homeRaw() async -> [CatalogSection] {
        // كل الأقسام بالتوازي — أسرع وما تعلّق التحميل
        async let featuredTask = fetchItems("featuredMovies/level/0/itemsPerPage/12/page/0")
        async let popularTask = fetchItems("popularFilms/kind/M/level/0/page/0")
        async let moviesTask = fetchItems("latestMovies/level/0/itemsPerPage/24/page/0")
        async let seriesTask = fetchItems("latestSeries/level/0/itemsPerPage/24/page/0")

        let (featured, popular, movies, series) = await (featuredTask, popularTask, moviesTask, seriesTask)

        var out: [CatalogSection] = []
        var seenKeys = Set<String>()

        func addSection(_ id: String, _ title: String, _ items: [CatalogItem]) {
            var fresh: [CatalogItem] = []
            for it in items where seenKeys.insert(it.key).inserted {
                fresh.append(it)
            }
            guard !fresh.isEmpty else { return }
            out.append(CatalogSection(id: id, title: title, items: Array(fresh.prefix(24))))
        }

        addSection("cee-featured", "مميزة", featured)
        addSection("cee-popular", "الأكثر رواجاً", popular)
        addSection("cee-latest-movies", "أحدث الأفلام", movies)
        addSection("cee-latest-series", "أحدث المسلسلات", series)

        // المجموعات (لو رجعت) — آخر شيء، ما ياهم لو تأخرت
        if let vg = await json("videoGroups/lang/ar/level/0", timeout: 6) {
            let dict = vg as? [String: Any]
            let groups = (dict?["groups"] as? [[String: Any]]) ?? []
            for g in groups.prefix(4) {
                let title = FlexJSON.firstString(g, ["title", "ar_title", "en_title", "name"]) ?? ""
                if title.isEmpty { continue }
                let content = (g["content"] as? [[String: Any]]) ?? []
                let items = mapItems(content)
                if items.isEmpty { continue }
                addSection("cee-g-\(FlexJSON.firstInt(g, ["groupsID", "groupID", "id"]) ?? 0)", title, items)
            }
        }

        return out
    }

    /// تحميل الرئيسية مع فحص سريع للمضيف — الاستدعاء كله محمي بمهلة من الخارج.
    static func loadHome() async -> [CatalogSection] {
        if !isAvailable { return [] }
        if activeBase == nil {
            let ok = await reachable()
            if !ok { return [] }
        }
        return await homeRaw()
    }

    // MARK: - Search

    /// البحث: نجرب الصيغة الأساسية، ثم صيغة AdvancedSearch — وإذا كلها فارغة نرجّع [] بدون أي تعليق.
    static func search(_ q: String, force: Bool = false) async -> [CatalogItem] {
        if !force && !isAvailable { return [] }
        let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
        let needle = XTVText.normalize(trimmed)
        guard !needle.isEmpty else { return [] }
        let enc = XTVText.queryEncoded(trimmed)

        let paths = [
            "AdvancedSearch?level=0&videoTitle=\(enc)&page=0",
            "AdvancedSearch?level=0&videoTitle=\(enc)&page=1",
            "AdvancedSearch?videoTitle=\(enc)&page=0&level=0",
            "video/V/2/itemsPerPage/20/video_title_search/\(enc)/level/0",
            "search/video_title/\(enc)/page/0/level/0"
        ]
        var seen = Set<String>()
        var matched: [CatalogItem] = []

        await withTaskGroup(of: [CatalogItem].self) { group in
            for p in paths {
                group.addTask {
                    let r = await jsonResult(p, timeout: 4.5)
                    guard let obj = r.obj else { return [] }
                    let mapped = mapItems(obj)
                    if mapped.isEmpty { return [] }
                    let strict = mapped.filter { XTVText.matches($0.title, needle) }
                    return strict.isEmpty ? Array(mapped.prefix(20)) : strict
                }
            }
            for await part in group {
                for m in part where seen.insert(m.key).inserted {
                    matched.append(m)
                }
                if matched.count >= 24 {
                    group.cancelAll()
                    break
                }
            }
        }
        return Array(XTVSearch.rank(matched, needle: needle).prefix(40))
    }

    // MARK: - Episodes

    static func episodes(videoID: String) async -> [MediaEpisode] {
        let paths = [
            "videoSeason/id/\(videoID)",
            "allVideoInfo/id/\(videoID)"
        ]
        var out: [MediaEpisode] = []
        for p in paths {
            guard let obj = await json(p, timeout: 8) else { continue }
            let dicts: [[String: Any]]
            if let arr = obj as? [[String: Any]] {
                dicts = arr
            } else {
                dicts = FlexJSON.allDicts(obj).filter { d in
                    (d["episodeNummer"] != nil || d["episodeNumber"] != nil || d["episode_number"] != nil)
                        && (d["nb"] != nil || d["id"] != nil)
                }
            }
            for d in dicts {
                let eid = FlexJSON.firstInt(d, ["nb", "id", "videoID"]) ?? 0
                if eid <= 0 { continue }
                let num = FlexJSON.firstInt(d, ["episodeNummer", "episodeNumber", "episode_number"]) ?? (out.count + 1)
                let season = FlexJSON.firstInt(d, ["season"]) ?? 1
                let title = FlexJSON.firstString(d, ["ar_title", "en_title", "title", "name"]) ?? "الحلقة \(num)"
                let img = imageURL(FlexJSON.firstString(d, ["imgThumbObjUrl", "imgMediumThumbObjUrl", "imgObjUrl", "image"]))
                let dur = FlexJSON.firstDouble(d, ["duration", "length"])
                let label = season > 1 ? "م\(season) • \(title)" : title
                out.append(MediaEpisode(
                    id: "ceep-\(eid)",
                    number: num,
                    title: label,
                    image: img,
                    duration: dur,
                    files: []
                ))
            }
            if !out.isEmpty { break }
        }
        var seen = Set<String>()
        var uniq: [MediaEpisode] = []
        for e in out where seen.insert(e.id).inserted { uniq.append(e) }
        return uniq.sorted { $0.number < $1.number }
    }

    // MARK: - Stream sources

    static func sources(videoID: String, episodeID: String?) async -> [PlaySource] {
        let epId = (episodeID ?? "").replacingOccurrences(of: "ceep-", with: "")
        var targets: [String] = []
        if !epId.isEmpty { targets.append(epId) }
        targets.append(videoID)

        for t in targets {
            guard let obj = await json("transcoddedFiles/id/\(t)", timeout: 8) else { continue }
            let dicts: [[String: Any]]
            if let arr = obj as? [[String: Any]] {
                dicts = arr
            } else {
                dicts = FlexJSON.allDicts(obj)
            }
            var list: [PlaySource] = []
            for d in dicts {
                guard let url = FlexJSON.firstString(d, ["videoUrl", "url", "file", "videoURL"]) else { continue }
                if !(url.contains(".mp4") || url.contains(".m3u8") || url.contains(".mkv")) { continue }
                let q = FlexJSON.firstString(d, ["resolution", "quality"]) ?? urlQuality(url)
                list.append(PlaySource(
                    id: url,
                    label: QualityOrder.label(q),
                    rank: QualityOrder.rank(q),
                    url: url,
                    embed: nil,
                    source: .cee
                ))
            }
            if !list.isEmpty {
                var seen = Set<String>()
                var uniq: [PlaySource] = []
                for s in list where seen.insert(s.id).inserted { uniq.append(s) }
                return uniq.sorted { $0.rank > $1.rank }
            }
        }
        return []
    }

    private static func urlQuality(_ u: String) -> String? {
        let s = u.lowercased()
        for q in ["2160", "1440", "1080", "720", "480", "360", "240"] where s.contains(q) {
            return q + "p"
        }
        return nil
    }

    // MARK: - Health check

    /// فحص سريع (أقصى 4 ثواني) — عشان ما يعلّق تحميل الرئيسية لو المضيف محجوب/ميت.
    static func reachable() async -> Bool {
        if activeBase != nil { return true }
        let r = await jsonResult("mainCategories?lang=ar", timeout: 4)
        return r.reachable
    }
}
