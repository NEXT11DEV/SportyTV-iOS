import Foundation

// MARK: - Models (Cinema Box API — pucinema.albox.co/api/v4)

struct CBImage: Codable {
    let image: String?
    let logo: String?
}

struct CBItem: Decodable, Identifiable, Hashable {
    let id: Int
    let title: String?
    let type: String?
    let description: String?
    let image: String?
    let rating: Double?
    let year: Int?
    let genres: [String]?

    enum CodingKeys: String, CodingKey {
        case id, title, type, description, rating, year, genres, style
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            id = 0; title = nil; type = nil; description = nil
            image = nil; rating = nil; year = nil; genres = nil
            return
        }
        id = (try? c.decode(Int.self, forKey: .id)) ?? 0
        title = try? c.decode(String.self, forKey: .title)
        type = try? c.decode(String.self, forKey: .type)
        description = try? c.decode(String.self, forKey: .description)
        year = try? c.decode(Int.self, forKey: .year)
        genres = try? c.decode([String].self, forKey: .genres)
        rating = try? c.decode(Double.self, forKey: .rating)
        let style = try? c.decode(CBImage.self, forKey: .style)
        image = style?.image
    }
}

struct CBSection: Decodable {
    let id: Int?
    let title: String?
    let sectionType: String?
    let data: [CBItem]?

    enum CodingKeys: String, CodingKey {
        case id, title, data
        case sectionType = "section_type"
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            id = nil; title = nil; sectionType = nil; data = nil
            return
        }
        id = try? c.decode(Int.self, forKey: .id)
        title = try? c.decode(String.self, forKey: .title)
        sectionType = try? c.decode(String.self, forKey: .sectionType)
        data = try? c.decode([CBItem].self, forKey: .data)
    }
}

struct CBPostInfo: Decodable {
    let id: Int
    let type: String?
    let title: String?
    let image: String?
    let logo: String?
    let backgroundImage: String?
    let description: String?
    let rating: Double?
    let releaseDate: String?
    let length: Double?
    let genres: [String]?
    let seasonNumber: Int?
    let currentSeasonId: Int?
    let episodeId: Int?

    enum CodingKeys: String, CodingKey {
        case id, type, title, image, logo, description, genres, rating, length
        case backgroundImage = "background_image"
        case releaseDate = "release_date"
        case seasonNumber = "season_number"
        case currentSeasonId = "current_season_id"
        case episodeId = "episode_id"
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            id = 0; type = nil; title = nil; image = nil; logo = nil
            backgroundImage = nil; description = nil; rating = nil
            releaseDate = nil; length = nil; genres = nil
            seasonNumber = nil; currentSeasonId = nil; episodeId = nil
            return
        }
        id = (try? c.decode(Int.self, forKey: .id)) ?? 0
        type = try? c.decode(String.self, forKey: .type)
        title = try? c.decode(String.self, forKey: .title)
        image = try? c.decode(String.self, forKey: .image)
        logo = try? c.decode(String.self, forKey: .logo)
        backgroundImage = try? c.decode(String.self, forKey: .backgroundImage)
        description = try? c.decode(String.self, forKey: .description)
        genres = try? c.decode([String].self, forKey: .genres)
        seasonNumber = try? c.decode(Int.self, forKey: .seasonNumber)
        currentSeasonId = try? c.decode(Int.self, forKey: .currentSeasonId)
        episodeId = try? c.decode(Int.self, forKey: .episodeId)
        rating = try? c.decode(Double.self, forKey: .rating)
        if let d = try? c.decode(Double.self, forKey: .length) {
            length = d
        } else {
            length = nil
        }
        if let s = try? c.decode(String.self, forKey: .releaseDate) {
            releaseDate = s
        } else if let n = try? c.decode(Int64.self, forKey: .releaseDate) {
            releaseDate = String(n)
        } else {
            releaseDate = nil
        }
    }
}

struct CBShowResponse: Decodable {
    let sections: [CBSection]?
    let postInfo: CBPostInfo?

    enum CodingKeys: String, CodingKey {
        case sections
        case postInfo = "post_info"
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            sections = nil; postInfo = nil
            return
        }
        sections = try? c.decode([CBSection].self, forKey: .sections)
        postInfo = try? c.decode(CBPostInfo.self, forKey: .postInfo)
    }
}

struct CBVideo: Decodable, Hashable {
    let url: String
    let quality: String?

    enum CodingKeys: String, CodingKey { case url, quality }

    init(url: String, quality: String?) {
        self.url = url
        self.quality = quality
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            url = ""; quality = nil
            return
        }
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
        quality = try? c.decode(String.self, forKey: .quality)
    }
}

struct CBEpisode: Decodable, Identifiable, Hashable {
    let id: Int
    let episodeNumber: Int?
    let title: String?
    let image: String?
    let videos: [CBVideo]
    let length: Double?

    enum CodingKeys: String, CodingKey {
        case id, title, image, videos, length
        case episodeNumber = "episode_number"
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            id = 0; episodeNumber = nil; title = nil; image = nil; videos = []; length = nil
            return
        }
        id = (try? c.decode(Int.self, forKey: .id)) ?? 0
        episodeNumber = try? c.decode(Int.self, forKey: .episodeNumber)
        title = try? c.decode(String.self, forKey: .title)
        image = try? c.decode(String.self, forKey: .image)
        videos = (try? c.decode([CBVideo].self, forKey: .videos)) ?? []
        length = try? c.decode(Double.self, forKey: .length)
    }
}

struct CBSeasonPlayer: Decodable {
    let episodes: [CBEpisode]?

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            episodes = nil
            return
        }
        episodes = try? c.decode([CBEpisode].self, forKey: .episodes)
    }

    enum CodingKeys: String, CodingKey { case episodes }
}

struct CBHomeResponse: Decodable {
    let sections: [CBSection]?
    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            sections = nil
            return
        }
        sections = try? c.decode([CBSection].self, forKey: .sections)
    }
    enum CodingKeys: String, CodingKey { case sections }
}

struct CBSearchResponse: Decodable {
    let results: [CBItem]?
    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            results = nil
            return
        }
        results = try? c.decode([CBItem].self, forKey: .results)
    }
    enum CodingKeys: String, CodingKey { case results }
}

struct CBStatus: Decodable {
    let ip: String?
    let company: String?
    let status: Bool?
    let country: String?
    let city: String?

    enum CodingKeys: String, CodingKey { case ip, company, status, country, city }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            ip = nil; company = nil; status = nil; country = nil; city = nil
            return
        }
        ip = try? c.decode(String.self, forKey: .ip)
        company = try? c.decode(String.self, forKey: .company)
        status = try? c.decode(Bool.self, forKey: .status)
        country = try? c.decode(String.self, forKey: .country)
        city = try? c.decode(String.self, forKey: .city)
    }
}

// MARK: - API client

enum CinemaBoxAPI {
    static let base = "https://pucinema.albox.co/api/v4/"
    static let appVersion = "1.14.8"
    static let deviceStore = "Cinema Box"

    private static func getData(_ path: String) async throws -> Data {
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 16
        req.setValue(appVersion, forHTTPHeaderField: "App-Version")
        req.setValue(deviceStore, forHTTPHeaderField: "Device-Store")
        req.setValue("true", forHTTPHeaderField: "x-local-before")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private static func get<T: Decodable>(_ path: String) async throws -> T {
        let data = try await getData(path)
        return try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: mapping

    static func toItem(_ it: CBItem) -> CatalogItem? {
        let tp = (it.type ?? "").uppercased()
        guard tp == "MOVIE" || tp == "SERIES" else { return nil }
        return CatalogItem(
            key: "cb-\(it.id)",
            source: .cinemaBox,
            rawID: String(it.id),
            title: it.title ?? "",
            year: it.year,
            rating: it.rating,
            poster: it.image,
            backdrop: nil,
            overview: it.description,
            isSeries: tp == "SERIES",
            genres: it.genres ?? []
        )
    }

    // MARK: endpoints

    static func homeRaw() async throws -> [CatalogSection] {
        let r: CBHomeResponse = try await get("home")
        var out: [CatalogSection] = []
        for s in (r.sections ?? []) {
            let t = (s.sectionType ?? "").lowercased()
            if t == "genres" || t == "collection" { continue }
            let items = (s.data ?? []).compactMap { toItem($0) }
            if items.isEmpty { continue }
            let sid = "cb-sec-\(s.id ?? 0)-\(s.title ?? "")"
            out.append(CatalogSection(id: sid, title: s.title ?? "مختارات", items: items))
        }
        return out
    }

    static func search(_ q: String) async throws -> [CatalogItem] {
        let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        let r: CBSearchResponse = try await get("search?q=\(enc)")
        return (r.results ?? []).compactMap { toItem($0) }
    }

    static func show(id: Int) async throws -> CBShowResponse {
        try await get("shows/shows/dynamic/\(id)")
    }

    static func seasonEpisodes(seasonId: Int) async throws -> [MediaEpisode] {
        let r: CBSeasonPlayer = try await get("shows/seasons/player/\(seasonId)")
        return (r.episodes ?? []).compactMap { ep in
            let files = ep.videos
                .filter { !$0.url.isEmpty }
                .map { EpisodeFile(url: $0.url, quality: $0.quality) }
            if files.isEmpty { return nil }
            return MediaEpisode(
                id: "cbep-\(ep.id)",
                number: ep.episodeNumber ?? 0,
                title: (ep.title?.isEmpty == false) ? (ep.title ?? "") : "الحلقة \(ep.episodeNumber ?? 0)",
                image: ep.image,
                duration: ep.length,
                files: files
            )
        }
    }

    /// Resolve the playable episodes for a movie or a series.
    static func episodes(showID: Int, info: CBPostInfo?) async -> [MediaEpisode] {
        let isSeries = ((info?.type ?? "").uppercased() == "SERIES")

        if isSeries {
            if let sid = info?.currentSeasonId {
                if let eps = try? await seasonEpisodes(seasonId: sid), !eps.isEmpty {
                    return eps
                }
            }
        }

        // Movie (or series fallback): try the episode id if the API gave us one
        if let eid = info?.episodeId, eid > 0 {
            let vids = (try? await episodeVideos(id: eid)) ?? []
            if !vids.isEmpty {
                return [
                    MediaEpisode(
                        id: "cbm-\(showID)",
                        number: 1,
                        title: info?.title ?? "تشغيل",
                        image: info?.backgroundImage ?? info?.image,
                        duration: info?.length,
                        files: vids.map { EpisodeFile(url: $0.url, quality: $0.quality) }
                    )
                ]
            }
        }

        let byEpisode = (try? await episodeVideos(id: showID)) ?? []
        if !byEpisode.isEmpty {
            return [
                MediaEpisode(
                    id: "cbm-\(showID)",
                    number: 1,
                    title: info?.title ?? "تشغيل",
                    image: info?.backgroundImage ?? info?.image,
                    duration: info?.length,
                    files: byEpisode.map { EpisodeFile(url: $0.url, quality: $0.quality) }
                )
            ]
        }

        // Some movies are stored as a "season" whose id equals the show id.
        if let eps = try? await seasonEpisodes(seasonId: showID), !eps.isEmpty {
            if let want = info?.length, want > 300 {
                let got = eps.first?.duration ?? 0
                if got > 0 && abs(got - want) / want > 0.35 {
                    return []
                }
            }
            return eps
        }

        return []
    }

    static func episodeVideos(id: Int) async throws -> [CBVideo] {
        let data = try await getData("shows/episodes/player/\(id)")
        return extractVideos(from: data)
    }

    static func status() async throws -> CBStatus {
        guard let url = URL(string: "https://statuscheck.albox.co/") else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(CBStatus.self, from: data)
    }

    // MARK: - Flexible video extraction

    private static func extractVideos(from data: Data) -> [CBVideo] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return [] }
        return dedupe(extractVideos(from: obj))
    }

    private static func extractVideos(from obj: Any) -> [CBVideo] {
        if let arr = obj as? [[String: Any]] {
            let vids: [CBVideo] = arr.compactMap { d in
                guard let u = d["url"] as? String, !u.isEmpty else { return nil }
                return CBVideo(url: u, quality: d["quality"] as? String)
            }
            if !vids.isEmpty { return vids }
        }
        if let dict = obj as? [String: Any] {
            for key in ["videos", "files", "sources"] {
                if let v = dict[key] {
                    let r = extractVideos(from: v)
                    if !r.isEmpty { return r }
                }
            }
            for (_, v) in dict {
                let r = extractVideos(from: v)
                if !r.isEmpty { return r }
            }
        }
        if let arr = obj as? [Any] {
            for v in arr {
                let r = extractVideos(from: v)
                if !r.isEmpty { return r }
            }
        }
        return []
    }

    private static func dedupe(_ list: [CBVideo]) -> [CBVideo] {
        var seen = Set<String>()
        var out: [CBVideo] = []
        for v in list {
            if seen.contains(v.url) { continue }
            seen.insert(v.url)
            out.append(v)
        }
        return out
    }
}

// MARK: - ISP helper

enum ISPHelper {
    static func label(_ company: String) -> String {
        let c = company.lowercased()
        if c.isEmpty { return "غير معروف" }
        if c.contains("earthlink") || c.contains("earth link") || c.contains("iris") {
            return "ايرثلنك (Earthlink)"
        }
        if c.contains("jazeera") { return "الجزيرة (Al Jazeera)" }
        if c.contains("zain") { return "زين العراق" }
        if c.contains("asiacell") { return "آسياسيل" }
        if c.contains("korek") { return "كورك" }
        if c.contains("newroz") { return "نيو روز" }
        if c.contains("tishk") { return "تشك نت" }
        if c.contains("goran") { return "كوران نت" }
        if c.contains("starlink") { return "ستارلينك" }
        return company
    }

    static func isEarthlink(_ company: String) -> Bool {
        let c = company.lowercased()
        return c.contains("earthlink") || c.contains("earth link") || c.contains("iris")
    }

    static func isJazeera(_ company: String) -> Bool {
        company.lowercased().contains("jazeera")
    }
}
