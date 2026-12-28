import Foundation

struct StreamSource: Codable, Hashable {
    let label: String?
    let type: String?
    let url: String
    let network: String?
}

struct StreamInfo: Codable, Hashable {
    let available: Bool?
    let kind: String?
    let sources: [StreamSource]?
}

struct NowInfo: Codable {
    let title: String?
    let start: String?
    let end: String?
    let place: String?
}

struct Channel: Codable, Identifiable {
    let id: String
    let chanId: String
    let name: String
    let quality: String?
    let color: String?
    let logo: String?
    let groupName: String?
    let status: String?
    let stream: StreamInfo?
    let now: NowInfo?
    let sort: Double?

    var sources: [StreamSource] {
        (stream?.sources ?? []).filter { !$0.url.isEmpty }
    }
}

struct MatchEvent: Codable, Hashable {
    let minute: Int?
    let player: String?
    let side: String?
    let type: String?
}

struct MatchItem: Codable, Identifiable {
    let id: String
    let matchId: String?
    let leagueName: String?
    let leagueColor: String?
    let groupName: String?
    let round: Int?
    let kickoff: String?
    let status: String?
    let minute: Int?
    let homeName: String?
    let homeShort: String?
    let homeColor: String?
    let awayName: String?
    let awayShort: String?
    let awayColor: String?
    let scoreHome: Int?
    let scoreAway: Int?
    let venue: String?
    let stream: StreamInfo?
    let leagueCity: String?
    let events: [MatchEvent]?

    var eventList: [MatchEvent] { events ?? [] }
}

struct AppConfig: Codable {
    let id: String
    let key: String?
    let appOn: Bool?
    let maintenanceText: String?
    let announcement: String?
    let minVersion: String?
    let latestVersion: String?
    let updateUrl: String?
    let reloadAt: String?
    let data: RemoteSettings?

    enum CodingKeys: String, CodingKey {
        case id, key, appOn, maintenanceText, announcement
        case minVersion, latestVersion, updateUrl, reloadAt, data
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        key = try? c.decodeIfPresent(String.self, forKey: .key)
        appOn = try? c.decodeIfPresent(Bool.self, forKey: .appOn)
        maintenanceText = try? c.decodeIfPresent(String.self, forKey: .maintenanceText)
        announcement = try? c.decodeIfPresent(String.self, forKey: .announcement)
        minVersion = try? c.decodeIfPresent(String.self, forKey: .minVersion)
        latestVersion = try? c.decodeIfPresent(String.self, forKey: .latestVersion)
        updateUrl = try? c.decodeIfPresent(String.self, forKey: .updateUrl)
        reloadAt = try? c.decodeIfPresent(String.self, forKey: .reloadAt)
        // لو حقول التحكم عن بعد تغيّر شكلها، ما نكسر باقي الإعدادات
        data = try? c.decodeIfPresent(RemoteSettings.self, forKey: .data)
    }
}

/// سجل ترخيص — كل كود مربوط بجهاز واحد.
struct LicenseRecord: Codable {
    let id: String
    let code: String?
    let deviceId: String?
    let deviceName: String?
    let active: Bool?
    let expiresAt: String?
    let note: String?
}

struct DeviceRecord: Codable {
    let id: String
    let deviceId: String?
    let platform: String?
    let model: String?
    let appVersion: String?
    let lastSeen: String?
    let blocked: Bool?
    let note: String?
}

struct ListResponse<T: Codable>: Codable {
    let items: [T]
    let totalItems: Int?
    let totalPages: Int?
}


struct EpisodeInfo: Codable, Hashable {
    let episode: Double?
    let title: String?
    let overview: String?
    let still: String?
    let duration: Double?
    let stream: StreamInfo?
}

struct SeasonInfo: Codable, Hashable {
    let season: Double?
    let name: String?
    let episodes: [EpisodeInfo]?
}

struct MediaTitle: Codable, Identifiable {
    let id: String
    let kind: String?
    let titleAr: String?
    let titleEn: String?
    let year: Double?
    let poster: String?
    let backdrop: String?
    let overview: String?
    let rating: Double?
    let genres: String?
    let duration: Double?
    let tmdbId: String?
    let seasons: [SeasonInfo]?
    let stream: StreamInfo?
    let featured: Bool?
    let sort: Double?
}

struct SourceServer: Codable, Identifiable {
    let id: String
    let name: String?
    let kind: String?
    let network: String?
    let baseUrl: String?
    let apiKey: String?
    let pathTemplate: String?
    let format: String?
    let priority: Double?
    let enabled: Bool?
    let note: String?
}

enum NetMode: String, CaseIterable, Identifiable {
    case auto = "auto"
    case irislink = "irislink"
    case aljazeera = "aljazeera"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "تلقائي"
        case .irislink: return "Irislink"
        case .aljazeera: return "الجزيرة"
        }
    }
}
