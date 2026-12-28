import Foundation

/// Vodu Kira library — bundled from the app (its API host is no longer reachable).
enum VoduCatalog {
    private static var loaded = false
    private static var sectionsCache: [CatalogSection] = []
    private static var allItemsCache: [CatalogItem] = []
    private static var byID: [String: CatalogItem] = [:]

    private static func jsonArray(_ name: String) -> [[String: Any]] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let arr = obj as? [[String: Any]] else { return [] }
        return arr
    }

    private static func str(_ d: [String: Any], _ key: String) -> String {
        if let v = d[key] as? String { return v }
        if let n = d[key] as? NSNumber { return n.stringValue }
        return ""
    }

    private static func toItem(_ d: [String: Any], forceSeries: Bool?) -> CatalogItem? {
        let id = d["id"] as? Int ?? Int(str(d, "id")) ?? 0
        if id == 0 { return nil }
        let title = str(d, "title")
        if title.isEmpty { return nil }
        let isSeries: Bool
        if let f = forceSeries {
            isSeries = f
        } else {
            isSeries = (d["isSeries"] as? Int ?? 0) == 1 || (d["type"] as? Int ?? 0) == 1
        }
        let poster = str(d, "poster")
        let bg = str(d, "background")
        let yearStr = str(d, "year")
        let ratingStr = str(d, "imdbrate")
        let story = str(d, "story")
        var genres: [String] = []
        if let cat = d["category"] as? [String: Any], let t = cat["title"] as? String, !t.isEmpty {
            genres = [t]
        }
        if let lang = d["language"] as? [String], !lang.isEmpty {
            genres.append(contentsOf: lang)
        }
        let key = "vd-\(id)"
        return CatalogItem(
            key: key,
            source: .vodu,
            rawID: "\(id)",
            title: title,
            year: Int(yearStr),
            rating: Double(ratingStr),
            poster: XTVImage.sanitize(poster),
            backdrop: XTVImage.sanitize(bg),
            overview: story.isEmpty ? nil : story,
            isSeries: isSeries,
            genres: genres
        )
    }

    private static func loadIfNeeded() {
        if loaded { return }
        loaded = true

        var sections: [CatalogSection] = []
        var itemsByKey: [String: CatalogItem] = [:]
        var ordered: [CatalogItem] = []

        func add(_ item: CatalogItem) {
            if itemsByKey[item.key] == nil {
                itemsByKey[item.key] = item
                ordered.append(item)
            }
        }

        // Slider → hero picks
        let slider = jsonArray("vodu_slider")
        var heroItems: [CatalogItem] = []
        for d in slider {
            if let it = toItem(d, forceSeries: nil) {
                heroItems.append(it)
                add(it)
            }
        }
        if !heroItems.isEmpty {
            sections.append(CatalogSection(id: "vd-hero", title: "مختارات", items: heroItems))
        }

        // Home sections
        let home = jsonArray("vodu_home")
        for (idx, s) in home.enumerated() {
            let title = s["title"] as? String ?? ""
            if title.isEmpty { continue }
            let dataObj = s["data"] as? [String: Any] ?? [:]
            let arr = dataObj["data"] as? [[String: Any]] ?? []
            let mapped = arr.compactMap { toItem($0, forceSeries: nil) }
            for m in mapped { add(m) }
            if !mapped.isEmpty {
                sections.append(CatalogSection(id: "vd-home-\(idx)", title: title, items: mapped))
            }
        }

        // Movies categories
        let movies = jsonArray("vodu_movies")
        for (idx, c) in movies.enumerated() {
            let title = c["title"] as? String ?? ""
            let dataObj = c["data"] as? [String: Any] ?? [:]
            let arr = dataObj["data"] as? [[String: Any]] ?? []
            let mapped = arr.compactMap { toItem($0, forceSeries: false) }
            for m in mapped { add(m) }
            if !mapped.isEmpty {
                sections.append(CatalogSection(id: "vd-mv-\(idx)", title: title.isEmpty ? "أفلام" : title, items: mapped))
            }
        }

        // Series categories
        let series = jsonArray("vodu_series")
        for (idx, c) in series.enumerated() {
            let title = c["title"] as? String ?? ""
            let dataObj = c["data"] as? [String: Any] ?? [:]
            let arr = dataObj["data"] as? [[String: Any]] ?? []
            let mapped = arr.compactMap { toItem($0, forceSeries: true) }
            for m in mapped { add(m) }
            if !mapped.isEmpty {
                sections.append(CatalogSection(id: "vd-sr-\(idx)", title: title.isEmpty ? "مسلسلات" : title, items: mapped))
            }
        }

        sectionsCache = sections
        allItemsCache = ordered
        byID = itemsByKey
    }

    static func sections() -> [CatalogSection] {
        loadIfNeeded()
        return sectionsCache
    }

    static func allItems() -> [CatalogItem] {
        loadIfNeeded()
        return allItemsCache
    }

    static func search(_ q: String) -> [CatalogItem] {
        loadIfNeeded()
        let needle = q.trimmingCharacters(in: .whitespaces).lowercased()
        if needle.isEmpty { return [] }
        return allItemsCache.filter { $0.title.lowercased().contains(needle) }
    }

    static func item(for key: String) -> CatalogItem? {
        loadIfNeeded()
        return byID[key]
    }
}
