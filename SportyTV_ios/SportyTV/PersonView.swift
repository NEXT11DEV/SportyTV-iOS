import SwiftUI

// MARK: - Cast rail (يظهر داخل صفحة العمل)

struct CastRail: View {
    let cast: [ExtrasCast]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "طاقم العمل", subtitle: "اضغط على أي اسم تشوف أعماله")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(cast) { person in
                        NavigationLink {
                            PersonView(personID: person.id, fallbackName: person.name, fallbackPhoto: person.photo)
                        } label: {
                            VStack(spacing: 6) {
                                Group {
                                    if let p = person.photo, let u = URL(string: p) {
                                        AsyncImage(url: u) { phase in
                                            if let img = phase.image {
                                                img.resizable().scaledToFill()
                                            } else {
                                                initialsView(person.name)
                                            }
                                        }
                                    } else {
                                        initialsView(person.name)
                                    }
                                }
                                .frame(width: 74, height: 74)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1))

                                Text(person.name)
                                    .font(.custom("Tajawal-Bold", size: 11))
                                    .foregroundColor(.white)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 84)

                                if let ch = person.character, !ch.isEmpty {
                                    Text(ch)
                                        .font(.custom("Tajawal-Regular", size: 9))
                                        .foregroundColor(Palette.faint)
                                        .lineLimit(1)
                                        .frame(width: 84)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func initialsView(_ name: String) -> some View {
        ZStack {
            Color.white.opacity(0.07)
            Text(String(name.prefix(1)))
                .font(.custom("Tajawal-ExtraBold", size: 24))
                .foregroundColor(Palette.faint)
        }
    }
}

// MARK: - Crew line

struct CrewLine: View {
    let title: String
    let people: [ExtrasCrew]

    var body: some View {
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.custom("Tajawal-Bold", size: 11))
                    .foregroundColor(Palette.faint)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(people) { p in
                            NavigationLink {
                                PersonView(personID: p.id, fallbackName: p.name, fallbackPhoto: nil)
                            } label: {
                                Text(p.name)
                                    .font(.custom("Tajawal-Bold", size: 12))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(Color.white.opacity(0.06)))
                                    .overlay(Capsule().stroke(Palette.stroke, lineWidth: 1))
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

// MARK: - Person screen (أعماله الثانية داخل التطبيق)

struct PersonView: View {
    let personID: Int
    let fallbackName: String
    let fallbackPhoto: String?

    @State private var person: PersonExtras? = nil
    @State private var loading = true
    @State private var bioOpen = false

    private var photo: String? { person?.photo ?? fallbackPhoto }
    private var name: String { (person?.name ?? "").isEmpty ? fallbackName : (person?.name ?? fallbackName) }

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if let p = person {
                        if let b = p.bio, !b.isEmpty {
                            bioBlock(b)
                        }
                        if !p.allWorks.isEmpty {
                            worksGrid(p)
                        } else if !loading {
                            EmptyNote(icon: "film", title: "ما وصلنا لأعماله", text: "جرّب مرة ثانية")
                        }
                    } else if loading {
                        HStack { Spacer(); LoadingLine(text: "جارٍ جلب الأعمال…"); Spacer() }
                            .padding(.top, 20)
                    } else {
                        EmptyNote(icon: "person.crop.circle.badge.questionmark", title: "ما وصلنا لبيانات هذا الشخص", text: "تأكد من اتصالك")
                    }
                }
                .padding(.bottom, 90)
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.bg, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await load() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Group {
                if let p = photo, let u = URL(string: p) {
                    AsyncImage(url: u) { phase in
                        if let img = phase.image {
                            img.resizable().scaledToFill()
                        } else {
                            Color.white.opacity(0.07)
                        }
                    }
                } else {
                    Color.white.opacity(0.07)
                }
            }
            .frame(width: 104, height: 104)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Palette.stroke, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(name)
                    .font(.custom("Tajawal-ExtraBold", size: 20))
                    .foregroundColor(.white)
                if let d = person?.department, !d.isEmpty {
                    Text(d)
                        .font(.custom("Tajawal-Medium", size: 12))
                        .foregroundColor(Palette.accent2)
                }
                if let b = person?.birthday, !b.isEmpty {
                    metaLine(icon: "calendar", text: b)
                }
                if let pl = person?.place, !pl.isEmpty {
                    metaLine(icon: "mappin.and.ellipse", text: pl)
                }
                if let p = person {
                    Text("\(p.allWorks.count) عمل بالتطبيق")
                        .font(.custom("Tajawal-Medium", size: 11))
                        .foregroundColor(Palette.faint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private func metaLine(icon: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundColor(Palette.faint)
            Text(text)
                .font(.custom("Tajawal-Medium", size: 11))
                .foregroundColor(Palette.dim)
                .lineLimit(1)
        }
    }

    private func bioBlock(_ bio: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "نبذة")
            Text(bio)
                .font(.custom("Tajawal-Regular", size: 13))
                .foregroundColor(Palette.dim)
                .lineSpacing(4)
                .lineLimit(bioOpen ? nil : 4)
                .padding(.horizontal, 16)
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { bioOpen.toggle() }
            } label: {
                Text(bioOpen ? "أقل" : "اقرأ المزيد")
                    .font(.custom("Tajawal-Bold", size: 12))
                    .foregroundColor(Palette.accent)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
        }
    }

    private func worksGrid(_ p: PersonExtras) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if !p.movies.isEmpty {
                groupBlock(title: "أفلام", items: p.movies)
            }
            if !p.series.isEmpty {
                groupBlock(title: "مسلسلات", items: p.series)
            }
        }
    }

    private func groupBlock(title: String, items: [CatalogItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: title, subtitle: "\(items.count) عمل")
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 14
            ) {
                ForEach(items) { it in
                    NavigationLink {
                        DetailView(item: it)
                    } label: {
                        PersonWorkCard(item: it)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func load() async {
        if let p = await ExtrasService.shared.person(personID) {
            person = p
        }
        loading = false
    }
}

struct PersonWorkCard: View {
    let item: CatalogItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let p = item.poster, let u = URL(string: p) {
                        AsyncImage(url: u) { phase in
                            if let img = phase.image {
                                img.resizable().scaledToFill()
                            } else {
                                Color.white.opacity(0.06)
                            }
                        }
                    } else {
                        Color.white.opacity(0.06)
                    }
                }
                .frame(height: 158)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Palette.stroke, lineWidth: 1)
                )

                if let r = item.ratingText {
                    RatingPill(text: r).padding(6)
                }
            }

            Text(item.title)
                .font(.custom("Tajawal-Medium", size: 11))
                .foregroundColor(.white.opacity(0.9))
                .lineLimit(1)
            Text(item.year.map { String($0) } ?? " ")
                .font(.custom("Tajawal-Medium", size: 10))
                .foregroundColor(Palette.faint)
        }
    }
}
