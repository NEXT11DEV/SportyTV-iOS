import Foundation
import SwiftUI

/// إعدادات التحكم عن بُعد.
/// كل الحقول اختيارية — أي شي ما تكتبه يبقى على الافتراضي داخل التطبيق.
/// تتبدّل فوراً من لوحة المالك بدون تحديث التطبيق.
struct RemoteSettings: Codable {
    // الهوية
    var appName: String?
    var tagline: String?

    // الألوان
    var accent: String?
    var accent2: String?

    // الترتيب والتحديث
    var heroCount: Int?
    var refreshSeconds: Int?     // كل كم ثانية يعيد التطبيق جلب المكتبات
    var tickSeconds: Int?        // كل كم ثانية يسأل السيرفر عن التحديثات/الإعلانات
    var sectionsOrder: [String]? // ترتيب الأقسام (id)
    var hiddenSections: [String]?
    var sectionTitles: [String: String]?

    // المظهر
    var logoScale: Double?
    var channelsBig: Bool?
    var showRatings: Bool?
    var showCast: Bool?
    var showTrailer: Bool?

    // الميزات
    var downloadsEnabled: Bool?
    var searchEnabled: Bool?
    var sources: [String]?       // المكتبات المفعّلة: cinemaBox / cinemana / mismari / vodu

    // الترخيص والحجب
    var licenseRequired: Bool?
    var licenseTitle: String?
    var licenseText: String?
    var blockedTitle: String?
    var blockedText: String?
    var maintenanceText: String?

    // نصوص
    var homeTitle: String?
    var footerNote: String?

    // تحكم كامل عن بُعد بدون بناء جديد
    var introEnabled: Bool?
    var introSoundEnabled: Bool?
    var cinemanaBases: [String]?
    var ceeBases: [String]?
    var hiTVConfig: String?
    var mismariEmbedBase: String?
    var mismariEmbeds: [String]?
    var announcementURL: String?

    var refresh: TimeInterval {
        let v = refreshSeconds ?? 300
        return TimeInterval(max(45, min(3600, v)))
    }

    var tick: TimeInterval {
        let v = tickSeconds ?? 25
        return TimeInterval(max(10, min(600, v)))
    }
}

extension RemoteSettings {
    func enabledSourceSet() -> Set<MediaSource>? {
        guard let raw = sources, !raw.isEmpty else { return nil }
        var out: Set<MediaSource> = []
        for s in raw {
            if let m = MediaSource(rawValue: s) { out.insert(m) }
        }
        return out.isEmpty ? nil : out
    }
}
