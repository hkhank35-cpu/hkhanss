import SwiftUI

/// Live TV or Radio: category chips + channel list.
struct LiveView: View {
    let kind: Kind
    /// v1.9 Canlı TV Kataloğu section: these items instead of every channel.
    var preset: [Channel]? = nil
    var title: String? = nil
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.hk) private var hk
    @State private var group: String?
    @State private var query = ""
    @State private var favOnly = false

    private var all: [Channel] { preset ?? (kind == .radio ? store.radios : store.live) }

    private var shown: [Channel] {
        var l = all
        if favOnly { l = l.filter { store.isFavorite($0) } }
        if let group { l = l.filter { $0.group == group } }
        let q = Radio.norm(query.trimmed)
        if !q.isEmpty { l = l.filter { Radio.norm($0.name).contains(q) } }
        return l
    }

    var body: some View {
        let list = shown
        VStack(spacing: 10) {
            GroupBar(groups: store.groups(all), selected: $group).padding(.top, 6)
            if all.isEmpty {
                Spacer()
                empty
                Spacer()
            } else {
                List {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                        Button { router.open(list, i) } label: { ChannelLine(channel: c, number: i + 1) }
                            .listRowBackground(Color.clear)
                            .listRowSeparatorTint(Color.white.opacity(0.06))
                            .swipeActions {
                                Button { store.toggleFavorite(c) } label: {
                                    Label("Favori", systemImage: store.isFavorite(c) ? "heart.slash" : "heart")
                                }
                                .tint(hk.accent)
                            }
                            .contextMenu {
                                Button { store.toggleFavorite(c) } label: {
                                    Label(store.isFavorite(c) ? "Favorilerden çıkar" : "Favorilere ekle", systemImage: "heart")
                                }
                                Button { UIPasteboard.general.string = c.url } label: { Label("Adresi kopyala", systemImage: "doc.on.doc") }
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle(title ?? (kind == .radio ? "Radyo" : "Canlı TV"))
        .searchable(text: $query, prompt: kind == .radio ? "Radyo ara" : "Kanal ara")
        .refreshable { await store.refresh() }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { favOnly.toggle() } label: { Image(systemName: favOnly ? "heart.fill" : "heart") }
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: kind == .radio ? "radio" : "tv").font(.system(size: 40)).foregroundColor(hk.dim)
            Text(store.loading ? "Yükleniyor…" : (kind == .radio ? "Listenizde radyo yok" : "Listenizde kanal yok"))
                .font(hk.f(15)).foregroundColor(hk.dim)
        }
    }
}

/// Films or series: category chips, sort, poster grid.
struct PosterGridView: View {
    let kind: Kind
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk
    @State private var group: String?
    @State private var query = ""
    @State private var sort = 0

    private var all: [Channel] { kind == .movie ? store.movies : store.seriesCards }

    private var shown: [Channel] {
        var l = all
        if let group { l = l.filter { $0.group == group } }
        let q = Radio.norm(query.trimmed)
        if !q.isEmpty { l = l.filter { Radio.norm($0.name).contains(q) } }
        switch sort {
        case 1: l.sort { $0.added > $1.added }
        case 2: l.sort { $0.rating > $1.rating }
        case 3: l.sort { $0.name.localizedCompare($1.name) == .orderedAscending }
        default: break
        }
        return l
    }

    var body: some View {
        let list = shown
        ScrollView {
            GroupBar(groups: store.groups(all), selected: $group).padding(.vertical, 6)
            if all.isEmpty {
                Text(store.loading ? "Yükleniyor…" : (kind == .movie ? "Listenizde film yok" : "Listenizde dizi yok"))
                    .font(hk.f(15)).foregroundColor(hk.dim).padding(.top, 80)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 108, maximum: 170), spacing: 12)], spacing: 16) {
                ForEach(list) { c in
                    NavigationLink { DetailView(channel: c) } label: { PosterCard(channel: c) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle(kind == .movie ? "Filmler" : "Diziler")
        .searchable(text: $query, prompt: kind == .movie ? "Film ara" : "Dizi ara")
        .refreshable { await store.refresh() }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker("Sırala", selection: $sort) {
                        Text("Liste sırası").tag(0)
                        Text("Yeni eklenen").tag(1)
                        Text("Puan").tag(2)
                        Text("A → Z").tag(3)
                    }
                } label: { Image(systemName: "arrow.up.arrow.down") }
            }
        }
    }
}

/// Film detail (poster, plot, play / resume) or series detail (seasons and episodes).
struct DetailView: View {
    let channel: Channel
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.hk) private var hk
    @State private var episodes: [Channel] = []
    @State private var season = 1
    @State private var loading = false
    @State private var error: String?
    @State private var imdb: CatalogItem?

    private var isSeries: Bool { channel.isSeriesCard }
    private var seasons: [Int] { Array(Set(episodes.map(\.season))).sorted() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if isSeries { episodeList } else { playButtons }
                if channel.plot.isEmpty, let p = imdb?.plot, !p.isEmpty {
                    Text(p).font(hk.f(15)).foregroundColor(.white.opacity(0.85))
                }
                if let c = imdb?.cast, !c.isEmpty {
                    Text("Oyuncular: " + c).font(hk.f(13)).foregroundColor(hk.dim)
                }
                if !channel.plot.isEmpty {
                    Text(channel.plot).font(hk.f(15)).foregroundColor(.white.opacity(0.85))
                }
            }
            .padding(16)
        }
        .background(
            ZStack(alignment: .top) {
                hk.bg
                RemoteImage(url: channel.logo).frame(height: 380).blur(radius: 40).opacity(0.35)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            }
            .ignoresSafeArea()
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { store.toggleFavorite(channel) } label: { Image(systemName: store.isFavorite(channel) ? "heart.fill" : "heart") }
            }
        }
        .task { if isSeries && episodes.isEmpty { await loadEpisodes() } }
        .task { if UserDefaults.standard.object(forKey: "imdbRatings") as? Bool ?? true { imdb = await Imdb.lookup(channel.name, series: channel.kind == .series || isSeries) } }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            RemoteImage(url: channel.logo).frame(width: 130, height: 195).clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.5), radius: 12)
            VStack(alignment: .leading, spacing: 8) {
                Text(isSeries ? "DİZİ" : (channel.kind == .series ? "BÖLÜM" : "FİLM"))
                    .font(hk.f(11, .bold)).tracking(1.2).foregroundColor(.black)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(RoundedRectangle(cornerRadius: 6).fill(hk.accent))
                Text(channel.name).font(hk.f(22, .bold)).foregroundColor(.white).lineLimit(4)
                if let r = imdb?.rating, r > 0 {
                    Text(String(format: "IMDb ★ %.1f", r)).font(.system(size: 14, weight: .heavy)).foregroundColor(.black)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0xF5C518)))
                } else if channel.rating > 0 {
                    Text(String(format: "★ %.1f / 10", channel.rating)).font(hk.f(15, .bold)).foregroundColor(hk.gold)
                }
                Text([channel.group, channel.genre].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(hk.f(13)).foregroundColor(hk.dim).lineLimit(3)
            }
        }
    }

    @ViewBuilder
    private var playButtons: some View {
        if let saved = store.progress[channel.url] {
            GradientButton(title: "Devam Et (\(Int(saved) / 60) dk)", icon: "play.fill") { router.open([channel], 0) }
            Button {
                store.clearProgress(channel.url)
                router.open([channel], 0)
            } label: {
                Text("Baştan Başla").font(hk.f(15, .bold)).foregroundColor(.white).frame(maxWidth: .infinity).frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
            }
        } else {
            GradientButton(title: "İzle", icon: "play.fill") { router.open([channel], 0) }
        }
    }

    @ViewBuilder
    private var episodeList: some View {
        if loading {
            HStack { Spacer(); ProgressView(); Spacer() }.padding(30)
        } else if let error {
            VStack(spacing: 10) {
                Text(error).font(hk.f(14)).foregroundColor(hk.accent2)
                Button("Tekrar Dene") { Task { await loadEpisodes() } }
            }
        } else if episodes.isEmpty {
            Text("Bölüm bulunamadı").font(hk.f(14)).foregroundColor(hk.dim)
        } else {
            let resume = episodes.first { store.progress[$0.url] != nil }
            if let resume, let i = episodes.firstIndex(of: resume) {
                GradientButton(title: String(format: "Devam Et · S%02d B%02d", resume.season, resume.episode), icon: "play.fill") {
                    router.open(episodes, i)
                }
            } else {
                GradientButton(title: "İzle · 1. Bölüm", icon: "play.fill") { router.open(episodes, 0) }
            }
            if seasons.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(seasons, id: \.self) { s in Chip(text: "\(s). Sezon", selected: s == season) { season = s } }
                    }
                }
            }
            VStack(spacing: 8) {
                ForEach(Array(episodes.enumerated()), id: \.element.id) { i, e in
                    if e.season == season {
                        Button { router.open(episodes, i) } label: { episodeRow(e) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func episodeRow(_ e: Channel) -> some View {
        HStack(spacing: 12) {
            Text("\(e.episode)").font(hk.f(18, .bold)).foregroundColor(hk.accent).frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.name).font(hk.f(14, .bold)).foregroundColor(.white).lineLimit(2)
                if !e.plot.isEmpty { Text(e.plot).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(2) }
            }
            Spacer()
            if store.progress[e.url] != nil { Image(systemName: "clock.arrow.circlepath").foregroundColor(hk.accent) }
            Image(systemName: "play.circle.fill").font(.system(size: 26)).foregroundColor(.white.opacity(0.85))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(hk.card))
    }

    private func loadEpisodes() async {
        loading = true
        error = nil
        do {
            episodes = try await store.episodes(of: channel)
            season = episodes.first?.season ?? 1
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }
}
