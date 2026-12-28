import SwiftUI
import Foundation

struct NetworkCheckView: View {
    @State private var ispStatus: CBStatus?
    @State private var mainOK: Bool?
    @State private var backupsOK: Bool?
    @State private var loading = false
    @State private var done = false
    @State private var searchTesting = false
    @State private var searchCount = 0
    @State private var searchTested = false

    var body: some View {
        ZStack {
            Palette.bgGrad.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    ispCard
                    sourceRow(title: "المكتبة الرئيسية", note: "التطبيق يشغّلها تلقائياً", state: mainOK)
                    sourceRow(title: "مصادر إضافية", note: "تنشغل لحالها إذا الرئيسية ما عندها العمل", state: backupsOK)
                    searchTestCard
                    if done {
                        Text(recommendation)
                            .font(.custom("Tajawal-Medium", size: 13))
                            .foregroundColor(.white)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glass(16)
                    }
                    Button {
                        Task { await run() }
                    } label: {
                        HStack(spacing: 8) {
                            if loading { ProgressView().tint(.black) }
                            Text(loading ? "جارٍ الفحص…" : "أعد الفحص")
                                .font(.custom("Tajawal-ExtraBold", size: 14))
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Palette.brand)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .disabled(loading)
                }
                .padding(16)
            }
        }
        .navigationTitle("فحص الشبكة")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.bg, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task {
            if !done { await run() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("شبكتك وجاهزية المحتوى")
                .font(.custom("Tajawal-ExtraBold", size: 17))
                .foregroundColor(.white)
            Text("التطبيق يفحص اتصالك لحاله ويختار أفضل طريق شغّال — بدون ما تختار شي.")
                .font(.custom("Tajawal-Regular", size: 12))
                .foregroundColor(Palette.dim)
        }
    }

    private var ispCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "antenna.radiowaves.left.and.right")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Palette.accent2)
                .frame(width: 42, height: 42)
                .background(Circle().fill(Color.white.opacity(0.07)))
            VStack(alignment: .leading, spacing: 3) {
                Text("مزوّد الإنترنت")
                    .font(.custom("Tajawal-Medium", size: 11))
                    .foregroundColor(Palette.faint)
                Text(ispText)
                    .font(.custom("Tajawal-Bold", size: 15))
                    .foregroundColor(.white)
                if let s = ispStatus, let c = s.city, !c.isEmpty {
                    Text("\(c) \(s.country ?? "")")
                        .font(.custom("Tajawal-Regular", size: 11))
                        .foregroundColor(Palette.dim)
                }
            }
            Spacer()
        }
        .padding(14)
        .glass(18)
    }

    private var ispText: String {
        guard let s = ispStatus else { return loading ? "…" : "غير معروف" }
        return ISPHelper.label(s.company ?? "")
    }

    private func sourceRow(title: String, note: String, state: Bool?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "play.rectangle.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Palette.accent.opacity(0.85)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.custom("Tajawal-Bold", size: 14))
                    .foregroundColor(.white)
                Text(note)
                    .font(.custom("Tajawal-Regular", size: 11))
                    .foregroundColor(Palette.faint)
            }
            Spacer()
            Text(stateText(state))
                .font(.custom("Tajawal-ExtraBold", size: 12))
                .foregroundColor(state == true ? Palette.green : (state == false ? Palette.red : Palette.dim))
        }
        .padding(13)
        .glass(16)
    }

    private func stateText(_ s: Bool?) -> String {
        if s == true { return "جاهز ✓" }
        if s == false { return "ما وصل ✗" }
        return "…"
    }

    private var searchTestCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("فحص البحث")
                .font(.custom("Tajawal-ExtraBold", size: 15))
                .foregroundColor(.white)
            Text("يدوّر كلمة تجريبية بكل المكتبة ويقول لك جم نتيجة رجعت فعلاً.")
                .font(.custom("Tajawal-Regular", size: 11))
                .foregroundColor(Palette.faint)
            HStack {
                Text("النتائج")
                    .font(.custom("Tajawal-Bold", size: 13))
                    .foregroundColor(.white)
                Spacer()
                Text(countText)
                    .font(.custom("Tajawal-Bold", size: 12))
                    .foregroundColor(searchCount > 0 ? Palette.green : Palette.dim)
            }
            Button {
                Task { await runSearchTest() }
            } label: {
                Text(searchTesting ? "جارٍ فحص البحث…" : "افحص البحث")
                    .font(.custom("Tajawal-ExtraBold", size: 13))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Palette.accent2)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .disabled(searchTesting)
        }
        .padding(14)
        .glass(16)
    }

    private var countText: String {
        if searchTested { return "\(searchCount) نتيجة" }
        return searchTesting ? "…" : "—"
    }

    private func runSearchTest() async {
        searchTesting = true
        searchTested = false
        let word = "avatar"
        let sources: [MediaSource] = [.hiTV, .cee, .cinemana, .cinemaBox, .mismari]
        var total = 0
        await withTaskGroup(of: Int.self) { group in
            for s in sources {
                group.addTask {
                    let r = await CatalogService.searchOne(s, word)
                    return r.count
                }
            }
            for await n in group { total += n }
        }
        searchCount = total
        searchTesting = false
        searchTested = true
    }

    private var recommendation: String {
        if mainOK == true {
            return "المكتبة الرئيسية جاهزة على شبكتك — البحث والتشغيل يشتغلون تلقائياً."
        }
        if backupsOK == true {
            return "المكتبة الرئيسية ما وصلت، بس عندنا مصادر بديلة شغّالة — التطبيق يبدّلها لحاله."
        }
        return "ما وصلنا لأي مزوّد محتوى — بدّل مزوّد الإنترنت أو جرّب VPN."
    }

    private func run() async {
        loading = true
        done = false

        async let ispTask = fetchISP()
        async let mainTask = HiTVAPI.reachable()
        async let cbTask = checkCB()
        async let cnTask = CinemanaAPI.reachable()
        async let msTask = MismariAPI.reachable()
        async let ceTask = CeeAPI.reachable()

        ispStatus = await ispTask
        mainOK = await mainTask
        let cb = await cbTask
        let cn = await cnTask
        let ms = await msTask
        let ce = await ceTask
        backupsOK = cb || cn || ms || ce
        loading = false
        done = true
    }

    private func fetchISP() async -> CBStatus? {
        return try? await CinemaBoxAPI.status()
    }

    private func checkCB() async -> Bool {
        do {
            let sections = try await CinemaBoxAPI.homeRaw()
            return !sections.isEmpty
        } catch {
            return false
        }
    }
}
