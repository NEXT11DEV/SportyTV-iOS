import Foundation
import SwiftUI

@MainActor
final class CatalogService: ObservableObject {
    @Published var sections: [CatalogSection] = []
    @Published var hero: [CatalogItem] = []
    @Published var loading = false
    @Published var errorText = ""
    @Published var enabledSources: Set<MediaSource> = Set(MediaSource.allCases)
    @Published var loadedOnce = false
    @Published var lastSync: Date? = nil
    @Published var syncing = false

    private var cinemanaOK: Bool? = nil
    private var didProbe = false
    @Published var sourceHealth: [MediaSource: Bool] = [:]
    @Published var bestSource: MediaSource? = nil
    private var autoTask: Task<Void, Never>? = nil
    private var remoteSettings: RemoteSettings? = nil

    var heroLimit: Int { max(3, min(12, remoteSettings?.heroCount ?? 8)) }

    func isEnabled(_ s: MediaSource) -> Bool {
        enabledSources.contains(s)
    }

    func toggle(_ s: MediaSource) {
        if enabledSources.contains(s) {
            enabledSources.remove(s)
        } else {
            enabledSources.insert(s)
        }
    }

    // MARK: - Remote

    func applyRemote(_ r: RemoteSettings?) {
        remoteSettings = r
        if let set = r?.enabledSourceSet() {
            // المكتبة الرئيسية تبقى مفعّلة دائماً — أسماء المزوّدين ما تظهر للمستخدم
            enabledSources = set.union([.hiTV])
        }
        CinemanaAPI.applyBases(r?.cinemanaBases)
        CeeAPI.applyBases(r?.ceeBases)
        HiTVAPI.applyConfig(r?.hiTVConfig)
        MismariAPI.applyEmbedBase(r?.mismariEmbedBase)
        MismariAPI.applyEmbedBases(r?.mismariEmbeds)
        startAuto(interval: r?.refresh ?? 300)
        Task { await load(force: true) }
    }

    func startAuto(interval: TimeInterval) {
        autoTask?.cancel()
        let seconds = max(45, min(3600, interval))
        autoTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                if Task.isCancelled { break }
                await self?.load(force: true)
            }
        }
    }

    // MARK: - Load

    func load(force: Bool = false) async {
        if loading { return }
        if loadedOnce && !force { return }
        if !didProbe && remoteSettings?.sources == nil {
            didProbe = true
            await autoProbeSources()
        }
        loading = true
        syncing = true
        errorText = ""
        enabledSources.insert(.hiTV)

        async let cbTask: [CatalogSection] = fetchCB()
        async let msTask: [CatalogSection] = fetchMismari()
        let cb = await cbTask
        let ms = await msTask

        var cn: [CatalogSection] = []
        if enabledSources.contains(.cinemana) {
            if force || cinemanaOK == nil || cinemanaOK == false {
                cinemanaOK = await CinemanaAPI.reachable()
            }
            if cinemanaOK == true {
                cn = await CinemanaAPI.homeRaw()
            }
        }

        let vd = enabledSources.contains(.vodu) ? VoduCatalog.sections() : []
        var ce: [CatalogSection] = []
        if enabledSources.contains(.cee) {
            ce = await XTVTask.sections(12) { await CeeAPI.loadHome() }
        }

        var ht: [CatalogSection] = []
        if enabledSources.contains(.hiTV) && (sourceHealth[.hiTV] ?? true) {
            ht = await XTVTask.sections(14) { await HiTVAPI.homeRaw() }
        }

        var merged: [CatalogSection] = []
        // المكتبة الرئيسية أولاً (الأكبر والأشمل)، وبعدها البدائل
        merged.append(contentsOf: ht)
        merged.append(contentsOf: ce)
        merged.append(contentsOf: cn)
        merged.append(contentsOf: cb)
        merged.append(contentsOf: ms)
        merged.append(contentsOf: vd)

        var heroItems: [CatalogItem] = []
        if let hh = ht.first {
            heroItems.append(contentsOf: hh.items.prefix(8))
        }
        if let hh2 = ht.dropFirst().first {
            heroItems.append(contentsOf: hh2.items.prefix(4))
        }
        if let featured = cb.first(where: { $0.id.contains("featured") }) {
            heroItems.append(contentsOf: featured.items.prefix(4))
        }
        if let tr = ms.first(where: { $0.id == "ms-trending" }) {
            heroItems.append(contentsOf: tr.items.prefix(4))
        }
        if let cf = ce.first(where: { $0.id == "cee-featured" }) ?? ce.first {
            heroItems.append(contentsOf: cf.items.prefix(4))
        }
        if let vh = vd.first(where: { $0.id == "vd-hero" }) {
            heroItems.append(contentsOf: vh.items.prefix(4))
        }
        if heroItems.count < 6, let cnFirst = cn.first {
            heroItems.append(contentsOf: cnFirst.items.prefix(4))
        }
        if heroItems.isEmpty, let first = merged.first {
            heroItems = Array(first.items.prefix(6))
        }

        merged = merged.map { CatalogSection(id: $0.id, title: XTVBrand.clean($0.title), items: $0.items) }
        merged = applySectionPrefs(merged)
        heroItems = dedupe(heroItems)

        sections = merged
        hero = Array(heroItems.prefix(heroLimit))
        loading = false
        syncing = false
        loadedOnce = true
        lastSync = Date()
        if merged.isEmpty {
            errorText = "ما وصلنا للمحتوى — تأكد من اتصالك وجرّب مرة ثانية."
        }
    }

    private func dedupe(_ items: [CatalogItem]) -> [CatalogItem] {
        var seen = Set<String>()
        var out: [CatalogItem] = []
        for it in items where seen.insert(it.key).inserted {
            out.append(it)
        }
        return out
    }

    private func applySectionPrefs(_ input: [CatalogSection]) -> [CatalogSection] {
        var list = input
        let r = remoteSettings
        if let hidden = r?.hiddenSections, !hidden.isEmpty {
            list.removeAll { hidden.contains($0.id) }
        }
        if let titles = r?.sectionTitles, !titles.isEmpty {
            list = list.map { sec in
                if let t = titles[sec.id], !t.isEmpty {
                    return CatalogSection(id: sec.id, title: t, items: sec.items)
                }
                return sec
            }
        }
        if let order = r?.sectionsOrder, !order.isEmpty {
            list.sort { a, b in
                let ia = order.firstIndex(of: a.id) ?? 999
                let ib = order.firstIndex(of: b.id) ?? 999
                return ia < ib
            }
        }
        return list
    }

    private func fetchCB() async -> [CatalogSection] {
        guard enabledSources.contains(.cinemaBox) else { return [] }
        return (try? await CinemaBoxAPI.homeRaw()) ?? []
    }

    private func fetchMismari() async -> [CatalogSection] {
        guard enabledSources.contains(.mismari) else { return [] }
        return await MismariAPI.homeRaw()
    }

    /// فحص تلقائي: يجرب كل مزوّد من جهاز المستخدم نفسه ويشغّل الشغّال لحاله.
    /// الأفضلية للمكتبة الرئيسية (HI TV) لأنها الأكبر وتشتغل على كل الشبكات،
    /// وبعدها البدائل بالترتيب الداخلي.
    @MainActor
    @discardableResult
    func autoProbeSources(force: Bool = false) async -> Set<MediaSource> {
        async let msOK = MismariAPI.reachable()
        async let cnOK = CinemanaAPI.reachable()
        async let ceOK = CeeAPI.reachable()
        async let htOK = HiTVAPI.reachable()
        var health: [MediaSource: Bool] = [:]
        health[.mismari] = await msOK
        health[.cinemana] = await cnOK
        health[.cee] = await ceOK
        health[.hiTV] = await htOK
        health[.vodu] = true
        health[.cinemaBox] = ((try? await CinemaBoxAPI.homeRaw())?.isEmpty == false)
        sourceHealth = health
        let ok = Set(health.filter { $0.value }.keys)
        bestSource = ok.sorted { $0.priority < $1.priority }.first
        if ok.isEmpty { return [] }
        enabledSources = ok.union([.hiTV])
        return ok
    }

    // MARK: - Search (نتائج تطلع أول بأول + بحث محلي فوري)

    /// بحث فوري داخل اللي محمّل عندنا أصلاً (بدون نت) — يطلع باللحظة
    func localSearch(_ q: String) -> [CatalogItem] {
        let needle = XTVText.normalize(q)
        guard !needle.isEmpty else { return [] }
        var pool: [CatalogItem] = []
        pool.append(contentsOf: hero)
        for sec in sections {
            pool.append(contentsOf: sec.items)
        }
        return XTVSearch.rank(pool, needle: needle)
    }

    /// المكتبة الرئيسية أولاً ثم البدائل — بترتيب الأفضلية الداخلي.
    private func searchTargets() -> [MediaSource] {
        var list = MediaSource.allCases
            .filter { $0 != .vodu }
            .filter { $0 == .hiTV || enabledSources.contains($0) }
        list.sort { $0.priority < $1.priority }
        return list
    }

    /// بحث مزوّد واحد (خارج الـ main actor) مع مهلة صارمة.
    nonisolated static func searchOne(_ s: MediaSource, _ q: String) async -> [CatalogItem] {
        switch s {
        case .cinemaBox:
            return await XTVTask.timeout(12) { await XTVSources.cinemaBox(q) }
        case .mismari:
            return await XTVTask.timeout(12) { await XTVSources.mismari(q) }
        case .cinemana:
            return await XTVTask.timeout(14) { await XTVSources.cinemana(q) }
        case .cee:
            return await XTVTask.timeout(14) { await XTVSources.cee(q) }
        case .hiTV:
            return await XTVTask.timeout(10) { await XTVSources.hiTV(q) }
        case .vodu:
            return VoduCatalog.search(q)
        }
    }

    private func runSearch(
        _ sources: [MediaSource],
        q: String,
        needle: String,
        base: [CatalogItem],
        onPartial: @escaping ([CatalogItem]) -> Void
    ) async -> (items: [CatalogItem], used: Set<MediaSource>) {
        var acc = base
        var used = Set<MediaSource>()
        await withTaskGroup(of: (MediaSource, [CatalogItem]).self) { group in
            for s in sources {
                group.addTask { (s, await CatalogService.searchOne(s, q)) }
            }
            for await (s, part) in group {
                if Task.isCancelled {
                    group.cancelAll()
                    break
                }
                used.insert(s)
                if part.isEmpty { continue }
                acc = XTVSearch.merge(acc, part, needle: needle)
                onPartial(acc)
            }
        }
        return (acc, used)
    }

    /// بحث بكل المكتبات: المحلي فوراً، والمكتبة الرئيسية أول، والباقي ينضاف أول ما يرد.
    /// وإذا العمل مو موجود: التطبيق يفحص الشبكة من جديد لحاله ويدوّر عند أي مزوّد شغّال.
    func searchStreaming(_ q: String, onPartial: @escaping ([CatalogItem]) -> Void) async {
        let needle = XTVText.normalize(q)
        guard !needle.isEmpty else {
            onPartial([])
            return
        }

        var acc = localSearch(q)
        if !acc.isEmpty { onPartial(acc) }

        if enabledSources.contains(.vodu) {
            let vd = VoduCatalog.search(q)
            if !vd.isEmpty {
                acc = XTVSearch.merge(acc, vd, needle: needle)
                onPartial(acc)
            }
        }

        var queried = Set<MediaSource>()
        let first = await runSearch(searchTargets(), q: q, needle: needle, base: acc, onPartial: onPartial)
        acc = first.items
        queried.formUnion(first.used)

        // ما طلع شي؟ نفحص الشبكة لحاله ونجرّب أي مزوّد شغّال ما جرّبناه بعد
        if acc.isEmpty {
            let working = await autoProbeSources(force: true)
            let extra = working.filter { !queried.contains($0) && $0 != .vodu }
                .sorted { $0.priority < $1.priority }
            if !extra.isEmpty {
                let second = await runSearch(extra, q: q, needle: needle, base: acc, onPartial: onPartial)
                acc = second.items
                queried.formUnion(second.used)
            }
            if acc.isEmpty && !working.isEmpty {
                let retry = working.filter { $0 != .vodu }.sorted { $0.priority < $1.priority }
                if !retry.isEmpty {
                    let third = await runSearch(retry, q: q, needle: needle, base: [], onPartial: onPartial)
                    acc = third.items
                }
            }
        }
    }

    /// نسخة ترجع النتيجة النهائية (لمن يحتاج قائمة كاملة)
    func search(_ q: String) async -> [CatalogItem] {
        var out: [CatalogItem] = []
        await searchStreaming(q) { partial in
            out = partial
        }
        return out
    }

    // MARK: - Episodes

    func episodes(for item: CatalogItem) async -> [MediaEpisode] {
        switch item.source {
        case .cinemaBox:
            let id = Int(item.rawID) ?? 0
            guard id > 0 else { return [] }
            let resp = try? await CinemaBoxAPI.show(id: id)
            return await CinemaBoxAPI.episodes(showID: id, info: resp?.postInfo)
        case .mismari:
            guard item.isSeries else { return [] }
            let id = Int(item.rawID.replacingOccurrences(of: "tv-", with: "")) ?? 0
            guard id > 0 else { return [] }
            return await MismariAPI.episodes(tmdbID: id)
        case .cinemana:
            return await CinemanaAPI.episodes(videoID: item.rawID)
        case .cee:
            return await CeeAPI.episodes(videoID: item.rawID)
        case .hiTV:
            return await HiTVAPI.episodes(rawID: item.rawID)
        case .vodu:
            return []
        }
    }

    // MARK: - Playback sources

    func sources(for item: CatalogItem, episode: MediaEpisode?) async -> [PlaySource] {
        switch item.source {
        case .cinemaBox:
            var eps = episode.map { [$0] } ?? []
            if eps.isEmpty {
                eps = await episodes(for: item)
            }
            let target = eps.first
            let files = target?.files ?? []
            var list: [PlaySource] = []
            for f in files {
                let q = f.quality
                list.append(PlaySource(
                    id: f.url,
                    label: QualityOrder.label(q),
                    rank: QualityOrder.rank(q),
                    url: f.url,
                    embed: nil,
                    source: .cinemaBox
                ))
            }
            list.sort { $0.rank > $1.rank }
            return list
        case .mismari:
            var direct: [PlaySource] = []
            // نحل مشكلة مسماري جذرياً: نجيب بث مباشر من CinemaBox / Cinemana / CEE أولاً
            let alts = await findElsewhere(title: item.title)
            for alt in alts where alt.source != .mismari {
                var matchedEp: MediaEpisode? = nil
                if item.isSeries, let ep = episode {
                    let altEps = await episodes(for: alt)
                    matchedEp = altEps.first(where: { $0.number == ep.number }) ?? altEps.first
                }
                let extra = await sources(for: alt, episode: matchedEp)
                for s in extra where s.url != nil && !direct.contains(where: { $0.id == s.id }) {
                    direct.append(s)
                    if direct.count >= 6 { break }
                }
                if direct.count >= 6 { break }
            }
            // مشاهدة مسماري: مصادر ويب بديلة (embedmaster صار 403 فما نعتمد عليه وحده)
            for (i, url) in MismariAPI.embedURLs(for: item, episode: episode).enumerated() {
                let label = i == 0 ? "سيرفر 1" : "سيرفر \(i + 1)"
                direct.append(PlaySource(id: url, label: label, rank: 60 - i, url: nil, embed: url, source: .mismari))
            }
            return direct.sorted { $0.rank > $1.rank }
        case .cinemana:
            let epID = episode?.id
            return await CinemanaAPI.sources(videoID: item.rawID, episodeID: epID)
        case .cee:
            let epID = episode?.id
            return await CeeAPI.sources(videoID: item.rawID, episodeID: epID)
        case .hiTV:
            return await HiTVAPI.sources(rawID: item.rawID, episode: episode)
        case .vodu:
            return []
        }
    }

    /// Vodu has no live API anymore — find the same title on the other libraries.
    func findElsewhere(title: String) async -> [CatalogItem] {
        let q = title.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var out: [CatalogItem] = []
        // المكتبة الرئيسية أولاً — الأكبر وتشتغل على كل الشبكات
        let ht = await HiTVAPI.search(q)
        out.append(contentsOf: ht.prefix(6))
        let ce = await CeeAPI.search(q, force: true)
        out.append(contentsOf: ce.prefix(4))
        let cn = await CinemanaAPI.search(q, force: true)
        out.append(contentsOf: cn.prefix(4))
        if let cb = try? await CinemaBoxAPI.search(q) {
            out.append(contentsOf: cb.prefix(4))
        }
        let ms = await MismariAPI.search(q)
        out.append(contentsOf: ms.prefix(3))
        return out
    }

    /// التطبيق لحاله: يفحص الشبكة، يدوّر العمل بكل المكتبات الشغّالة،
    /// ويرجّع أول نسخة عندها رابط تشغيل حقيقي — بدون ما المستخدم يختار شي.
    func autoFindPlayable(title: String) async -> (item: CatalogItem, sources: [PlaySource])? {
        var candidates = await findElsewhere(title: title)
        if candidates.isEmpty {
            // فحص جديد لمزوّد الشبكة ثم تدوير عند كل الشغّال
            let working = await autoProbeSources(force: true)
            var more: [CatalogItem] = []
            for s in working.sorted(by: { $0.priority < $1.priority }) where s != .vodu {
                let res = await CatalogService.searchOne(s, title)
                more.append(contentsOf: res.prefix(5))
            }
            if !more.isEmpty { candidates = more }
        }
        for c in candidates where c.source != .vodu {
            var ep: MediaEpisode? = nil
            if c.isSeries {
                ep = (await episodes(for: c)).first
            }
            let srcs = await sources(for: c, episode: ep)
            if !srcs.isEmpty { return (c, srcs) }
        }
        return nil
    }
}
