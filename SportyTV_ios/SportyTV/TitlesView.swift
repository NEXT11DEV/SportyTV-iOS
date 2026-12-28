import SwiftUI

struct TitlesView: View {
    @EnvironmentObject var store: AppStore
    @State private var kind = "movie"
    @State private var query = ""

    private var filtered: [MediaTitle] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return store.titles
            .filter { ($0.kind ?? "movie") == kind }
            .filter { t in
                if q.isEmpty { return true }
                let name = "\(t.titleAr ?? "") \(t.titleEn ?? "")"
                return name.localizedCaseInsensitiveContains(q)
            }
            .sorted { ($0.sort ?? 0) < ($1.sort ?? 0) }
    }

    private let columns = [GridItem(.adaptive(minimum: 108), spacing: 12)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $kind) {
                    Text("أفلام").tag("movie")
                    Text("مسلسلات").tag("series")
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                if filtered.isEmpty {
                    Spacer()
                    Text(kind == "movie" ? "ما فيه أفلام منشورة حالياً." : "ما فيه مسلسلات منشورة حالياً.")
                        .foregroundColor(.secondary)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filtered) { t in
                                NavigationLink(destination: TitleDetailView(title: t)) {
                                    TitleCardView(title: t)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 16)
                    }
                }
            }
            .navigationTitle("أفلام ومسلسلات")
            .searchable(text: $query, prompt: "دوّر على عمل")
        }
    }
}

struct TitleCardView: View {
    let title: MediaTitle

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                XTVImage(urlString: title.poster, title: title.titleAr ?? title.titleEn ?? "", isSeries: (title.kind ?? "movie") == "series", corner: 10)
                    .frame(width: 108, height: 162)
            }
            .cornerRadius(10)

            Text(title.titleAr ?? "")
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(subText)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(width: 108, alignment: .leading)
    }

    private var subText: String {
        var parts: [String] = []
        if let y = title.year, y > 0 { parts.append(String(Int(y))) }
        if (title.kind ?? "movie") == "series" {
            let n = title.seasons?.count ?? 0
            if n > 0 { parts.append("\(n) مواسم") }
        }
        return parts.joined(separator: " · ")
    }
}

struct TitleDetailView: View {
    @EnvironmentObject var store: AppStore
    let title: MediaTitle
    @State private var seasonIdx = 0
    @State private var epIdx = 0
    @State private var sourceIdx = 0

    private var isSeries: Bool { (title.kind ?? "movie") == "series" }
    private var seasons: [SeasonInfo] { title.seasons ?? [] }

    private var episodes: [EpisodeInfo] {
        guard seasonIdx < seasons.count else { return [] }
        return seasons[seasonIdx].episodes ?? []
    }

    private var currentStream: StreamInfo? {
        if isSeries {
            guard epIdx < episodes.count else { return nil }
            return episodes[epIdx].stream
        }
        return title.stream
    }

    private var sources: [StreamSource] {
        store.titleSources(title, stream: currentStream)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if sources.isEmpty {
                    Text(isSeries && episodes.isEmpty ? "ما فيه حلقات منشورة لهذا المسلسل بعد." : "ما فيه بث متاح لهذا العمل حالياً.")
                        .frame(maxWidth: .infinity, minHeight: 180)
                        .background(Color.black)
                        .foregroundColor(.secondary)
                } else {
                    let url = URL(string: sources[min(sourceIdx, sources.count - 1)].url)
                    if let url = url {
                        PlayerBox(url: url)
                            .id(url.absoluteString)
                            .aspectRatio(16.0 / 9.0, contentMode: .fit)
                            .background(Color.black)
                    }
                    if sources.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(0..<sources.count, id: \.self) { i in
                                    Button(sources[i].label?.isEmpty == false ? (sources[i].label ?? "مصدر") : "مصدر \(i + 1)") {
                                        sourceIdx = i
                                    }
                                    .font(.footnote)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(i == sourceIdx ? Color(red: 0.72, green: 0.94, blue: 0.25) : Color.white.opacity(0.1))
                                    .foregroundColor(i == sourceIdx ? .black : .white)
                                    .cornerRadius(12)
                                }
                            }
                        }
                    }
                }

                HStack(alignment: .top, spacing: 12) {
                    XTVImage(urlString: title.poster, title: title.titleAr ?? title.titleEn ?? "", isSeries: (title.kind ?? "movie") == "series", corner: 8)
                        .frame(width: 84, height: 126)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title.titleAr ?? "").font(.title3.bold())
                        Text(metaLine).font(.caption).foregroundColor(.secondary)
                        if let o = title.overview, !o.isEmpty {
                            Text(o).font(.footnote).foregroundColor(.secondary).lineLimit(6)
                        }
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 6) {
                    Text("الشبكة:").font(.caption).foregroundColor(.secondary)
                    ForEach(NetMode.allCases) { m in
                        Button(m.label) {
                            store.setNetMode(m)
                            sourceIdx = 0
                        }
                        .font(.caption)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(store.netMode == m ? Color(red: 0.72, green: 0.94, blue: 0.25) : Color.white.opacity(0.1))
                        .foregroundColor(store.netMode == m ? .black : .white)
                        .cornerRadius(10)
                    }
                }

                if isSeries && !seasons.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(0..<seasons.count, id: \.self) { i in
                                Button(seasons[i].name?.isEmpty == false ? (seasons[i].name ?? "موسم") : "الموسم \(Int(seasons[i].season ?? Double(i + 1)))") {
                                    seasonIdx = i
                                    epIdx = 0
                                }
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(i == seasonIdx ? Color(red: 0.72, green: 0.94, blue: 0.25) : Color.white.opacity(0.08))
                                .foregroundColor(i == seasonIdx ? .black : .white)
                                .cornerRadius(14)
                            }
                        }
                    }

                    VStack(spacing: 8) {
                        ForEach(0..<episodes.count, id: \.self) { i in
                            Button {
                                epIdx = i
                                sourceIdx = 0
                            } label: {
                                HStack(spacing: 10) {
                                    Text(String(Int(episodes[i].episode ?? Double(i + 1))))
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(.secondary)
                                        .frame(width: 26, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(episodes[i].title?.isEmpty == false ? (episodes[i].title ?? "") : "الحلقة \(Int(episodes[i].episode ?? Double(i + 1)))")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        if let ov = episodes[i].overview, !ov.isEmpty {
                                            Text(ov)
                                                .font(.caption2)
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    if i == epIdx {
                                        Image(systemName: "play.fill")
                                            .font(.caption)
                                            .foregroundColor(Color(red: 0.72, green: 0.94, blue: 0.25))
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(i == epIdx ? Color(red: 0.72, green: 0.94, blue: 0.25).opacity(0.12) : Color.white.opacity(0.04))
                                .cornerRadius(10)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(i == epIdx ? Color(red: 0.72, green: 0.94, blue: 0.25) : Color.clear, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(12)
        }
        .navigationTitle(title.titleAr ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var metaLine: String {
        var parts: [String] = []
        if let e = title.titleEn, !e.isEmpty { parts.append(e) }
        if let y = title.year, y > 0 { parts.append(String(Int(y))) }
        if let g = title.genres, !g.isEmpty { parts.append(g) }
        if let d = title.duration, d > 0 { parts.append("\(Int(d)) د") }
        return parts.joined(separator: " · ")
    }
}
