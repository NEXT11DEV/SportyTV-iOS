import Foundation
import SwiftUI
import UIKit

// MARK: - تطبيع النص العربي (أساس البحث)

enum XTVText {

    private static let marks: [Character] = [
        "\u{064B}", "\u{064C}", "\u{064D}", "\u{064E}", "\u{064F}",
        "\u{0650}", "\u{0651}", "\u{0652}", "\u{0653}", "\u{0654}",
        "\u{0655}", "\u{0670}", "\u{0640}", "\u{06D6}", "\u{06D7}"
    ]

    private static let letters: [Character: Character] = [
        "أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا",
        "ى": "ي", "ئ": "ي", "ؤ": "و",
        "ة": "ه", "گ": "ك", "پ": "ب", "چ": "ج", "ڤ": "ف", "ژ": "ز"
    ]

    static func normalize(_ input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        s = String(s.filter { !marks.contains($0) })
        s = String(s.map { letters[$0] ?? $0 })
        while s.contains("  ") { s = s.replacingOccurrences(of: "  ", with: " ") }
        return s.trimmingCharacters(in: .whitespaces)
    }

    /// 100 = تطابق تام، 90 = يبدأ، 80 = كلمة تبدأ، 60 = يحتوي، 50 = كل الكلمات
    static func score(title: String, needle: String) -> Int {
        let n = normalize(needle)
        if n.isEmpty { return 0 }
        var t = normalize(title)
        if t.isEmpty { return 0 }
        if t == n { return 100 }
        if t.hasPrefix(n) { return 90 }
        for word in t.split(separator: " ") where word.hasPrefix(n) { return 80 }
        if t.contains(n) { return 60 }
        let parts = n.split(separator: " ").map(String.init)
        if parts.count > 1 {
            var hits = 0
            for p in parts where t.contains(p) { hits += 1 }
            if hits == parts.count { return 50 }
        }
        if t.hasPrefix("ال") {
            t = String(t.dropFirst(2))
            if t.hasPrefix(n) { return 70 }
            if t.contains(n) { return 45 }
        }
        return 0
    }

    static func matches(_ title: String, _ needle: String) -> Bool {
        score(title: title, needle: needle) > 0
    }

    /// ترميز آمن للاستعلام — يعالج العربي والأحرف الخاصة (السبب الرئيسي لتعطّل البحث).
    static func queryEncoded(_ input: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#%")
        return input.trimmingCharacters(in: .whitespacesAndNewlines)
            .addingPercentEncoding(withAllowedCharacters: allowed) ?? input
    }

    static func initials(_ title: String) -> String {
        let parts = title.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == ":" || $0 == "." })
        let letters = parts.compactMap { $0.first }.map(String.init)
        let s = letters.joined().prefix(2).uppercased()
        return s.isEmpty ? "؟" : String(s)
    }
}

// MARK: - تنقية الأسماء: التطبيق مكتبة واحدة بدون أسماء مزوّدين

enum XTVBrand {
    private static let tokens = [
        "سينما بوكس", "سينمانا", "مسماري", "فودو", "HI TV", "HiTV", "HITV", "hitv", "CEE", "Cee"
    ]

    static func clean(_ input: String) -> String {
        var s = input
        for t in tokens {
            s = s.replacingOccurrences(of: t, with: "")
        }
        s = s.replacingOccurrences(of: "  ", with: " ")
        while s.contains("  ") { s = s.replacingOccurrences(of: "  ", with: " ") }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        for tail in ["على", "من", "-", "|", ":", "،"] where s.hasSuffix(tail) {
            s = String(s.dropLast(tail.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s.isEmpty ? "مختارات" : s
    }
}

// MARK: - ترتيب ودمج نتائج البحث

enum XTVSearch {

    static func rank(_ items: [CatalogItem], needle: String) -> [CatalogItem] {
        var seen = Set<String>()
        var scored: [(CatalogItem, Int)] = []
        for it in items {
            if seen.contains(it.key) { continue }
            let s = XTVText.score(title: it.title, needle: needle)
            seen.insert(it.key)
            scored.append((it, s))
        }
        let strong = scored.filter { $0.1 > 0 }
        if strong.count >= 5 { scored = strong }
        scored.sort { a, b in
            // الأفضلية للمكتبة الرئيسية (المكتبة الأكبر) عند تقارب التطابق
            let sa = a.1 + (a.0.source == .hiTV ? 6 : 0)
            let sb = b.1 + (b.0.source == .hiTV ? 6 : 0)
            if sa != sb { return sa > sb }
            if a.1 != b.1 { return a.1 > b.1 }
            if a.0.source.priority != b.0.source.priority { return a.0.source.priority < b.0.source.priority }
            let pa = a.0.poster == nil ? 0 : 1
            let pb = b.0.poster == nil ? 0 : 1
            if pa != pb { return pa > pb }
            return (a.0.rating ?? 0) > (b.0.rating ?? 0)
        }
        // مكتبة واحدة موحدة: العمل نفسه ما يتكرر مرتين من مزوّدين مختلفين
        var seenTitle = Set<String>()
        var out: [CatalogItem] = []
        for it in scored.map({ $0.0 }) {
            let n = XTVText.normalize(it.title)
            if !n.isEmpty && !seenTitle.insert(n).inserted { continue }
            out.append(it)
        }
        return out
    }

    static func merge(_ base: [CatalogItem], _ extra: [CatalogItem], needle: String) -> [CatalogItem] {
        return rank(base + extra, needle: needle)
    }
}

// MARK: - مهلة صارمة: أي مصدر ما يرد خلال ثواني نتركه ونكمل

enum XTVTask {

    static func timeout<T: Sendable>(_ seconds: Double, _ op: @escaping @Sendable () async -> [T]) async -> [T] {
        await withTaskGroup(of: [T]?.self) { group in
            group.addTask { await op() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(1, seconds) * 1_000_000_000))
                return nil
            }
            for await first in group {
                group.cancelAll()
                if let value = first { return value }
            }
            return []
        }
    }
}

// MARK: - مهلة لأقسام الكتالوج (نفس فكرة XTVTask.timeout)

extension XTVTask {

    static func sections(_ seconds: Double, _ op: @escaping @Sendable () async -> [CatalogSection]) async -> [CatalogSection] {
        await withTaskGroup(of: [CatalogSection]?.self) { group in
            group.addTask { await op() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(1, seconds) * 1_000_000_000))
                return nil
            }
            for await first in group {
                group.cancelAll()
                if let value = first { return value }
            }
            return []
        }
    }
}

// MARK: - طلبات المصادر (خارج الـ main actor حتى ما تعلّق الواجهة)

enum XTVSources {

    static func cinemaBox(_ q: String) async -> [CatalogItem] {
        return (try? await CinemaBoxAPI.search(q)) ?? []
    }

    static func mismari(_ q: String) async -> [CatalogItem] {
        return await MismariAPI.search(q)
    }

    static func cinemana(_ q: String) async -> [CatalogItem] {
        return await CinemanaAPI.search(q, force: true)
    }

    static func cee(_ q: String) async -> [CatalogItem] {
        return await CeeAPI.search(q, force: true)
    }

    static func hiTV(_ q: String) async -> [CatalogItem] {
        return await HiTVAPI.search(q)
    }
}

// MARK: - حل ملصقات ناقصة (فودو وصور ميتة) عبر مسماري/TMDB

actor XTVPosterResolver {

    static let shared = XTVPosterResolver()

    private var cache: [String: String] = [:]
    private var missing = Set<String>()
    private var running = Set<String>()

    private static let tmdbBase = "https://image.tmdb.org/t/p/w500"

    func known(_ title: String) -> String? {
        return cache[XTVText.normalize(title)]
    }

    func poster(for title: String) async -> String? {
        let key = XTVText.normalize(title)
        if key.isEmpty { return nil }
        if let v = cache[key] { return v }
        if missing.contains(key) || running.contains(key) { return nil }
        running.insert(key)
        let found = await XTVPosterResolver.lookup(title)
        running.remove(key)
        if let f = found, !f.isEmpty {
            cache[key] = f
            return f
        }
        missing.insert(key)
        return nil
    }

    private static func lookup(_ title: String) async -> String? {
        guard let enc = title.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        guard let url = URL(string: "https://tv.mismari.com/api/search?q=\(enc)&lang=ar") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 9
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("ar,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return nil }
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 { return nil }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        var best: String? = nil
        var bestScore = 0
        for group in ["movies", "tvShows"] {
            guard let list = obj[group] as? [[String: Any]] else { continue }
            for d in list {
                guard let path = d["poster_path"] as? String, !path.isEmpty else { continue }
                let name = (d["title"] as? String) ?? (d["name"] as? String) ?? (d["original_title"] as? String) ?? (d["original_name"] as? String) ?? ""
                let s = XTVText.score(title: name, needle: title)
                if s > bestScore {
                    bestScore = s
                    best = path.hasPrefix("http") ? path : tmdbBase + path
                }
            }
            if bestScore >= 90 { break }
        }
        return best
    }
}

// MARK: - بدائل روابط البث (دعم كل الشبكات/السيرفرات)

enum XTVStream {

    static func variants(_ raw: String) -> [String] {
        let url = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return [] }
        var out: [String] = [url]

        if url.hasPrefix("http://"), let alt = URL(string: "https://" + String(url.dropFirst(7))) {
            out.append(alt.absoluteString)
        } else if url.hasPrefix("https://"), let alt = URL(string: "http://" + String(url.dropFirst(8))) {
            out.append(alt.absoluteString)
        }

        let swaps: [(String, String)] = [
            ("_fhd", "_hd"), ("_fhd", "_sd"), ("_fhd", ""),
            ("_hd", "_fhd"), ("_hd", "_sd"),
            ("_sd", "_hd"), ("_sd", "")
        ]
        let lower = url.lowercased()
        for (from, to) in swaps where lower.contains(from) {
            let alt = url.replacingOccurrences(of: from, with: to, options: [.caseInsensitive])
            if alt != url, !out.contains(alt) { out.append(alt) }
            if out.count >= 6 { break }
        }
        return out
    }
}

// MARK: - صورة مع بديل تلقائي + ملصق احتياطي

struct XTVImage: View {

    let urlString: String?
    let title: String
    var isSeries: Bool = false
    var corner: CGFloat = 0

    @State private var resolved: String? = nil
    @State private var triedFallback = false
    @State private var primaryFailed = false

    private var usable: String? {
        if primaryFailed { return resolved }
        if let s = XTVImage.sanitize(urlString) { return s }
        return resolved
    }

    var body: some View {
        ZStack {
            if let s = usable, let u = URL(string: s) {
                AsyncImage(url: u) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                    } else if phase.error != nil {
                        placeholder
                            .task {
                                primaryFailed = true
                                await resolvePosterIfNeeded(force: true)
                            }
                    } else {
                        Color.white.opacity(0.05).overlay(ProgressView().tint(Palette.faint))
                    }
                }
            } else {
                placeholder
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .task(id: title) { await resolvePosterIfNeeded() }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [Palette.accent.opacity(0.28), Color.black.opacity(0.65)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 6) {
                Text(XTVText.initials(title))
                    .font(.custom("Tajawal-ExtraBold", size: 26))
                    .foregroundColor(.white.opacity(0.92))
                Image(systemName: isSeries ? "tv" : "film")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.55))
            }
        }
    }

    private func resolvePosterIfNeeded(force: Bool = false) async {
        guard (force || usable == nil), !triedFallback, !title.isEmpty else { return }
        triedFallback = true
        if let p = await XTVPosterResolver.shared.poster(for: title) {
            resolved = p
        }
    }

    static func sanitize(_ raw: String?) -> String? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: s),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              url.host != nil else { return nil }
        if s.contains("tiktokcdnedge") { return nil }
        if s.contains("qq.tiktokcdn") { return nil }
        return s
    }
}

// MARK: - شعار فريق بشكل درع (للفرق بدون شعار رسمي)

struct XTVCrest: View {
    let letters: String
    var color: Color
    var size: CGFloat = 42

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [color.opacity(1.0), color.opacity(0.55)],
                        center: .topLeading,
                        startRadius: 2,
                        endRadius: size
                    )
                )
            Circle()
                .stroke(Color.white.opacity(0.35), lineWidth: max(1, size * 0.03))
                .padding(size * 0.07)
            Circle()
                .fill(Color.white.opacity(0.10))
                .frame(width: size * 0.52, height: size * 0.52)
            Text(letters)
                .font(.custom("Tajawal-ExtraBold", size: size * 0.30))
                .foregroundColor(.white)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
        .shadow(color: color.opacity(0.45), radius: size * 0.18, y: size * 0.07)
    }
}
