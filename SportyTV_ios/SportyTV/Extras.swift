import Foundation
import SwiftUI

// MARK: - Models

struct ExtrasCast: Identifiable, Hashable {
    let id: Int
    let name: String
    let character: String?
    let photo: String?
}

struct ExtrasCrew: Identifiable, Hashable {
    let id: Int
    let name: String
    let job: String?
}

struct TitleExtras {
    var tmdbID: Int
    var isSeries: Bool
    var imdbID: String?
    var rating: Double?
    var votes: Int?
    var runtime: Int?
    var tagline: String?
    var overview: String?
    var genres: [String]
    var countries: [String]
    var cast: [ExtrasCast]
    var directors: [ExtrasCrew]
    var writers: [ExtrasCrew]
    var releaseDate: String?
}

struct PersonExtras {
    var id: Int
    var name: String
    var photo: String?
    var bio: String?
    var birthday: String?
    var place: String?
    var department: String?
    var movies: [CatalogItem]
    var series: [CatalogItem]

    var allWorks: [CatalogItem] {
        movies + series
    }
}

// MARK: - TMDB (through Mismari proxy)

enum TMDBAPI {
    static let base = "https://tv.mismari.com/api/"
    static let imgBase = "https://image.tmdb.org/t/p/w500"
    static let lang = "ar"

    static func json(_ path: String) async -> Any? {
        guard let url = URL(string: base + path) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 16
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return nil }
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    static func img(_ v: Any?) -> String? {
        guard let p = v as? String, !p.isEmpty else { return nil }
        if p.hasPrefix("http") { return p }
        return imgBase + p
    }

    static func int(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let d = v as? Double { return Int(d) }
        if let s = v as? String { return Int(s) }
        return nil
    }

    static func double(_ v: Any?) -> Double? {
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        if let s = v as? String { return Double(s) }
        return nil
    }

    static func string(_ v: Any?) -> String? {
        guard let s = v as? String else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    // MARK: Detail

    static func detail(tmdbID: Int, isSeries: Bool) async -> TitleExtras? {
        let kind = isSeries ? "tv" : "movie"
        guard let obj = await json("\(kind)/\(tmdbID)?lang=\(lang)") as? [String: Any] else { return nil }

        var genres: [String] = []
        if let gs = obj["genres"] as? [[String: Any]] {
            genres = gs.compactMap { $0["name"] as? String }
        }
        var countries: [String] = []
        if let cs = obj["production_countries"] as? [[String: Any]] {
            countries = cs.compactMap { $0["name"] as? String }
        }
        if countries.isEmpty, let cs = obj["origin_country"] as? [String] {
            countries = cs
        }

        var runtime: Int? = int(obj["runtime"])
        if runtime == nil, let arr = obj["episode_run_time"] as? [Any], let first = arr.first {
            runtime = int(first)
        }

        var cast: [ExtrasCast] = []
        var directors: [ExtrasCrew] = []
        var writers: [ExtrasCrew] = []

        if let credits = obj["credits"] as? [String: Any] {
            if let arr = credits["cast"] as? [[String: Any]] {
                var sorted = arr
                sorted.sort { (int($0["order"]) ?? 999) < (int($1["order"]) ?? 999) }
                cast = sorted.prefix(20).compactMap { c in
                    guard let id = int(c["id"]), let name = string(c["name"]) else { return nil }
                    return ExtrasCast(id: id, name: name, character: string(c["character"]), photo: img(c["profile_path"]))
                }
            }
            if let arr = credits["crew"] as? [[String: Any]] {
                var seenD = Set<Int>()
                var seenW = Set<Int>()
                for c in arr {
                    guard let id = int(c["id"]), let name = string(c["name"]) else { continue }
                    let job = string(c["job"]) ?? ""
                    if job == "Director", seenD.insert(id).inserted {
                        directors.append(ExtrasCrew(id: id, name: name, job: job))
                    }
                    if ["Writer", "Screenplay", "Story", "Screenstory", "Creator"].contains(job), seenW.insert(id).inserted {
                        writers.append(ExtrasCrew(id: id, name: name, job: job))
                    }
                }
            }
        }

        // المسلسلات: المنشئين موجودين بـ created_by
        if isSeries, let creators = obj["created_by"] as? [[String: Any]] {
            var seen = Set<Int>()
            for c in creators {
                guard let id = int(c["id"]), let name = string(c["name"]), seen.insert(id).inserted else { continue }
                directors.append(ExtrasCrew(id: id, name: name, job: "منشئ العمل"))
            }
        }

        return TitleExtras(
            tmdbID: tmdbID,
            isSeries: isSeries,
            imdbID: string(obj["imdb_id"]),
            rating: double(obj["vote_average"]),
            votes: int(obj["vote_count"]),
            runtime: runtime,
            tagline: string(obj["tagline"]),
            overview: string(obj["overview"]),
            genres: genres,
            countries: countries,
            cast: cast,
            directors: directors,
            writers: writers,
            releaseDate: isSeries ? string(obj["first_air_date"]) : string(obj["release_date"])
        )
    }

    // MARK: Person

    static func person(_ id: Int) async -> PersonExtras? {
        guard let obj = await json("person/\(id)?lang=\(lang)") as? [String: Any] else { return nil }
        let name = string(obj["name"]) ?? ""

        var movies: [CatalogItem] = []
        var series: [CatalogItem] = []

        func convert(_ raw: [[String: Any]], isSeries: Bool) -> [CatalogItem] {
            var out: [CatalogItem] = []
            var seen = Set<Int>()
            for d in raw {
                guard let tid = int(d["id"]), seen.insert(tid).inserted else { continue }
                let title = (string(d["title"]) ?? string(d["name"]) ?? string(d["original_title"]) ?? string(d["original_name"])) ?? ""
                if title.isEmpty { continue }
                let date = string(d["release_date"]) ?? string(d["first_air_date"]) ?? ""
                let year = Int(date.prefix(4))
                out.append(CatalogItem(
                    key: "ms-\(isSeries ? "tv" : "mv")-\(tid)",
                    source: .mismari,
                    rawID: "\(isSeries ? "tv" : "movie")-\(tid)",
                    title: title,
                    year: year,
                    rating: double(d["vote_average"]),
                    poster: img(d["poster_path"]),
                    backdrop: img(d["backdrop_path"]),
                    overview: string(d["overview"]),
                    isSeries: isSeries,
                    genres: []
                ))
            }
            return out
        }

        if let mc = obj["movie_credits"] as? [String: Any], let list = mc["cast"] as? [[String: Any]] {
            movies = convert(list, isSeries: false)
        }
        if let tc = obj["tv_credits"] as? [String: Any], let list = tc["cast"] as? [[String: Any]] {
            series = convert(list, isSeries: true)
        }

        // المرتبة: الأعمال اللي عليها صورة وتقييم أولاً
        let sorter: (CatalogItem, CatalogItem) -> Bool = { a, b in
            let sa = (a.poster == nil ? 0 : 1) * 10 + (a.rating == nil ? 0 : 1)
            let sb = (b.poster == nil ? 0 : 1) * 10 + (b.rating == nil ? 0 : 1)
            if sa != sb { return sa > sb }
            return (a.year ?? 0) > (b.year ?? 0)
        }
        movies.sort(by: sorter)
        series.sort(by: sorter)

        return PersonExtras(
            id: id,
            name: name,
            photo: img(obj["profile_path"]),
            bio: string(obj["biography"]),
            birthday: string(obj["birthday"]),
            place: string(obj["place_of_birth"]),
            department: string(obj["known_for_department"]),
            movies: Array(movies.prefix(60)),
            series: Array(series.prefix(60))
        )
    }

    // MARK: Resolve TMDB id from another source (by title + year)

    static func searchID(title: String, year: Int?, isSeries: Bool) async -> Int? {
        let q = title.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? title
        guard let obj = await json("search?q=\(q)&lang=\(lang)") as? [String: Any] else { return nil }
        let key = isSeries ? "tvShows" : "movies"
        guard let list = obj[key] as? [[String: Any]] else { return nil }

        func norm(_ s: String) -> String {
            return s.lowercased()
                .replacingOccurrences(of: "ال", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let needle = norm(title)
        var best: (id: Int, score: Int)? = nil
        for d in list {
            guard let id = int(d["id"]) else { continue }
            let names = [string(d["title"]), string(d["name"]), string(d["original_title"]), string(d["original_name"])].compactMap { $0 }
            let date = string(d["release_date"]) ?? string(d["first_air_date"]) ?? ""
            let y = Int(date.prefix(4))
            var score = 0
            for n in names {
                let nn = norm(n)
                if nn == needle { score = max(score, 10) }
                else if nn.contains(needle) || needle.contains(nn) { score = max(score, 6) }
            }
            if score == 0 { continue }
            if let year = year, let y = y {
                if abs(year - y) <= 1 { score += 4 }
                else { score -= 3 }
            }
            if (double(d["vote_average"]) ?? 0) > 0 { score += 1 }
            if best == nil || score > (best?.score ?? 0) {
                best = (id, score)
            }
        }
        return best?.id
    }
}

// MARK: - Cache layer

@MainActor
final class ExtrasService: ObservableObject {
    static let shared = ExtrasService()

    private var titleCache: [String: TitleExtras] = [:]
    private var personCache: [Int: PersonExtras] = [:]
    private var tmdbCache: [String: Int] = [:]
    private var failedKeys = Set<String>()

    /// يجيب تقييم IMDb + الوصف + طاقم العمل لأي عمل — أي مكتبة كانت.
    func extras(for item: CatalogItem) async -> TitleExtras? {
        if let c = titleCache[item.key] { return c }
        if failedKeys.contains(item.key) { return nil }

        var tmdbID: Int? = nil
        if item.source == .mismari {
            let digits = item.rawID.replacingOccurrences(of: "movie-", with: "")
                .replacingOccurrences(of: "tv-", with: "")
            tmdbID = Int(digits)
        } else if let cached = tmdbCache[item.key] {
            tmdbID = cached
        } else {
            tmdbID = await TMDBAPI.searchID(title: item.title, year: item.year, isSeries: item.isSeries)
            if let t = tmdbID { tmdbCache[item.key] = t }
        }

        guard let id = tmdbID, id > 0 else {
            failedKeys.insert(item.key)
            return nil
        }
        guard let ex = await TMDBAPI.detail(tmdbID: id, isSeries: item.isSeries) else {
            failedKeys.insert(item.key)
            return nil
        }
        titleCache[item.key] = ex
        return ex
    }

    func person(_ id: Int) async -> PersonExtras? {
        if let c = personCache[id] { return c }
        guard let p = await TMDBAPI.person(id) else { return nil }
        personCache[id] = p
        return p
    }
}
