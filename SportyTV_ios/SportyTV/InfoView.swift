import SwiftUI

struct InfoView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var catalog: CatalogService
    @EnvironmentObject var library: LibraryStore
    @AppStorage("xtv_movie_intro_enabled") private var movieIntroEnabled = true
    @AppStorage("xtv_intro_muted") private var introMuted = false
    @State private var clearedMsg = false

    private var syncText: String {
        guard let d = store.lastSync else { return "—" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar")
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.bgGrad.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header

                        SectionHeader(title: "الشبكة")
                        NavigationLink {
                            NetworkCheckView()
                        } label: {
                            row(icon: "wifi", color: Palette.accent, title: "فحص شبكتي", subtitle: "التطبيق يفحص ويتوصّل للمحتوى لحاله")
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)

                        SectionHeader(title: "مكتبتي")
                        NavigationLink {
                            LibraryView()
                        } label: {
                            row(
                                icon: "heart.fill",
                                color: Palette.red,
                                title: "مفضلتي وآخر ما شفت",
                                subtitle: "\(library.favorites.count) مفضلة • \(library.progress.count) عمل بالسجل"
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)

                        SectionHeader(title: "المشغّل والإنترو")
                        VStack(spacing: 12) {
                            Toggle(isOn: $movieIntroEnabled) {
                                Text("إنترو XTV BOX قبل كل فلم ومسلسل")
                                    .font(.custom("Tajawal-Bold", size: 13))
                                    .foregroundColor(.white)
                            }
                            .tint(Palette.accent)

                            Toggle(isOn: Binding(
                                get: { !introMuted },
                                set: { introMuted = !$0 }
                            )) {
                                Text("تشغيل موسيقى الإنترو")
                                    .font(.custom("Tajawal-Bold", size: 13))
                                    .foregroundColor(.white)
                            }
                            .tint(Palette.accent)

                            Button {
                                let d = UserDefaults.standard
                                for k in d.dictionaryRepresentation().keys where k.hasPrefix("xtv_pos_") {
                                    d.removeObject(forKey: k)
                                }
                                clearedMsg = true
                            } label: {
                                HStack {
                                    Text(clearedMsg ? "تم مسح أماكن التوقّف ✓" : "مسح سجل أماكن التوقّف")
                                        .font(.custom("Tajawal-Bold", size: 12))
                                        .foregroundColor(clearedMsg ? Palette.green : Palette.gold)
                                    Spacer()
                                    Image(systemName: "arrow.counterclockwise")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(Palette.dim)
                                }
                            }
                        }
                        .padding(14)
                        .glass(18)
                        .padding(.horizontal, 16)

                        SectionHeader(title: "التطبيق")
                        VStack(spacing: 10) {
                            infoRow("الإصدار", store.appVersion)
                            infoRow("آخر تحديث للمحتوى", syncText)
                            infoRow("التحديث التلقائي", "شغّال")
                            if store.licenseState != .off {
                                infoRow("الترخيص", store.licenseState == .ok ? "مفعّل على هذا الجهاز" : "يحتاج تفعيل")
                            }
                        }
                        .padding(14)
                        .glass(18)
                        .padding(.horizontal, 16)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("مشغّل أفلام ومسلسلات ومباريات — مكتبة واحدة موحّدة، والبيانات تتحدّث لحالها.")
                                .font(.custom("Tajawal-Regular", size: 12))
                                .foregroundColor(Palette.dim)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glass(18)
                        .padding(.horizontal, 16)
                    }
                    .padding(.bottom, 110)
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.brand)
                    .frame(width: 66, height: 66)
                Image(systemName: "play.fill")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(Palette.ink)
            }
            Text(store.appName)
                .font(.custom("Tajawal-ExtraBold", size: 21))
                .foregroundColor(.white)
            Text("الإصدار \(store.appVersion)")
                .font(.custom("Tajawal-Medium", size: 12))
                .foregroundColor(Palette.faint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private func row(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(color.opacity(0.88))
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.custom("Tajawal-Bold", size: 14))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.custom("Tajawal-Regular", size: 11))
                    .foregroundColor(Palette.faint)
            }
            Spacer()
            Image(systemName: "chevron.left")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Palette.faint)
        }
        .padding(14)
        .glass(18)
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k)
                .font(.custom("Tajawal-Medium", size: 13))
                .foregroundColor(Palette.dim)
            Spacer()
            Text(v)
                .font(.custom("Tajawal-Bold", size: 13))
                .foregroundColor(.white)
        }
    }
}
