import SwiftUI

/// Live TV or Radio: category chips + channel list.
struct LiveView: View {
    let kind: Kind
    /// These items instead of every channel.
    var preset: [Channel]? = nil
    var title: String? = nil
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.hk) private var hk
    @State private var group: String?
    @State private var query = ""
    @State private var favOnly = false
    @AppStorage("livePreview") private var previewOn = true
    @StateObject private var preview = LivePreviewModel()

    private var all: [Channel] { preset ?? (kind == .radio ? store.radios : store.live) }
    private var usePreview: Bool { kind == .live && previewOn }

    private func tap(_ list: [Channel], _ i: Int) {
        let c = list[i]
        if usePreview && preview.current?.url != c.url { preview.show(c); return }
        preview.stop()
        router.open(list, i)
    }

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
            if usePreview && !all.isEmpty {
                LivePreviewBox(model: preview) { c in
                    preview.stop()
                    router.open(list, list.firstIndex(of: c) ?? 0)
                }
                .padding(.top, 6)
            }
            GroupBar(groups: store.groups(all), selected: $group).padding(.top, 6)
            if all.isEmpty {
                Spacer()
                empty
                Spacer()
            } else {
                List {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                        Button { tap(list, i) } label: { ChannelLine(channel: c, number: i + 1) }
                            .listRowBackground(preview.current?.url == c.url ? hk.accent.opacity(0.16) : Color.clear)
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
        .onDisappear { preview.stop() }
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

/// Films or series: category chips, sort + year filter, poster grid.
struct PosterGridView: View {
    let kind: Kind
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk
    @AppStorage("imdbRatings") private var imdbOn = true
    @State private var group: String?
    @State private var query = ""
    @State private var sort = VodSort.standard
    @State private var year: Int?
    @ObservedObject private var versions = Versions.shared
    @StateObject private var model = VodGridModel()

    private var request: VodGridModel.Request {
        VodGridModel.Request(kind: kind, lists: "\(store.channels.count)|\(store.channels.first?.url ?? "")|\(store.channels.last?.url ?? "")",
                             group: group, query: query, sort: sort, year: year, versions: versions.ready, imdbOn: imdbOn)
    }

    var body: some View {
        ScrollView {
            GroupBar(groups: model.groups, selected: $group).padding(.vertical, 6)
            if model.total > 0 {
                SortYearBar(sort: $sort, year: $year, years: model.years, shown: model.items.count)
                if !model.progress.isEmpty {
                    Text(model.progress).font(hk.f(12)).foregroundColor(hk.dim).padding(.top, 4)
                }
            }
            if model.total == 0 {
                Text(store.loading || !model.loaded ? "Yükleniyor…" : (kind == .movie ? "Listenizde film yok" : "Listenizde dizi yok"))
                    .font(hk.f(15)).foregroundColor(hk.dim).padding(.top, 80)
            } else if model.loaded && model.items.isEmpty {
                Text("Bu seçimle sonuç yok").font(hk.f(15)).foregroundColor(hk.dim).padding(.top, 80)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 108, maximum: 170), spacing: 12, alignment: .top)], spacing: 16) {
                ForEach(model.items) { c in
                    NavigationLink { DetailView(channel: c) } label: { PosterCard(channel: c) }
                        .buttonStyle(.plain)
                        .contextMenu { WatchMenuButton(channel: c) }
                }
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle(kind == .movie ? "Filmler" : "Diziler")
        .searchable(text: $query, prompt: kind == .movie ? "Film ara" : "Dizi ara")
        .refreshable { await store.refresh() }
        .task(id: request) { await model.load(request, store: store) }
        #if targetEnvironment(simulator)
        .onAppear {
            let d = UserDefaults.standard
            if let s = VodSort(rawValue: d.integer(forKey: "hkSort")) { sort = s }
            if d.integer(forKey: "hkYear") > 0 { year = d.integer(forKey: "hkYear") }
        }
        #endif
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
    @State private var tmdb: Double = 0
    @State private var pick: Channel?
    @State private var age = ""
    @State private var freshEps: Set<String> = []
    @ObservedObject private var versions = Versions.shared
    @StateObject private var preview = VodPreviewModel()

    private var isSeries: Bool { channel.isSeriesCard }
    /// 2.9: the film version being played (Dublaj / Altyazı / 4K); the one with a resume point first.
    private var cur: Channel { pick ?? versions.preferred(channel) }
    private var seasons: [Int] { Array(Set(episodes.map(\.season))).sorted() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VodPreviewBand(channel: channel, model: preview)
                    .padding(.horizontal, -16).padding(.top, -16).padding(.bottom, -60)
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
                if let card = store.card(for: channel) {
                    Button { store.toggleWatch(card); Haptics.tap() } label: { Image(systemName: store.inWatchlist(card) ? "bookmark.fill" : "bookmark") }
                        .accessibilityLabel(store.inWatchlist(card) ? "İzleme Listemden çıkar" : "İzleme Listeme ekle")
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { store.toggleFavorite(channel) } label: { Image(systemName: store.isFavorite(channel) ? "heart.fill" : "heart") }
            }
        }
        .task { if isSeries && episodes.isEmpty { await loadEpisodes() } }
        .onAppear { if router.play == nil { preview.start(isSeries ? channel : cur) } }
        .onDisappear { preview.stop() }
        .onChange(of: router.play == nil) { closed in if closed { preview.start(isSeries ? channel : cur) } else { preview.stop() } }
        .task {
            if UserDefaults.standard.object(forKey: "imdbRatings") as? Bool ?? true { imdb = await Imdb.lookup(channel.name, series: channel.kind == .series || isSeries) }
            if channel.rating <= 0 { tmdb = await Tmdb.shared.rating(channel) }
            if channel.kind == .movie && AgeRating.on {
                if let id = imdb?.imdbId, !id.isEmpty { age = await AgeStore.shared.label(id) } else { age = await AgeRating.label(forName: channel.name) }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            RemoteImage(url: channel.logo).frame(width: 130, height: 195).clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.5), radius: 12)
            VStack(alignment: .leading, spacing: 8) {
                Text(isSeries ? "DİZİ" : (channel.kind == .series ? "BÖLÜM" : "FİLM"))
                    .font(hk.f(11, .bold)).tracking(1.2).foregroundColor(.black)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(RoundedRectangle(cornerRadius: 6).fill(hk.accent))
                Text(channel.name).hkTitle(22, lines: 3).foregroundColor(.white)
                HStack(spacing: 6) {
                    if let r = imdb?.rating, r > 0 { ImdbBadge(rating: r, size: 14) }
                    if tmdb > 0 || channel.rating > 0 { TmdbBadge(rating: channel.rating > 0 ? channel.rating : tmdb, size: 14) }
                }
                let warn = AgeRating.warnings(channel.genre + " " + (imdb?.genres ?? ""), age)
                if !age.isEmpty || !warn.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        if !age.isEmpty { AgeBadge(label: age, size: 13) }
                        if !warn.isEmpty { Text("⚠ İçerik uyarısı: " + warn.joined(separator: ", ")).font(hk.f(12)).foregroundColor(Color(hex: 0xFFCF70)) }
                    }
                }
                Text([channel.group, channel.genre].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(hk.f(13)).foregroundColor(hk.dim).lineLimit(3)
            }
        }
    }

    @ViewBuilder
    private var playButtons: some View {
        let vers = versions.of(channel)
        if !vers.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Text("Sürüm:").font(hk.f(13)).foregroundColor(hk.dim)
                    ForEach(vers) { v in
                        Chip(text: (v.ch.url == cur.url ? "✓ " : "") + v.label + (store.progress[v.ch.url] != nil ? " ◔" : ""), selected: v.ch.url == cur.url) { pick = v.ch }
                    }
                }
            }
        }
        if let saved = store.progress[cur.url] {
            GradientButton(title: "Devam Et (\(Int(saved) / 60) dk)", icon: "play.fill") { router.open([cur], 0) }
            Button {
                store.clearProgress(cur.url)
                router.open([cur], 0)
            } label: {
                Text("Baştan Başla").font(hk.f(15, .bold)).foregroundColor(.white).frame(maxWidth: .infinity).frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
            }
        } else {
            GradientButton(title: "İzle", icon: "play.fill") { router.open([cur], 0) }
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
                if freshEps.contains(e.url) {
                    Text("YENİ").font(.system(size: 10, weight: .heavy)).foregroundColor(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0xE50914)))
                }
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
            // 2.13 YENİ BÖLÜM: mark what is new since last time, then count everything as seen.
            freshEps = NewEpisodes.shared.fresh(channel, episodes)
            NewEpisodes.shared.opened(channel, episodes, store: store)
            if let f = episodes.first(where: { freshEps.contains($0.url) }) { season = f.season }
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }
}
