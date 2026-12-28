import SwiftUI

struct HomeView: View {
    @EnvironmentObject var catalog: CatalogService
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var store: AppStore

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.bgGrad.ignoresSafeArea()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        header
                        libraryShelves
                        if catalog.loading && catalog.sections.isEmpty {
                            loadingView
                        } else if catalog.sections.isEmpty {
                            emptyView
                        } else {
                            heroCarousel
                            shelves
                        }
                    }
                    .padding(.bottom, 110)
                }
                .refreshable {
                    await catalog.load(force: true)
                }
            }
            .navigationBarHidden(true)
            .task {
                await catalog.load()
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image("intro_logo")
                .resizable()
                .scaledToFit()
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(store.appName)
                    .font(.custom("Tajawal-ExtraBold", size: 25))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, Color(red: 1.0, green: 0.85, blue: 0.72)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                Text(store.tagline)
                    .font(.custom("Tajawal-Medium", size: 11))
                    .foregroundColor(Palette.faint)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            NavigationLink {
                LibraryView()
            } label: {
                NavCircleButton(icon: "heart", badge: library.favorites.count)
            }
            .buttonStyle(.plain)
            NavigationLink {
                NetworkCheckView()
            } label: {
                NavCircleButton(icon: "wifi")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    // MARK: - Library shelves

    @ViewBuilder
    private var libraryShelves: some View {
        if !library.progress.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                shelfHeader("أكمل المشاهدة", "آخر اللي شفته")
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(Array(library.progress.prefix(12))) { p in
                            NavigationLink {
                                DetailView(item: p.catalogItem)
                            } label: {
                                WatchCard(progress: p)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        if !library.favorites.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                shelfHeader("مفضلتي", "\(library.favorites.count) عمل")
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(Array(library.favorites.prefix(30))) { f in
                            NavigationLink {
                                DetailView(item: f.catalogItem)
                            } label: {
                                PosterCard(item: f.catalogItem)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private func shelfHeader(_ title: String, _ subtitle: String) -> some View {
        HStack(alignment: .center, spacing: 8) {
            SectionHeader(title: title, subtitle: subtitle)
            NavigationLink {
                LibraryView()
            } label: {
                Text("الكل")
                    .font(.custom("Tajawal-Bold", size: 12))
                    .foregroundColor(Palette.accent)
                    .padding(.trailing, 16)
            }
            .buttonStyle(.plain)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView().tint(Palette.accent)
            Text("جارٍ تحميل المحتوى…")
                .font(.custom("Tajawal-Medium", size: 13))
                .foregroundColor(Palette.dim)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 34, weight: .light))
                .foregroundColor(Palette.faint)
            Text("ما وصلنا لأي مكتبة")
                .font(.custom("Tajawal-Bold", size: 18))
                .foregroundColor(.white)
            Text("تأكد من اتصالك بالإنترنت، أو فعّل مصدر ثاني من الأزرار فوق.")
                .font(.custom("Tajawal-Regular", size: 13))
                .foregroundColor(Palette.dim)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            Button {
                Task { await catalog.load(force: true) }
            } label: {
                Text("إعادة المحاولة")
                    .font(.custom("Tajawal-Bold", size: 14))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 11)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    private var heroCarousel: some View {
        Group {
            if !catalog.hero.isEmpty {
                TabView {
                    ForEach(catalog.hero) { item in
                        NavigationLink {
                            DetailView(item: item)
                        } label: {
                            HeroCard(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .frame(height: 430)
            }
        }
    }

    private var shelves: some View {
        ForEach(catalog.sections) { section in
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    title: section.title,
                    subtitle: "\(section.items.count) عمل"
                )
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(section.items) { item in
                            NavigationLink {
                                DetailView(item: item)
                            } label: {
                                PosterCard(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }
}

// MARK: - Hero

struct HeroCard: View {
    let item: CatalogItem

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { geo in
                XTVImage(urlString: item.backdrop ?? item.poster, title: item.title, isSeries: item.isSeries)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.35), Color.black.opacity(0.92)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    SourceBadge(source: item.source)
                    if item.isSeries {
                        PillBadge(text: "مسلسل", color: .white.opacity(0.8))
                    }
                }
                Text(item.title)
                    .font(.custom("Tajawal-ExtraBold", size: 26))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.55), radius: 10, y: 2)

                HStack(spacing: 10) {
                    if let y = item.year, y > 0 {
                        Text(String(y)).font(.custom("Tajawal-Medium", size: 12)).foregroundColor(Palette.dim)
                    }
                    if let r = item.ratingText {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill").font(.system(size: 9))
                            Text(r).font(.custom("Tajawal-Bold", size: 12))
                        }
                        .foregroundColor(Palette.gold)
                    }
                    if let g = item.genres.first {
                        Text(g).font(.custom("Tajawal-Medium", size: 12)).foregroundColor(Palette.dim)
                    }
                }

                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text("شاهد الآن")
                        .font(.custom("Tajawal-ExtraBold", size: 14))
                }
                .foregroundColor(Palette.ink)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Palette.brand)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .padding(.top, 2)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .frame(height: 430)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
        .padding(.horizontal, 16)
    }
}

// MARK: - Poster

struct PosterCard: View {
    let item: CatalogItem

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .topLeading) {
                XTVImage(urlString: item.poster, title: item.title, isSeries: item.isSeries, corner: 14)
                    .frame(width: 126, height: 186)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.07), lineWidth: 1)
                )

                SourceBadge(source: item.source, compact: true)
                    .padding(6)

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        if let r = item.ratingText {
                            RatingPill(text: r).padding(6)
                        }
                    }
                }
                .frame(width: 126, height: 186)
            }

            Text(item.title)
                .font(.custom("Tajawal-Medium", size: 12))
                .foregroundColor(.white.opacity(0.92))
                .lineLimit(1)

            HStack(spacing: 5) {
                if let y = item.year, y > 0 {
                    Text(String(y))
                        .font(.custom("Tajawal-Medium", size: 10))
                        .foregroundColor(Palette.faint)
                }
                if item.isSeries {
                    Text("مسلسل")
                        .font(.custom("Tajawal-Medium", size: 10))
                        .foregroundColor(Palette.faint)
                }
            }
            .frame(height: 12)
        }
        .frame(width: 126, alignment: .leading)
    }

    private var placeholder: some View {
        ZStack {
            Color.white.opacity(0.05)
            Image(systemName: item.isSeries ? "tv" : "film")
                .foregroundColor(Palette.faint)
        }
    }
}
