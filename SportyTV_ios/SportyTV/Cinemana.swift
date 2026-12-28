import Foundation

/// Flexible JSON helpers — Cinemana's payloads vary between app versions.
enum FlexJSON {
    static func firstString(_ d: [String: Any], _ keys: [String]) -> String? {
        for k in keys {
            if let v = d[k] as? String, !v.isEmpty { return v }
            if let n = d[k] as? NSNumber { return n.stringValue }
        }
        return nil
    }

    static func firstInt(_ d: [String: Any], _ keys: [String]) -> Int? {
        for k in keys {
            if let v = d[k] as? Int { return v }
            if let v = d[k] as? NSNumber { return v.intValue }
            if let s = d[k] as? String, let n = Int(s) { return n }
        }
        return nil
    }

    static func firstDouble(_ d: [String: Any], _ keys: [String]) -> Double? {
        for k in keys {
            if let v = d[k] as? Double { return v }
            if let v = d[k] as? NSNumber { return v.doubleValue }
            if let s = d[k] as? String, let n = Double(s) { return n }
        }
        return nil
    }

    static func array(_ obj: Any) -> [[String: Any]] {
        if let a = obj as? [[String: Any]] { return a }
        if let d = obj as? [String: Any] {
            for key in ["data", "items", "results", "videos", "list", "groups", "episodes", "seasons", "content"] {
                if let v = d[key] as? [[String: Any]] { return v }
                if let sub = d[key] as? [String: Any], let v = sub["data"] as? [[String: Any]] { return v }
            }
        }
        return []
    }

    static func allDicts(_ obj: Any, limit: Int = 4000) -> [[String: Any]] {
        var out: [[String: Any]] = []
        func walk(_ o: Any) {
            if out.count >= limit { return }
            if let d = o as? [String: Any] {
                out.append(d)
                for (_, v) in d { walk(v) }
            } else if let a = o as? [Any] {
                for v in a { walk(v) }
            }
        }
        walk(obj)
        return out
    }
}

enum CinemanaAPI {
    /// Cinemana moved its domain to shabakaty.cc (2026). We try the new one first,
    /// then fall back to the old .com host — they point at the same backend.
    static var bases = [
        "https://cinemana.shabakaty.cc/api/android/",
        "https://cinemana.shabakaty.com/api/android/"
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

    private static var activeBase: String? = nil

    // صحة المصدر: لو فشل مرتين، نوقف نسأله نص ساعة بدل ما يعلّق البحث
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

    private static func request(_ path: String, base: String, timeout: TimeInterval = 6) async -> Data? {
        guard let url = URL(string: base + path) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("CinemaBox/6.0 (iPhone; iOS 17.0)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return nil }
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 { return nil }
        if data.isEmpty { return nil }
        return data
    }

    /// Fetch a path from the first base that answers. Remembers the last good base.
    private static func rawData(_ path: String, timeout: TimeInterval = 6) async -> Data? {
        var order = bases
        if let ab = activeBase, let i = bases.firstIndex(of: ab) {
            order.remove(at: i)
            order.insert(ab, at: 0)
        }
        for b in order {
            if let d = await request(path, base: b, timeout: timeout) {
                if activeBase != b { activeBase = b }
                noteSuccess()
                return d
            }
        }
        noteFailure()
        return nil
    }

    private static func json(_ path: String, timeout: TimeInterval = 5) async -> Any? {
        guard let data = await rawData(path, timeout: timeout) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    // MARK: mapping

    private static func toItem(_ d: [String: Any]) -> CatalogItem? {
        guard let id = FlexJSON.firstInt(d, ["nb", "id", "videoID", "videoId", "ID", "groupID"]) else { return nil }
        let title = FlexJSON.firstString(d, ["ar_title", "en_title", "other_title", "title", "name", "groupTitle"]) ?? ""
        if title.isEmpty { return nil }
        let poster = FlexJSON.firstString(d, ["imgObjUrl", "imgMediumThumbObjUrl", "imgThumbObjUrl", "posterURL", "posterUrl", "poster", "image"])
        let backdrop = FlexJSON.firstString(d, ["imgObjUrl", "imgMediumThumbObjUrl", "imgThumbObjUrl", "background", "backdrop"])
        let year = FlexJSON.firstInt(d, ["year", "productionYear"])
        let rating = FlexJSON.firstDouble(d, ["stars", "rating", "rate", "imdb"])
        let kind = (FlexJSON.firstString(d, ["kind", "type", "videoKind"]) ?? "").lowercased()
        let isSeries = kind == "2" || kind.contains("series") || kind.contains("season") || kind.contains("مسلسل")
        let story = FlexJSON.firstString(d, ["ar_content", "en_content", "story", "description", "overview"])
        let genres = (d["categories"] as? [[String: Any]] ?? []).compactMap { c in
            FlexJSON.firstString(c, ["ar_title", "en_title", "title"])
        }
        return CatalogItem(
            key: "cn-\(id)",
            source: .cinemana,
            rawID: String(id),
            title: title,
            year: year,
            rating: rating,
            poster: poster,
            backdrop: backdrop,
            overview: story,
            isSeries: isSeries,
            genres: genres
        )
    }

    // MARK: endpoints

    static func homeRaw() async -> [CatalogSection] {
        var out: [CatalogSection] = []
        var seenTitles = Set<String>()

        if let obj = await json("videoGroups/lang/ar/level/0"),
           let dict = obj as? [String: Any],
           let groups = dict["groups"] as? [[String: Any]] {
            for g in groups {
                let title = FlexJSON.firstString(g, ["title", "ar_title", "en_title", "name"]) ?? ""
                let gid = FlexJSON.firstInt(g, ["groupsID", "groupID", "id"]) ?? 0
                if title.isEmpty { continue }
                if seenTitles.contains(title) { continue }
                let content = g["content"] as? [[String: Any]] ?? []
                var items = content.compactMap { toItem($0) }
                if items.isEmpty, gid > 0 {
                    items = await groupItems(gid, page: 1)
                }
                if items.isEmpty { continue }
                seenTitles.insert(title)
                out.append(CatalogSection(id: "cn-g-\(gid)-\(out.count)", title: title, items: Array(items.prefix(20))))
            }
        }

        // Latest rows (page is zero-based here)
        if let lm = await json("latestMovies/level/0/itemsPerPage/20/page/0") as? [[String: Any]] {
            let items = lm.compactMap { toItem($0) }
            if !items.isEmpty, !seenTitles.contains("أحدث الأفلام") {
                seenTitles.insert("أحدث الأفلام")
                out.append(CatalogSection(id: "cn-latest-movies", title: "أحدث الأفلام", items: Array(items.prefix(20))))
            }
        }
        if let ls = await json("latestSeries/level/0/itemsPerPage/20/page/0") as? [[String: Any]] {
            let items = ls.compactMap { toItem($0) }
            if !items.isEmpty, !seenTitles.contains("أحدث المسلسلات") {
                seenTitles.insert("أحدث المسلسلات")
                out.append(CatalogSection(id: "cn-latest-series", title: "أحدث المسلسلات", items: Array(items.prefix(20))))
            }
        }
        return out
    }

    static func groupItems(_ gid: Int, page: Int) async -> [CatalogItem] {
        let paths = [
            "videoListPagination?groupID=\(gid)&level=0&itemsPerPage=24&page=\(page)",
            "videoListPagination/groupID/\(gid)/itemsPerPage/24/pageNumber/\(page)"
        ]
        for p in paths {
            if let obj = await json(p) {
                let arr = FlexJSON.array(obj)
                if !arr.isEmpty {
                    let mapped = arr.compactMap { toItem($0) }
                    if !mapped.isEmpty { return mapped }
                }
            }
        }
        return []
    }

    static func search(_ q: String, force: Bool = false) async -> [CatalogItem] {
        if !force && !isAvailable { return [] }
        let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        // الترميز الصحيح: العربي لازم يتحول لـ %D8... وإلا الطلب يفشل ويرجع فاضي
        let enc = XTVText.queryEncoded(trimmed)
        let needle = XTVText.normalize(trimmed)
        let paths = [
            "AdvancedSearch?videoTitle=\(enc)&page=0&level=0",
            "AdvancedSearch?videoTitle=\(enc)&page=1&level=0",
            "AdvancedSearch/videoTitle/\(enc)/page/0/level/0",
            "video/V/2/itemsPerPage/20/video_title_search/\(enc)/level/0",
            "search/videoTitle/\(enc)/page/0/level/0",
            "video/V/2/itemsPerPage/20/video_title_search/\(enc)/level/0/page/0"
        ]
        var seen = Set<String>()
        var matched: [CatalogItem] = []

        await withTaskGroup(of: [CatalogItem].self) { group in
            for p in paths {
                group.addTask {
                    guard let obj = await json(p, timeout: 4.5) else { return [] }
                    let mapped = FlexJSON.allDicts(obj).compactMap { toItem($0) }
                    if mapped.isEmpty { return [] }
                    let strict = mapped.filter { XTVText.matches($0.title, needle) }
                    // إذا التطابق النصي عندنا ما طابق (تشكيل/همزات/كتابة مختلفة) ناخذ نتائج السيرفر نفسها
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

    static func episodes(videoID: String) async -> [MediaEpisode] {
        let paths = [
            "videoSeason/id/\(videoID)",
            "allVideoInfo/id/\(videoID)"
        ]
        var out: [MediaEpisode] = []
        for p in paths {
            guard let obj = await json(p) else { continue }
            let dicts: [[String: Any]]
            if let arr = obj as? [[String: Any]] {
                dicts = arr
            } else {
                dicts = FlexJSON.allDicts(obj).filter { d in
                    (d["episodeNummer"] != nil || d["episodeNumber"] != nil || d["episode_number"] != nil || d["episode"] != nil)
                        && (d["nb"] != nil || d["id"] != nil || d["videoID"] != nil)
                }
            }
            for d in dicts {
                let eid = FlexJSON.firstInt(d, ["nb", "id", "videoID", "videoId"]) ?? 0
                if eid == 0 { continue }
                let num = FlexJSON.firstInt(d, ["episodeNummer", "episodeNumber", "episode_number", "episode", "number"]) ?? (out.count + 1)
                let title = FlexJSON.firstString(d, ["ar_title", "en_title", "title", "name"]) ?? "الحلقة \(num)"
                let img = FlexJSON.firstString(d, ["imgObjUrl", "imgMediumThumbObjUrl", "imgThumbObjUrl", "posterURL", "image"])
                let dur = FlexJSON.firstDouble(d, ["duration", "length"])
                let season = FlexJSON.firstInt(d, ["season"])
                let epTitle = (season ?? 0) > 1 ? "\(title)" : title
                out.append(MediaEpisode(id: "cnep-\(eid)", number: num, title: epTitle, image: img, duration: dur, files: []))
            }
            if !out.isEmpty { break }
        }
        var seen = Set<String>()
        var uniq: [MediaEpisode] = []
        for e in out where seen.insert(e.id).inserted { uniq.append(e) }
        return uniq.sorted { $0.number < $1.number }
    }

    static func sources(videoID: String, episodeID: String?) async -> [PlaySource] {
        let epId = (episodeID ?? "").replacingOccurrences(of: "cnep-", with: "")
        var targets: [String] = []
        if !epId.isEmpty { targets.append(epId) }
        targets.append(videoID)

        for t in targets {
            if let obj = await json("transcoddedFiles/id/\(t)") {
                let dicts: [[String: Any]]
                if let arr = obj as? [[String: Any]] {
                    dicts = arr
                } else {
                    dicts = FlexJSON.allDicts(obj)
                }
                var list: [PlaySource] = []
                for d in dicts {
                    guard let url = FlexJSON.firstString(d, ["videoUrl", "url", "file", "videoURL"]) else { continue }
                    if !(url.contains(".mp4") || url.contains(".m3u8")) { continue }
                    let q = FlexJSON.firstString(d, ["resolution", "quality"]) ?? urlQuality(url)
                    list.append(PlaySource(
                        id: url,
                        label: QualityOrder.label(q),
                        rank: QualityOrder.rank(q),
                        url: url,
                        embed: nil,
                        source: .cinemana
                    ))
                }
                if !list.isEmpty {
                    return list.sorted { $0.rank > $1.rank }
                }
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

    static func reachable() async -> Bool {
        if activeBase != nil { return true }
        let d = await rawData("videoGroups/lang/ar/level/0", timeout: 8)
        return d != nil
    }
}
