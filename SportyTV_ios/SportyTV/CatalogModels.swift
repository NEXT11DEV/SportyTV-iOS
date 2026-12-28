import SwiftUI

enum MediaSource: String, CaseIterable, Identifiable, Codable, Sendable {
    case cinemaBox
    case cinemana
    case mismari
    case vodu
    case cee
    case hiTV

    var id: String { rawValue }

    /// اسم عرض موحّد — التطبيق مكتبة واحدة، أسماء المزوّدين ما تظهر للمستخدم.
    var title: String {
        return "مكتبة"
    }

    /// ترتيب الأفضلية الداخلي: المكتبة الرئيسية أولاً ثم البدائل.
    var priority: Int {
        switch self {
        case .hiTV: return 0
        case .cee: return 1
        case .cinemana: return 2
        case .mismari: return 3
        case .cinemaBox: return 4
        case .vodu: return 5
        }
    }

    var icon: String {
        switch self {
        case .cinemaBox: return "shippingbox.fill"
        case .cinemana: return "play.tv.fill"
        case .mismari: return "m.square.fill"
        case .vodu: return "v.square.fill"
        case .cee: return "c.square.fill"
        case .hiTV: return "h.square.fill"
        }
    }

    var color: Color {
        switch self {
        case .cinemaBox: return Color(red: 0.95, green: 0.26, blue: 0.32)
        case .cinemana: return Color(red: 0.16, green: 0.62, blue: 1.0)
        case .mismari: return Color(red: 0.62, green: 0.38, blue: 1.0)
        case .vodu: return Color(red: 0.16, green: 0.82, blue: 0.62)
        case .cee: return Color(red: 0.98, green: 0.55, blue: 0.14)
        case .hiTV: return Color(red: 0.72, green: 0.28, blue: 0.95)
        }
    }

    var note: String {
        switch self {
        case .vodu: return "محتوى محفوظ داخل التطبيق"
        default: return "محتوى متجدد"
        }
    }
}

struct CatalogItem: Identifiable, Hashable, Sendable {
    let key: String
    let source: MediaSource
    let rawID: String
    let title: String
    let year: Int?
    let rating: Double?
    let poster: String?
    let backdrop: String?
    let overview: String?
    let isSeries: Bool
    let genres: [String]

    var id: String { key }

    var ratingText: String? {
        guard let r = rating, r > 0 else { return nil }
        return String(format: "%.1f", r)
    }
}

struct CatalogSection: Identifiable, Sendable {
    let id: String
    let title: String
    let items: [CatalogItem]
}

struct EpisodeFile: Hashable, Codable {
    let url: String
    let quality: String?
}

struct MediaEpisode: Identifiable, Hashable {
    let id: String
    let number: Int
    let title: String
    let image: String?
    let duration: Double?
    let files: [EpisodeFile]

    var qualities: [String] {
        files.map { QualityOrder.label($0.quality) }
    }
}

struct PlaySource: Identifiable, Hashable {
    let id: String
    let label: String
    let rank: Int
    let url: String?
    let embed: String?
    let source: MediaSource
}

enum QualityOrder {
    static func rank(_ q: String?) -> Int {
        guard let q = q else { return 0 }
        let s = q.lowercased()
        if s.contains("2160") || s.contains("4k") { return 2160 }
        if s.contains("1440") { return 1440 }
        if s.contains("1080") || s.contains("full") { return 1080 }
        if s.contains("720") || s.contains("hd") { return 720 }
        if s.contains("480") { return 480 }
        if s.contains("360") { return 360 }
        if s.contains("240") { return 240 }
        return 100
    }

    static func label(_ q: String?) -> String {
        guard let q = q, !q.isEmpty else { return "تلقائي" }
        let r = rank(q)
        if r >= 2160 { return "4K" }
        if r >= 1440 { return "1440p" }
        if r >= 1080 { return "1080p" }
        if r >= 720 { return "720p" }
        if r >= 480 { return "480p" }
        if r >= 360 { return "360p" }
        if r >= 240 { return "240p" }
        return q
    }

    static func sort<T>(_ items: [T], quality: (T) -> String?) -> [T] {
        items.sorted { rank(quality($0)) > rank(quality($1)) }
    }
}
