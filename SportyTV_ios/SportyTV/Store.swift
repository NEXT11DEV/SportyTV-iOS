import Foundation
import Combine
import UIKit

enum LicenseState: Equatable {
    case off        // الترخيص مو مفعّل من لوحة التحكم
    case ok
    case needsCode  // يحتاج كود تفعيل
}

@MainActor
final class AppStore: ObservableObject {
    @Published var config: AppConfig?
    @Published var channels: [Channel] = []
    @Published var matches: [MatchItem] = []
    @Published var titles: [MediaTitle] = []
    @Published var servers: [SourceServer] = []
    @Published var netMode: NetMode = .auto
    @Published var blocked: Bool = false
    @Published var loading: Bool = true
    @Published var errorText: String = ""

    // التحكم عن بعد
    @Published var remoteToken: Int = 0          // يتغير لما تتغير إعدادات التحكم
    @Published var reloadToken: String = ""      // يتغير لما المالك يطلب إعادة تحميل فورية
    @Published var lastSync: Date?

    // الترخيص
    @Published var licenseState: LicenseState = .off
    @Published var licenseBusy: Bool = false
    @Published var licenseError: String = ""

    // سلامة التطبيق
    @Published var tampered: Bool = false
    @Published var tamperReason: String = ""

    let appVersion = "2.4.0"

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var started = false
    private var tickCount = 0
    private var lastRemoteSignature = ""
    private var lastLicenseCheck: Date = .distantPast

    init() {
        if let raw = defaults.string(forKey: "sptv_net_mode"), let m = NetMode(rawValue: raw) {
            netMode = m
        }
    }

    // MARK: - Derived

    var remote: RemoteSettings { config?.data ?? RemoteSettings() }

    var appName: String { (remote.appName ?? "").isEmpty ? "XTV BOX" : (remote.appName ?? "XTV BOX") }
    var tagline: String { (remote.tagline ?? "").isEmpty ? "أفلام ومسلسلات ومباريات — بث مباشر" : (remote.tagline ?? "") }

    var mustUpdate: Bool {
        let min = (config?.minVersion ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if min.isEmpty { return false }
        return compareVersion(appVersion, min) < 0
    }

    var deviceId: String {
        if let v = Keychain.get("sptv_device_id"), !v.isEmpty {
            defaults.set(v, forKey: "sptv_device_id")
            return v
        }
        if let v = defaults.string(forKey: "sptv_device_id"), !v.isEmpty {
            Keychain.set(v, for: "sptv_device_id")
            return v
        }
        let v = "ios-" + UUID().uuidString.lowercased()
        Keychain.set(v, for: "sptv_device_id")
        defaults.set(v, forKey: "sptv_device_id")
        return v
    }

    // MARK: - Lifecycle

    func start() {
        guard !started else { return }
        started = true
        checkIntegrity()
        Task { await bootstrap() }
        scheduleTimer()
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let interval = max(10, remote.tick)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.tick()
            }
        }
    }

    func becameActive() async {
        checkIntegrity()
        await refreshConfig()
        await refreshContent()
        await ensureDevice()
        await refreshLicense(force: true)
    }

    private func checkIntegrity() {
        #if DEBUG
        tampered = false
        tamperReason = ""
        #else
        let reason = Integrity.tamperReason()
        tamperReason = reason ?? ""
        tampered = reason != nil
        #endif
    }

    func compareVersion(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        let n = max(pa.count, pb.count)
        for i in 0..<n {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y ? 1 : -1 }
        }
        return 0
    }

    func refresh() async {
        await refreshConfig()
        await refreshContent()
        await ensureDevice()
        await refreshLicense(force: true)
    }

    private func bootstrap() async {
        await refreshConfig()
        await refreshContent()
        await ensureDevice()
        await refreshLicense(force: true)
        loading = false
    }

    private func tick() async {
        tickCount += 1
        await refreshConfig()
        await ensureDevice()
        if tickCount % 2 == 0 {
            await refreshLive()
        }
        await refreshLicense(force: false)

        if let stamp = config?.reloadAt, !stamp.isEmpty {
            if stamp != reloadToken {
                reloadToken = stamp
            }
        }
    }

    // MARK: - Config (التحكم عن بعد)

    private func refreshConfig() async {
        let enc = "key='main'".addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "key%3D%27main%27"
        do {
            let res: ListResponse<AppConfig> = try await API.get("/api/collections/appconfig/records?perPage=1&filter=\(enc)")
            if let c = res.items.first {
                if defaults.string(forKey: "sptv_reload_seen") == nil {
                    defaults.set(c.reloadAt ?? "", forKey: "sptv_reload_seen")
                }
                applyConfig(c)
            }
        } catch {
            // keep the old config
        }
    }

    private func applyConfig(_ c: AppConfig) {
        let oldStamp = config?.reloadAt ?? ""
        let oldInterval = remote.tick
        config = c

        if let d = c.data {
            Palette.apply(accentHex: d.accent, accent2Hex: d.accent2)
        }

        let sig = signature(of: c)
        if sig != lastRemoteSignature {
            lastRemoteSignature = sig
            remoteToken += 1
            scheduleTimer()
            Task { await refreshLicense(force: true) }
        }
        if oldInterval != remote.tick {
            scheduleTimer()
        }
        if oldStamp != (c.reloadAt ?? "") && !(c.reloadAt ?? "").isEmpty {
            reloadToken = c.reloadAt ?? ""
        }
        lastSync = Date()
    }

    private func signature(of c: AppConfig) -> String {
        var parts: [String] = []
        parts.append(c.appOn == false ? "0" : "1")
        parts.append(c.announcement ?? "")
        parts.append(c.maintenanceText ?? "")
        parts.append(c.minVersion ?? "")
        parts.append(c.latestVersion ?? "")
        if let d = c.data, let raw = try? JSONEncoder().encode(d) {
            parts.append(String(data: raw, encoding: .utf8) ?? "")
        }
        return parts.joined(separator: "|")
    }

    // MARK: - Content

    private func refreshContent() async {
        await refreshLive()
        await refreshMedia()
    }

    private func refreshLive() async {
        do {
            let ch: ListResponse<Channel> = try await API.get("/api/collections/channels/records?perPage=500&sort=sort")
            if !ch.items.isEmpty {
                channels = ch.items
                errorText = ""
            }
        } catch {
            if channels.isEmpty {
                errorText = "تعذّر تحميل البيانات. تأكد من الاتصال وحاول مرة ثانية."
            }
        }
        do {
            let m: ListResponse<MatchItem> = try await API.get("/api/collections/matches/records?perPage=300&sort=kickoff")
            matches = m.items
        } catch {
            // keep old
        }
        lastSync = Date()
    }

    private func refreshMedia() async {
        do {
            let sr: ListResponse<SourceServer> = try await API.get("/api/collections/sources/records?perPage=100&sort=priority")
            servers = sr.items
        } catch {
            // keep old
        }
        var out: [MediaTitle] = []
        var page = 1
        while page <= 20 {
            do {
                let r: ListResponse<MediaTitle> = try await API.get("/api/collections/titles/records?perPage=100&page=\(page)&sort=sort")
                out.append(contentsOf: r.items)
                if page >= (r.totalPages ?? 1) { break }
                page += 1
            } catch {
                break
            }
        }
        if !out.isEmpty || titles.isEmpty {
            titles = out
        }
    }

    // MARK: - Net mode

    func setNetMode(_ m: NetMode) {
        netMode = m
        defaults.set(m.rawValue, forKey: "sptv_net_mode")
    }

    func resolveSources(_ list: [StreamSource]) -> [StreamSource] {
        let valid = list.filter { !$0.url.isEmpty }
        if netMode == .auto { return valid }
        let keep = valid.filter { s in
            let n = s.network ?? ""
            return n.isEmpty || n == "all" || n == netMode.rawValue
        }
        let base = keep.isEmpty ? valid : keep
        return base.sorted { a, b in
            rank(a) < rank(b)
        }
    }

    private func rank(_ s: StreamSource) -> Int {
        let n = s.network ?? ""
        if n == netMode.rawValue { return 0 }
        if n.isEmpty || n == "all" { return 1 }
        return 2
    }

    private func serverUrl(_ srv: SourceServer, _ title: MediaTitle) -> String {
        guard let base = srv.baseUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !base.isEmpty else { return "" }
        var url = base
        var tpl = (srv.pathTemplate ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !tpl.isEmpty {
            let vars: [String: String] = [
                "id": title.id,
                "tmdbId": title.tmdbId ?? "",
                "title": title.titleEn ?? title.titleAr ?? "",
                "titleAr": title.titleAr ?? "",
                "year": "\(Int(title.year ?? 0))",
            ]
            for (k, v) in vars {
                tpl = tpl.replacingOccurrences(of: "{\(k)}", with: v)
            }
            if tpl.hasPrefix("http://") || tpl.hasPrefix("https://") {
                url = tpl
            } else {
                while url.hasSuffix("/") { url.removeLast() }
                var p = tpl
                while p.hasPrefix("/") { p.removeFirst() }
                url = url + "/" + p
            }
        }
        if let key = srv.apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
            let sep = url.contains("?") ? "&" : "?"
            let enc = key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? key
            url = url + sep + "key=" + enc
        }
        return url
    }

    func titleSources(_ title: MediaTitle, stream: StreamInfo?) -> [StreamSource] {
        let direct = resolveSources((stream ?? title.stream)?.sources ?? [])
        if !direct.isEmpty { return direct }
        let kind = title.kind == "series" ? "series" : "movies"
        let active = servers.filter { s in
            guard s.enabled != false else { return false }
            let k = s.kind ?? "all"
            return k == kind || k == "all"
        }
        let filtered: [SourceServer]
        if netMode == .auto {
            filtered = active
        } else {
            let m = active.filter { s in
                let n = s.network ?? ""
                return n.isEmpty || n == "all" || n == netMode.rawValue
            }
            filtered = m.isEmpty ? active : m
        }
        let sorted = filtered.sorted { ($0.priority ?? 99) < ($1.priority ?? 99) }
        return sorted.compactMap { srv in
            let u = serverUrl(srv, title)
            if u.isEmpty { return nil }
            return StreamSource(label: srv.name ?? "مصدر", type: "hls", url: u, network: srv.network)
        }
    }

    // MARK: - Device

    private func ensureDevice() async {
        let recKey = "sptv_device_rec_id"
        if let recId = defaults.string(forKey: recKey) {
            do {
                let rec: DeviceRecord = try await API.get("/api/collections/devices/records/\(recId)")
                blocked = rec.blocked ?? false
                let _: DeviceRecord? = try? await API.send("PATCH", "/api/collections/devices/records/\(recId)", body: [
                    "lastSeen": isoNow(),
                    "appVersion": appVersion,
                ])
                return
            } catch {
                defaults.removeObject(forKey: recKey)
            }
        }
        let body: [String: Any] = [
            "deviceId": deviceId,
            "platform": "ios",
            "model": UIDevice.current.model,
            "appVersion": appVersion,
            "lastSeen": isoNow(),
            "blocked": false,
            "note": "",
        ]
        let rec: DeviceRecord? = try? await API.send("POST", "/api/collections/devices/records", body: body)
        if let rec = rec {
            defaults.set(rec.id, forKey: recKey)
            blocked = rec.blocked ?? false
        }
    }

    // MARK: - License (ربط النسخة بجهاز واحد)

    func refreshLicense(force: Bool) async {
        let required = remote.licenseRequired ?? false
        if !required {
            licenseState = .off
            return
        }
        let code = (Keychain.get("sptv_lic") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if code.isEmpty {
            licenseState = .needsCode
            return
        }
        if !force, licenseState == .ok, Date().timeIntervalSince(lastLicenseCheck) < 240 {
            return
        }
        lastLicenseCheck = Date()

        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
        let safeCode = String(code.unicodeScalars.filter { allowed.contains($0) })
        guard safeCode == code, !safeCode.isEmpty else {
            licenseError = "صيغة كود التفعيل غير صالحة"
            licenseState = .needsCode
            return
        }
        let filter = "code='\(safeCode)'"
        let enc = filter.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? filter
        do {
            let res = try await API.raw("GET", "/api/collections/licenses/records?perPage=1&filter=\(enc)")
            guard let items = res["items"] as? [[String: Any]], let rec = items.first else {
                licenseError = "كود التفعيل غير صحيح"
                licenseState = .needsCode
                return
            }

            if (rec["active"] as? Bool) == false {
                licenseError = "هذا الترخيص موقوف — تواصل مع المالك"
                licenseState = .needsCode
                return
            }
            if let exp = rec["expiresAt"] as? String, !exp.isEmpty, let d = parseISODate(exp), d < Date() {
                licenseError = "انتهت صلاحية هذا الترخيص"
                licenseState = .needsCode
                return
            }

            let recId = (rec["id"] as? String) ?? ""
            let recDevice = (rec["deviceId"] as? String) ?? ""
            let myDevice = deviceId

            if recDevice.isEmpty {
                let body: [String: Any] = [
                    "deviceId": myDevice,
                    "deviceName": UIDevice.current.name,
                    "activatedAt": isoNow(),
                ]
                do {
                    let patched = try await API.raw("PATCH", "/api/collections/licenses/records/\(recId)", body: body)
                    let boundDevice = (patched["deviceId"] as? String) ?? ""
                    if boundDevice == myDevice {
                        licenseState = .ok
                        licenseError = ""
                    } else {
                        licenseError = "تعذّر ربط الكود بهذا الجهاز — حاول مرة ثانية"
                        licenseState = .needsCode
                    }
                } catch {
                    licenseError = "هذا الكود غير متاح أو مستخدم على جهاز ثاني"
                    licenseState = .needsCode
                }
            } else if recDevice == myDevice {
                licenseState = .ok
                licenseError = ""
            } else {
                licenseError = "هذا الكود مستخدم على جهاز ثاني"
                licenseState = .needsCode
            }
        } catch {
            // مشكلة شبكة: إذا كان مفعّل من قبل نكمّل، وإلا نطلب الكود
            if licenseState != .ok {
                licenseState = .needsCode
                licenseError = "تعذّر التحقق من الترخيص — تحقق من اتصالك"
            }
        }
    }

    func activate(code raw: String) async {
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard code.count >= 4 else {
            licenseError = "اكتب كود صحيح"
            return
        }
        licenseBusy = true
        licenseError = ""
        Keychain.set(code, for: "sptv_lic")
        lastLicenseCheck = .distantPast
        await refreshLicense(force: true)
        if licenseState != .ok {
            Keychain.remove("sptv_lic")
        }
        licenseBusy = false
    }

    // MARK: - Helpers

    private func isoNow() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }

    private func parseISODate(_ s: String) -> Date? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: s) { return d }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        if let d = f2.date(from: s) { return d }
        let f3 = DateFormatter()
        f3.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS'Z'"
        f3.timeZone = TimeZone(identifier: "UTC")
        return f3.date(from: s)
    }
}
