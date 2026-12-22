import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.hk) private var hk
    @State private var discover = false
    @State private var query = ""
    @AppStorage("homeOrder") private var homeOrder = ""
    @AppStorage("homeHidden") private var homeHidden = ""
    @ObservedObject private var versions = Versions.shared
    @ObservedObject private var top10 = Top10.shared
    @ObservedObject private var newEps = NewEpisodes.shared
    @ObservedObject private var recs = Recommend.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if store.loading {
                    HStack(spacing: 10) { ProgressView(); Text("Listeler yükleniyor…").font(hk.f(14)).foregroundColor(hk.dim) }
                        .padding(.horizontal, 16)
                }
                if let err = store.lastError {
                    Text(err).font(hk.f(13)).foregroundColor(hk.accent2).padding(.horizontal, 16)
                }
                if !query.isEmpty {
                    SearchResults(query: query)
                } else {
                    // v1.9 premium Giriş: vitrin, devam et, popüler ligler canlı, popüler filmler/diziler, katalog.
                    let popMovies = versions.merge(store.popular(store.movies))
                    let popSeries = store.popular(store.seriesCards)
                    let featured = featuredPool(popMovies, popSeries)
                    let hidden = HomeSections.hidden(homeHidden)
                    if !hidden.contains("clock") && HomeSections.order(homeOrder).first == "clock" { HeaderClock() }
                    let resume = store.continueWatching.first
                    if featured.isEmpty && resume == nil { hero } else { FeaturedCarousel(items: featured, resume: resume) }
                    // 2.9: bölümler kullanıcının seçtiği sırayla (Ayarlar › Ana sayfa bölümleri).
                    ForEach(HomeSections.order(homeOrder).filter { !hidden.contains($0) }, id: \.self) { id in
                        section(id, popMovies: popMovies, popSeries: popSeries, first: HomeSections.order(homeOrder).first == id)
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Giriş")
        .searchable(text: $query, prompt: "Kanal, film veya dizi ara")
        .refreshable { await store.refresh() }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink { SettingsView() } label: { Image(systemName: "gearshape.fill") }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { discover = true } label: { Text("🎲") }
            }
            ToolbarItem(placement: .navigationBarLeading) {
                NavigationLink { LiveView(kind: .radio) } label: { Image(systemName: "radio.fill") }
            }
            ToolbarItem(placement: .navigationBarLeading) {
                NavigationLink { WatchlistView() } label: { Image(systemName: "bookmark.fill") }
                    .accessibilityLabel("İzleme Listem")
            }
        }
        .sheet(isPresented: $discover) { DiscoverView() }
        // 2.13: "Bugün İlk 10" chart and new episodes, refreshed when the lists change.
        .task(id: store.channels.count) {
            await top10.refresh(store)
            await newEps.refresh(store)
        }
        .task(id: Recommend.signature(store)) { await recs.refresh(store) }
        .task(id: store.channels.count) {
            guard !SpeedLog.homeMarked, !store.channels.isEmpty else { return }
            SpeedLog.homeMarked = true
            SpeedLog.mark(.home, Date().timeIntervalSince(SpeedLog.launch))
        }
    }

    @ViewBuilder
    private func section(_ id: String, popMovies: [Channel], popSeries: [Channel], first: Bool) -> some View {
        switch id {
        case "clock": if !first { HeaderClock() }
        case "continue":
            if !store.continueWatching.isEmpty {
                PosterRow(title: "İzlemeye Devam Et", items: store.continueWatching, showProgress: true, deletable: true)
            }
        case "watchlist":
            let mine = store.watchChannels
            if !mine.isEmpty { PosterRow(title: "🔖 İzleme Listem", items: Array(mine.prefix(30))) }
        case "rec_movies":
            if !recs.shelves.movies.isEmpty { PosterRow(title: recs.shelves.personal ? "🎯 Sana özel filmler" : "⭐ IMDb puanı yüksek filmler", items: recs.shelves.movies) }
        case "rec_series":
            if !recs.shelves.series.isEmpty { PosterRow(title: recs.shelves.personal ? "🎯 Sana özel diziler" : "⭐ IMDb puanı yüksek diziler", items: recs.shelves.series) }
        case "rec_genres":
            ForEach(recs.shelves.genres.filter { !$0.items.isEmpty }) { g in PosterRow(title: "Sevdiğin tür: \(g.label)", items: g.items) }
        case "new_episodes":
            let cards = newEps.cards(store)
            if !cards.isEmpty { PosterRow(title: "🆕 Yeni bölümler", items: cards) }
        case "top10_movies": if !top10.movies.isEmpty { Top10Row(title: "🔟 Bugün İlk 10 · Filmler", items: top10.movies) }
        case "top10_series": if !top10.series.isEmpty { Top10Row(title: "🔟 Bugün İlk 10 · Diziler", items: top10.series) }
        case "platforms": PlatformRow()
        case "live_sport": LiveSportsSection()
        case "pop_movies": if !popMovies.isEmpty { PosterRow(title: "🔥 Popüler Filmler", items: popMovies, ranked: true) }
        case "pop_series": if !popSeries.isEmpty { PosterRow(title: "🔥 Popüler Diziler", items: popSeries, ranked: true) }
        case "recent": if !store.recentlyAdded.isEmpty { PosterRow(title: "Yeni Eklenenler", items: versions.merge(store.recentlyAdded)) }
        case "favorites": if !store.favoriteChannels.isEmpty { ChannelRow(title: "Favoriler", items: store.favoriteChannels) }
        case "discover": discoverCard
        case "stats": stats
        default: EmptyView()
        }
    }

    private func featuredPool(_ m: [Channel], _ s: [Channel]) -> [Channel] {
        let a = m.filter { !$0.logo.isEmpty }.prefix(5), b = s.filter { !$0.logo.isEmpty }.prefix(5)
        var out: [Channel] = []
        for i in 0..<max(a.count, b.count) {
            if i < a.count { out.append(a[a.startIndex + i]) }
            if i < b.count { out.append(b[b.startIndex + i]) }
        }
        return out
    }

    /// Big gradient greeting card.
    private var hero: some View {
        let h = Calendar.current.component(.hour, from: Date())
        let greet = h < 6 ? "İyi geceler" : h < 12 ? "Günaydın" : h < 18 ? "İyi günler" : "İyi akşamlar"
        return VStack(alignment: .leading, spacing: 6) {
            Text(greet).font(hk.f(15)).foregroundColor(.white.opacity(0.85))
            Text("Bugün ne izliyoruz?").font(hk.f(26, .bold)).foregroundColor(.white)
            HStack(spacing: 10) {
                quick("tv.fill", "Canlı TV", 1)
                quick("film.fill", "Filmler", 2)
                quick("play.rectangle.on.rectangle.fill", "Diziler", 3)
            }
            .padding(.top, 8)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24).fill(LinearGradient(colors: [hk.accent.opacity(0.85), hk.accent2.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .padding(.horizontal, 16)
    }

    private func quick(_ icon: String, _ title: String, _ tab: Int) -> some View {
        Button { router.tab = tab } label: {
            Label(title, systemImage: icon).font(hk.f(13, .bold)).foregroundColor(.white)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Capsule().fill(Color.black.opacity(0.25)))
        }
        .buttonStyle(.plain)
    }

    private var discoverCard: some View {
        Button { discover = true } label: {
            HStack(spacing: 14) {
                Text("🎲").font(.system(size: 34))
                VStack(alignment: .leading, spacing: 3) {
                    Text("BUGÜN NE İZLESEM?").font(hk.f(15, .bold)).foregroundColor(.white)
                    Text("Tür, kategori ve puan seç, zarı at").font(hk.f(13)).foregroundColor(hk.dim)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(hk.accent)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18).fill(hk.card))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private var stats: some View {
        HStack(spacing: 10) {
            stat("\(store.live.count)", "Kanal")
            stat("\(store.movies.count)", "Film")
            stat("\(store.seriesCards.count)", "Dizi")
            stat("\(store.radios.count)", "Radyo")
        }
        .padding(.horizontal, 16)
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(hk.f(18, .bold)).foregroundColor(hk.accent)
            Text(l).font(hk.f(12)).foregroundColor(hk.dim)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14).fill(hk.card))
    }
}

/// Horizontal row of posters (films / series).
struct PosterRow: View {
    let title: String
    let items: [Channel]
    var showProgress = false
    /// v1.9 Popüler rows: big gold 1…10 on the posters.
    var ranked = false
    /// İzlemeye Devam Et: 🗑 on each card and "Tümünü sil" (forgets where it was left).
    var deletable = false
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk
    @State private var confirmAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionTitle(text: title)
                if deletable {
                    Button { confirmAll = true } label: {
                        Label("Tümünü sil", systemImage: "trash").font(hk.f(13, .semibold)).foregroundColor(hk.dim)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, c in
                        NavigationLink { DetailView(channel: c) } label: {
                            PosterCard(channel: c, progress: showProgress ? store.progress[c.url] : nil).frame(width: 120)
                                .overlay(alignment: .bottomLeading) {
                                    if ranked && i < 10 {
                                        Text("\(i + 1)").font(.system(size: 52, weight: .black, design: .rounded))
                                            .foregroundColor(Color(hex: 0xF2C45A))
                                            .shadow(color: .black, radius: 2).shadow(color: .black.opacity(0.8), radius: 8, y: 3)
                                            .offset(x: -4, y: -30)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
                        .overlay(alignment: .topLeading) {
                            if deletable {
                                Button { withAnimation { store.forget(c.url) } } label: {
                                    Image(systemName: "trash.fill").font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                                        .frame(width: 30, height: 30).background(Circle().fill(Color.black.opacity(0.65)))
                                }
                                .buttonStyle(.plain)
                                .padding(6)
                            }
                        }
                        .contextMenu {
                            WatchMenuButton(channel: c)
                            if deletable {
                                Button(role: .destructive) { store.forget(c.url) } label: { Label("Sil (kaldığın yeri unut)", systemImage: "trash") }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .confirmationDialog("Tüm film ve dizilerde kaldığın yerler silinsin mi?", isPresented: $confirmAll, titleVisibility: .visible) {
            Button("Tümünü sil", role: .destructive) { store.forgetAllProgress() }
            Button("Vazgeç", role: .cancel) {}
        }
    }
}

/// Horizontal row of channel logos.
struct ChannelRow: View {
    let title: String
    let items: [Channel]
    @EnvironmentObject private var router: Router
    @Environment(\.hk) private var hk

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: title).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, c in
                        if c.isVod {
                            NavigationLink { DetailView(channel: c) } label: { PosterCard(channel: c).frame(width: 110) }
                                .buttonStyle(.plain)
                                .contextMenu { WatchMenuButton(channel: c) }
                        } else {
                            Button { router.open(items.filter { !$0.isVod }, items.filter { !$0.isVod }.firstIndex(of: c) ?? 0) } label: {
                                VStack(spacing: 6) {
                                    RemoteImage(url: c.logo, fit: .fit, placeholder: c.kind == .radio ? "radio" : "tv")
                                        .padding(12)
                                        .frame(width: 110, height: 72)
                                        .background(RoundedRectangle(cornerRadius: 14).fill(hk.card))
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                    Text(c.name).font(hk.f(12)).foregroundColor(.white).lineLimit(1).frame(width: 110)
                                }
                            }
                            .buttonStyle(.plain)
                            .id(i)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

struct PosterCard: View {
    let channel: Channel
    var progress: Double?
    @Environment(\.hk) private var hk
    @AppStorage("imdbRatings") private var imdbOn = true
    /// 2.5: IMDb puanı (cached, else looked up 4 at a time; cancelled when the card scrolls away).
    @State private var imdb: Double = 0
    @State private var tmdb: Double = 0
    @State private var age = ""
    @ObservedObject private var versions = Versions.shared
    @ObservedObject private var newEps = NewEpisodes.shared

    private var imdbEligible: Bool { imdbOn && (channel.kind == .movie || channel.isSeriesCard) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                RemoteImage(url: channel.logo, placeholder: channel.kind == .series ? "play.rectangle" : "film")
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(alignment: .bottom) {
                        if newEps.has(channel) { NewEpisodeBadge().padding(.bottom, 10) }
                    }
                // 2.9: IMDb ve TMDB alt alta, sağ üstte.
                VStack(alignment: .trailing, spacing: 4) {
                    if imdb > 0 { ImdbBadge(rating: imdb) }
                    if tmdb > 0 || channel.rating > 0 { TmdbBadge(rating: channel.rating > 0 ? channel.rating : tmdb) }
                }
                .padding(6)
            }
            .overlay(alignment: .bottomTrailing) {
                if !age.isEmpty { AgeBadge(label: age).padding(6) }
            }
            .overlay(alignment: .bottomLeading) {
                let vb = versions.badge(channel)
                if !vb.isEmpty {
                    Text(vb).font(.system(size: 9, weight: .heavy)).foregroundColor(Color(hex: 0x7FD8FF)).lineLimit(1)
                        .padding(.horizontal, 5).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x061224).opacity(0.85)))
                        .padding(6).padding(.trailing, 40)
                }
            }
            .task(id: channel.url + (imdbOn ? "1" : "0")) {
                imdb = 0
                tmdb = 0
                age = ""
                if imdbEligible { imdb = await Imdb.rating(channel.name, series: channel.kind == .series) }
                if Task.isCancelled { return }
                if channel.rating <= 0 { tmdb = await Tmdb.shared.rating(channel) }
                guard imdbEligible else { return }
                if channel.kind == .movie && !Task.isCancelled { age = await AgeRating.label(forName: channel.name) }
            }
            .overlay(alignment: .bottom) {
                if let progress, progress > 0 {
                    Capsule().fill(hk.accent).frame(height: 4).padding(.horizontal, 8).padding(.bottom, 6)
                        .opacity(0.9)
                }
            }
            Text(channel.name).hkTitle(13, lines: 2).foregroundColor(.white)
        }
    }
}

struct SearchResults: View {
    let query: String
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.hk) private var hk

    var body: some View {
        let r = store.search(query)
        LazyVStack(alignment: .leading, spacing: 4) {
            if r.isEmpty {
                Text(query.count < 2 ? "En az 2 harf yazın" : "Sonuç bulunamadı").font(hk.f(14)).foregroundColor(hk.dim).padding(16)
            }
            ForEach(r) { c in
                if c.isVod {
                    NavigationLink { DetailView(channel: c) } label: { ChannelLine(channel: c) }.buttonStyle(.plain)
                } else {
                    Button { router.open([c], 0) } label: { ChannelLine(channel: c) }.buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
    }
}

/// One list row: logo, name, group, kind.
struct ChannelLine: View {
    let channel: Channel
    var number: Int?
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk

    var body: some View {
        HStack(spacing: 12) {
            if let number {
                Text("\(number)").font(hk.f(13, .bold).monospacedDigit()).foregroundColor(hk.dim).frame(width: 34, alignment: .trailing)
            }
            RemoteImage(url: channel.logo, fit: channel.isVod ? .fill : .fit, placeholder: icon)
                .padding(channel.isVod ? 0 : 6)
                .frame(width: channel.isVod ? 44 : 64, height: channel.isVod ? 64 : 44)
                .background(RoundedRectangle(cornerRadius: 10).fill(hk.card))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(channel.name).font(hk.f(15, .bold)).foregroundColor(.white).lineLimit(1)
                Text(channel.group).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(1)
            }
            Spacer(minLength: 4)
            if store.isFavorite(channel) { Image(systemName: "heart.fill").font(.system(size: 13)).foregroundColor(hk.accent) }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private var icon: String {
        switch channel.kind {
        case .live: return "tv"
        case .radio: return "radio"
        case .movie: return "film"
        case .series: return "play.rectangle"
        }
    }
}
