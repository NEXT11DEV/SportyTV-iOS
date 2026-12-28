import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var catalog: CatalogService
    @Environment(\.scenePhase) private var scenePhase

    private var maintenanceText: String {
        let t = store.config?.maintenanceText ?? ""
        return t.isEmpty ? "نرجعلك بعد شوي، جاري تحديث الخدمة." : t
    }

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            content
        }
        .preferredColorScheme(.dark)
        .id(store.remoteToken)
        .onChange(of: store.remoteToken) { _ in
            catalog.applyRemote(store.remote)
        }
        .onChange(of: store.reloadToken) { newValue in
            if !newValue.isEmpty {
                Task { await catalog.load(force: true) }
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task { await store.becameActive() }
                Task { await catalog.load(force: true) }
            }
        }
        .task {
            catalog.applyRemote(store.remote)
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.tampered {
            GateView(icon: "exclamationmark.triangle", title: "تعذّر تشغيل التطبيق", text: store.tamperReason.isEmpty ? "أعد تثبيت التطبيق من المصدر الرسمي." : "أعد تثبيت التطبيق من المصدر الرسمي. (الرمز: \(store.tamperReason))")
        } else if store.blocked {
            GateView(
                icon: "hand.raised.fill",
                title: (store.remote.blockedTitle ?? "").isEmpty ? "تم إيقاف هذا الجهاز" : (store.remote.blockedTitle ?? ""),
                text: (store.remote.blockedText ?? "").isEmpty ? "أوقفنا الوصول من هذا الجهاز. للاستفسار تواصل معنا." : (store.remote.blockedText ?? "")
            )
        } else if let c = store.config, c.appOn == false {
            GateView(icon: "wrench.and.screwdriver.fill", title: "التطبيق تحت الصيانة", text: maintenanceText)
        } else if store.mustUpdate {
            UpdateGateView()
        } else if store.loading {
            splash
        } else if store.licenseState == .needsCode {
            ActivationView()
        } else {
            MainTabView()
        }
    }

    private var splash: some View {
        VStack(spacing: 14) {
            Image(systemName: "play.tv.fill")
                .font(.system(size: 40))
                .foregroundStyle(Palette.brand)
            ProgressView().tint(Palette.accent)
            Text("جارٍ التحميل…")
                .font(.custom("Tajawal-Medium", size: 13))
                .foregroundColor(Palette.dim)
        }
    }
}

// MARK: - شاشة التفعيل

struct ActivationView: View {
    @EnvironmentObject var store: AppStore
    @State private var code = ""

    var body: some View {
        ZStack {
            Palette.bgGrad.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "key.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Palette.brand)
                    .padding(.top, 30)

                Text((store.remote.licenseTitle ?? "").isEmpty ? "تفعيل النسخة" : (store.remote.licenseTitle ?? ""))
                    .font(.custom("Tajawal-ExtraBold", size: 22))
                    .foregroundColor(.white)

                Text((store.remote.licenseText ?? "").isEmpty ? "هذي النسخة تحتاج كود تفعيل من المالك — الكود مربوط بجهاز واحد." : (store.remote.licenseText ?? ""))
                    .font(.custom("Tajawal-Regular", size: 13))
                    .foregroundColor(Palette.dim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)

                TextField("SPTV-XXXX-XXXX", text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled(true)
                    .font(.custom("Tajawal-Bold", size: 18))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                    .padding(.horizontal, 26)

                if !store.licenseError.isEmpty {
                    Text(store.licenseError)
                        .font(.custom("Tajawal-Medium", size: 12))
                        .foregroundColor(Palette.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 26)
                }

                Button {
                    Task { await store.activate(code: code) }
                } label: {
                    HStack(spacing: 8) {
                        if store.licenseBusy {
                            ProgressView().tint(Palette.ink)
                        }
                        Text(store.licenseBusy ? "جارٍ التحقق…" : "تفعيل")
                            .font(.custom("Tajawal-ExtraBold", size: 16))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(store.licenseBusy)
                .padding(.horizontal, 26)

                Spacer()
            }
        }
    }
}

// MARK: - Main tabs (iOS 26 Liquid Glass + fallback)

struct MainTabView: View {
    @State private var tab = 0

    var body: some View {
        if #available(iOS 26.0, *) {
            TabView(selection: $tab) {
                HomeView()
                    .tabItem {
                        Label("الرئيسية", systemImage: tab == 0 ? "house.fill" : "house")
                    }
                    .tag(0)

                SearchView()
                    .tabItem {
                        Label("بحث", systemImage: "magnifyingglass")
                    }
                    .tag(1)

                SportsView()
                    .tabItem {
                        Label("رياضة", systemImage: tab == 2 ? "sportscourt.fill" : "sportscourt")
                    }
                    .tag(2)

                InfoView()
                    .tabItem {
                        Label("المزيد", systemImage: tab == 3 ? "square.grid.2x2.fill" : "square.grid.2x2")
                    }
                    .tag(3)
            }
            .tint(Palette.accent)
            .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            ZStack(alignment: .bottom) {
                Group {
                    switch tab {
                    case 0:
                        HomeView()
                    case 1:
                        SearchView()
                    case 2:
                        SportsView()
                    default:
                        InfoView()
                    }
                }

                FloatingTabBar(selection: $tab)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 6)
            }
        }
    }
}

struct FloatingTabBar: View {
    @Binding var selection: Int

    private let items: [(icon: String, on: String, label: String)] = [
        ("house", "house.fill", "الرئيسية"),
        ("magnifyingglass", "magnifyingglass", "بحث"),
        ("sportscourt", "sportscourt.fill", "رياضة"),
        ("square.grid.2x2", "square.grid.2x2.fill", "المزيد")
    ]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        selection = i
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: selection == i ? items[i].on : items[i].icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(items[i].label)
                            .font(.custom("Tajawal-Bold", size: 10))
                    }
                    .foregroundColor(selection == i ? Palette.accent : Palette.faint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .modifier(FloatingGlassChrome())
    }
}

struct SportsView: View {
    @State private var seg = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $seg) {
                Text("القنوات").tag(0)
                Text("المباريات").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if seg == 0 {
                ChannelsView()
            } else {
                MatchesView()
            }
        }
        .background(Palette.bg.ignoresSafeArea())
    }
}

private struct FloatingGlassChrome: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content
                .background(.ultraThinMaterial)
                .background(Color.black.opacity(0.55))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
        }
    }
}
