import SwiftUI
import WebKit

private let imdbYellow = Color(hex: 0xF5C518)

// MARK: - Katalog sekmesi

struct CatalogView: View {
    @EnvironmentObject private var store: Store
    @ObservedObject private var remote = RemoteConfig.shared
    @Environment(\.hk) private var hk
    @State private var genre = 0
    @State private var rows: [CatalogRow] = []
    @State private var loading = false
    @State private var query = ""
    @State private var results: [CatalogItem]?
    @State private var youtube: YTRequest?

    static let genres: [(String, String)] = [
        ("Tümü", ""), ("Aksiyon", "Action"), ("Komedi", "Comedy"), ("Dram", "Drama"), ("Gerilim", "Thriller"), ("Korku", "Horror"),
        ("Bilim Kurgu", "Sci-Fi"), ("Animasyon", "Animation"), ("Suç", "Crime"), ("Romantik", "Romance"), ("Aile", "Family"), ("Belgesel", "Documentary"),
    ]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                searchBar
                genreBar
                if let results {
                    CatalogShelf(row: CatalogRow(id: "search", title: "Arama: \(query) (\(results.count))", items: results))
                }
                if loading && rows.isEmpty {
                    HStack { Spacer(); ProgressView(); Spacer() }.padding(40)
                } else if rows.isEmpty && !loading {
                    Text("Katalog yüklenemedi. İnternet bağlantını kontrol et.").font(hk.f(14)).foregroundColor(hk.dim).padding(16)
                }
                ForEach(rows) { r in CatalogShelf(row: r) }
            }
            .padding(.vertical, 12)
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Katalog")
        .toolbar {
            if remote.youtube {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { youtube = YTRequest(video: nil, search: nil) } label: { Image(systemName: "play.rectangle.fill") }
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink { ServicesView() } label: { Image(systemName: "puzzlepiece.extension.fill") }
            }
        }
        .sheet(item: $youtube) { r in YouTubeView(request: r) }
        .task { if rows.isEmpty { await load() } }
        .refreshable { await load() }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundColor(hk.dim)
            TextField("IMDb ve sunucularında ara…", text: $query)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { Task { await search() } }
            if results != nil {
                Button { results = nil; query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(hk.dim) }
            }
        }
        .padding(.horizontal, 14).frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 14).fill(hk.card))
        .padding(.horizontal, 16)
    }

    private var genreBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.genres.indices, id: \.self) { i in
                    Chip(text: Self.genres[i].0, selected: i == genre) {
                        genre = i
                        Task { await load() }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @MainActor
    private func search() async {
        let q = query.trimmed
        guard !q.isEmpty else { results = nil; return }
        var out: [CatalogItem] = []
        for a in MediaServers.accounts { out += await MediaServers.search(a, q) }
        async let m = Imdb.search(q, series: false)
        async let s = Imdb.search(q, series: true)
        async let ad = Addons.search(q)
        out += Array(await m.prefix(20)) + Array(await s.prefix(20)) + (await ad)
        results = out
    }

    @MainActor
    private func load() async {
        loading = true
        let g = Self.genres[genre].1
        let pre = g.isEmpty ? "" : Self.genres[genre].0 + " · "
        let extra = g.isEmpty ? "" : "genre=" + g
        async let pm = Imdb.catalog(series: false, id: "top", extra: extra)
        async let ps = Imdb.catalog(series: true, id: "top", extra: extra)
        async let tm = Imdb.catalog(series: false, id: "imdbRating", extra: extra)
        async let ts = Imdb.catalog(series: true, id: "imdbRating", extra: extra)
        var out: [CatalogRow] = []
        var tail: [CatalogRow] = []
        if g.isEmpty {
            for a in MediaServers.accounts { out += await MediaServers.rows(a) }
            var feat: [CatalogItem] = []
            for id in remote.featured { if let m = await Imdb.meta(id, series: false) { feat.append(m) } }
            if !feat.isEmpty { out.append(CatalogRow(id: "featured", title: "✦ GÖKTÜRKSS Seçkisi", items: feat)) }
            tail = await Trakt.rows() + Addons.rows()
        }
        out.append(CatalogRow(id: "pm", title: pre + "IMDb · Popüler filmler", items: await pm))
        out.append(CatalogRow(id: "ps", title: pre + "IMDb · Popüler diziler", items: await ps))
        if g.isEmpty {
            let year = Calendar.current.component(.year, from: Date())
            out.append(CatalogRow(id: "ny", title: "Bu yılın filmleri", items: await Imdb.catalog(series: false, id: "year", extra: "genre=\(year)")))
        }
        out += tail
        out.append(CatalogRow(id: "tm", title: pre + "IMDb · Öne çıkan filmler", items: await tm))
        out.append(CatalogRow(id: "ts", title: pre + "IMDb · Öne çıkan diziler", items: await ts))
        rows = out.filter { !$0.items.isEmpty }
        loading = false
    }
}

struct CatalogShelf: View {
    let row: CatalogRow
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: row.title).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(row.items) { it in
                        NavigationLink { CatalogDetailView(item: it) } label: { CatalogCard(item: it).frame(width: 124) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

struct CatalogCard: View {
    let item: CatalogItem
    @Environment(\.hk) private var hk
    @State private var lateRating: Double = 0

    private var rating: Double { item.rating > 0 ? item.rating : lateRating }
    private var sub: String {
        [String(item.year.prefix(4)), item.genres.components(separatedBy: ", ").first ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            RemoteImage(url: item.poster, placeholder: item.series ? "play.rectangle" : "film")
                .aspectRatio(2 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .topTrailing) {
                    if rating > 0 {
                        Text(String(format: (item.isServer && item.imdbId.isEmpty) ? "★ %.1f" : "IMDb %.1f", rating))
                            .font(.system(size: 10, weight: .heavy)).foregroundColor(.black)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6).fill(imdbYellow)).padding(6)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if !item.badge.isEmpty {
                        Text(item.badge).font(.system(size: 10, weight: .bold)).foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.7))).padding(6)
                    } else if item.isAddon {
                        Text("🧩").font(.system(size: 12)).padding(6)
                    }
                }
                .overlay(alignment: .bottom) {
                    if item.progress > 0.01 && item.progress < 0.98 {
                        GeometryReader { g in
                            Capsule().fill(hk.accent).frame(width: g.size.width * item.progress, height: 4)
                        }
                        .frame(height: 4).padding(.horizontal, 8).padding(.bottom, 6)
                    }
                }
            Text(item.title).font(hk.f(13, .bold)).foregroundColor(.white).lineLimit(2)
            if !sub.isEmpty { Text(sub).font(hk.f(11)).foregroundColor(hk.dim).lineLimit(1) }
        }
        .task(id: item.id) {
            if item.rating <= 0, !item.imdbId.isEmpty, let m = await Imdb.meta(item.imdbId, series: item.series) { lateRating = m.rating }
        }
    }
}

// MARK: - Seçim penceresi (bölümler, kaynaklar)

struct PickRow: Identifiable {
    let id: Int
    let title: String
    let sub: String
    let trailing: String
}

struct PickData: Identifiable {
    let id = UUID()
    let title: String
    let sections: [(String, [PickRow])]
    let onPick: (Int) -> Void
}

struct PickSheet: View {
    let data: PickData
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hk) private var hk

    var body: some View {
        NavigationStack {
            List {
                ForEach(data.sections.indices, id: \.self) { si in
                    Section(data.sections[si].0) {
                        ForEach(data.sections[si].1) { r in
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { data.onPick(r.id) }
                            } label: { line(r) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(hk.bg.ignoresSafeArea())
            .navigationTitle(data.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
        }
    }

    private func line(_ r: PickRow) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(r.title).font(hk.f(15, .bold)).foregroundColor(.white).lineLimit(3)
                if !r.sub.isEmpty { Text(r.sub).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(2) }
            }
            Spacer()
            Text(r.trailing).font(hk.f(13, .bold)).foregroundColor(hk.accent)
        }
    }
}

// MARK: - Katalog ayrıntısı

struct CatalogDetailView: View {
    @State private var item: CatalogItem
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.hk) private var hk
    @Environment(\.openURL) private var openURL
    @State private var inLists: [Channel] = []
    @State private var pick: PickData?
    @State private var youtube: YTRequest?
    @State private var message: String?
    @State private var traktOn = false
    @State private var busy = false
    @State private var serverRating: Double = 0

    init(item: CatalogItem) { _item = State(initialValue: item) }

    private var account: ServerAccount? { MediaServers.byId(item.serverAcc) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                actions
                if let message { Text(message).font(hk.f(13)).foregroundColor(hk.accent2) }
                Text(item.plot.isEmpty ? "Özet yok." : item.plot).font(hk.f(15)).foregroundColor(.white.opacity(0.85))
                if !item.director.isEmpty { Text("Yönetmen: " + item.director).font(hk.f(13)).foregroundColor(hk.dim) }
                if !item.cast.isEmpty { Text("Oyuncular: " + item.cast).font(hk.f(13)).foregroundColor(hk.dim) }
            }
            .padding(16)
        }
        .background(
            ZStack(alignment: .top) {
                hk.bg
                RemoteImage(url: item.backdrop.nonEmpty(item.poster)).frame(height: 420).blur(radius: 30).opacity(0.4)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            }
            .ignoresSafeArea()
        )
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $pick) { p in PickSheet(data: p).environment(\.hk, hk) }
        .sheet(item: $youtube) { r in YouTubeView(request: r) }
        .task { await enrich() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            RemoteImage(url: item.poster).frame(width: 130, height: 195).clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.5), radius: 12)
            VStack(alignment: .leading, spacing: 8) {
                Text(item.series ? "DİZİ" : "FİLM")
                    .font(hk.f(11, .bold)).tracking(1.2).foregroundColor(.black)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(RoundedRectangle(cornerRadius: 6).fill(hk.accent))
                Text(item.title).font(hk.f(22, .bold)).foregroundColor(.white).lineLimit(4)
                let r = item.isServer && serverRating > 0 ? serverRating : item.rating
                if r > 0 {
                    Text(String(format: "IMDb ★ %.1f", r)).font(.system(size: 14, weight: .heavy)).foregroundColor(.black)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(RoundedRectangle(cornerRadius: 6).fill(imdbYellow))
                }
                Text([item.year, item.runtime, item.genres, account.map { "\($0.icon) \($0.name)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(hk.f(13)).foregroundColor(hk.dim).lineLimit(3)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        VStack(spacing: 10) {
            primary
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if (!item.imdbId.isEmpty || item.isAddon) && Addons.hasStreams {
                        pillButton("puzzlepiece.extension.fill", "Kaynaklar") { Task { await addonSources() } }
                    }
                    pillButton("film.stack", "Fragman") {
                        if let t = item.trailers.first { youtube = YTRequest(video: t, search: nil) }
                        else { youtube = YTRequest(video: nil, search: "\(item.title) \(item.year.prefix(4)) fragman") }
                    }
                    if Trakt.signedIn && !item.imdbId.isEmpty {
                        pillButton(traktOn ? "checkmark" : "plus", "Trakt") {
                            Task {
                                if await Trakt.setWatchlist(item, add: !traktOn) { traktOn.toggle() } else { message = "Trakt'a ulaşılamadı" }
                            }
                        }
                    }
                    if !item.imdbId.isEmpty, let u = URL(string: "https://www.imdb.com/title/\(item.imdbId)/") {
                        pillButton("link", "IMDb") { openURL(u) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var primary: some View {
        if item.isServer {
            if item.episode {
                GoldActionButton(title: "Devam et " + item.badge, busy: busy) { Task { await playServer(item.serverItem) } }
                Button { Task { await serverEpisodes(series: nil, from: item.serverItem) } } label: { secondaryLabel("Bölümler") }
            } else if item.series {
                GoldActionButton(title: "Bölümler", busy: busy) { Task { await serverEpisodes(series: item.serverItem, from: nil) } }
            } else {
                GoldActionButton(title: "İzle", busy: busy) { Task { await playServer(item.serverItem) } }
            }
        } else if let first = inLists.first {
            if item.series {
                NavigationLink { DetailView(channel: first) } label: { secondaryLabel("Listende izle" + (inLists.count > 1 ? " (\(inLists.count))" : "")) }
            } else {
                GoldActionButton(title: "Listende izle" + (inLists.count > 1 ? " (\(inLists.count))" : ""), busy: false) { playFromLists() }
            }
        } else if !MediaServers.accounts.isEmpty {
            Button { Task { await findOnServers() } } label: { secondaryLabel("🔎 Sunucularımda ara") }
        }
    }

    private func pillButton(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(hk.f(14, .bold)).foregroundColor(.white)
                .padding(.horizontal, 14).frame(height: 40)
                .background(Capsule().fill(hk.card)).overlay(Capsule().stroke(Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }

    private func secondaryLabel(_ t: String) -> some View {
        Text(t).font(hk.f(15, .bold)).foregroundColor(.white).frame(maxWidth: .infinity).frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
    }

    // MARK: actions

    @MainActor
    private func enrich() async {
        if !item.isServer { await findInLists() }
        guard !item.imdbId.isEmpty, let m = await Imdb.meta(item.imdbId, series: item.series) else { return }
        var it = item
        serverRating = m.rating
        if it.plot.isEmpty { it.plot = m.plot }
        if !it.isServer && m.rating > 0 { it.rating = m.rating }
        if it.genres.isEmpty { it.genres = m.genres }
        if it.runtime.isEmpty { it.runtime = m.runtime }
        if it.trailers.isEmpty { it.trailers = m.trailers }
        if it.cast.isEmpty { it.cast = m.cast }
        if it.director.isEmpty { it.director = m.director }
        if it.backdrop.isEmpty { it.backdrop = m.backdrop }
        if it.poster.isEmpty { it.poster = m.poster }
        if it.year.isEmpty { it.year = m.year }
        item = it
    }

    @MainActor
    private func findInLists() async {
        let pool = item.series ? store.seriesCards : store.movies
        let want = item.title.folded
        let year = String(item.year.prefix(4))
        guard want.count >= 2 else { return }
        let found = await Task.detached(priority: .userInitiated) { () -> [Channel] in
            var out: [Channel] = []
            for c in pool {
                guard c.name.folded.contains(want) else { continue }
                let (t, y) = Imdb.cleanTitle(c.name)
                let f = t.folded
                let nameOk = f == want || (want.count >= 4 && (f.hasPrefix(want) || want.hasPrefix(f)) && abs(f.count - want.count) <= 3)
                if nameOk && (y.isEmpty || year.isEmpty || y == year) { out.append(c) }
                if out.count >= 20 { break }
            }
            return out
        }.value
        inLists = found
    }

    private func playFromLists() {
        if inLists.count == 1 { router.open(inLists, 0); return }
        let rows = inLists.enumerated().map { PickRow(id: $0.offset, title: $0.element.name, sub: $0.element.group, trailing: "▶") }
        let list = inLists
        pick = PickData(title: "Hangisini izleyelim?", sections: [("", rows)]) { i in router.open(list, i) }
    }

    @MainActor
    private func findOnServers() async {
        let want = item.title.folded
        var hits: [CatalogItem] = []
        for a in MediaServers.accounts {
            hits += await MediaServers.search(a, item.title).filter { ($0.imdbId == item.imdbId && !item.imdbId.isEmpty) || $0.title.folded == want }
        }
        guard var h = hits.first else { message = "Sunucularında bulunamadı"; return }
        if h.imdbId.isEmpty { h.imdbId = item.imdbId }
        item = h
        message = nil
    }

    @MainActor
    private func playServer(_ id: String) async {
        guard let acc = account else { return }
        busy = true
        defer { busy = false }
        do {
            let url = try await MediaServers.streamUrl(acc, id)
            if item.episode, let sid = await MediaServers.seriesOf(acc, id),
               let eps = try? await MediaServers.episodes(acc, sid), let i = eps.firstIndex(where: { $0.id == id }) {
                playEpisodes(eps, i, sid)
                return
            }
            router.open([item.channel(url: url)], 0)
        } catch {
            message = error.localizedDescription
        }
    }

    private func playEpisodes(_ eps: [ServerEpisode], _ i: Int, _ sid: String) {
        let it = item
        let list = eps.map { e -> Channel in
            var c = it.channel(url: e.url, name: "\(it.title) · S\(e.season) B\(e.episode)" + (e.title.isEmpty ? "" : " · \(e.title)"),
                               season: e.season, episode: e.episode, seriesKey: "srv:\(it.serverAcc):\(sid)")
            c.plot = e.plot
            if !e.thumb.isEmpty { c.logo = e.thumb }
            return c
        }
        router.open(list, i)
    }

    @MainActor
    private func serverEpisodes(series: String?, from: String?) async {
        guard let acc = account else { return }
        var sid = series
        if sid == nil, let from { sid = await MediaServers.seriesOf(acc, from) }
        guard let sid else { return }
        busy = true
        defer { busy = false }
        guard let eps = try? await MediaServers.episodes(acc, sid), !eps.isEmpty else { message = "Bölüm bulunamadı"; return }
        let seasons = Array(Set(eps.map { $0.season })).sorted()
        let sections = seasons.map { s -> (String, [PickRow]) in
            let rows = eps.enumerated().filter { $0.element.season == s }.map { e in
                PickRow(id: e.offset, title: "\(e.element.episode). \(e.element.title)", sub: e.element.plot,
                        trailing: e.element.progress > 0.95 ? "✓" : e.element.progress > 0.01 ? "%\(Int(e.element.progress * 100))" : "▶")
            }
            return ("\(s). Sezon", rows)
        }
        pick = PickData(title: item.title, sections: sections) { i in playEpisodes(eps, i, sid) }
    }

    @MainActor
    private func addonSources() async {
        let id = item.addonId.nonEmpty(item.imdbId)
        let type = item.addonType.nonEmpty(item.series ? "series" : "movie")
        if type != "series" { await pickStream(type: type, id: id, label: item.title); return }
        busy = true
        let vids = await Addons.videos(item)
        busy = false
        guard !vids.isEmpty else { message = "Bölüm listesi bulunamadı"; return }
        let seasons = Array(Set(vids.map { $0.season })).sorted { ($0 == 0 ? 999 : $0) < ($1 == 0 ? 999 : $1) }
        let sections = seasons.map { s -> (String, [PickRow]) in
            let rows = vids.enumerated().filter { $0.element.season == s }.map { v in
                PickRow(id: v.offset, title: "\(v.element.episode). \(v.element.title)", sub: v.element.released, trailing: "🧩")
            }
            return (s == 0 ? "Özel" : "\(s). Sezon", rows)
        }
        let title = item.title
        pick = PickData(title: title, sections: sections) { i in
            let v = vids[i]
            Task { await pickStream(type: "series", id: v.id, label: "\(title) · S\(v.season) B\(v.episode)") }
        }
    }

    @MainActor
    private func pickStream(type: String, id: String, label: String) async {
        busy = true
        message = "Kaynaklar aranıyor…"
        let list = await Addons.streams(type: type, id: id)
        busy = false
        guard !list.isEmpty else { message = "Eklentilerinde bu içerik için oynatılabilir kaynak yok"; return }
        message = nil
        let rows = list.enumerated().map { PickRow(id: $0.offset, title: $0.element.title, sub: $0.element.addon, trailing: "▶") }
        let it = item
        pick = PickData(title: "\(label) · Kaynaklar (\(list.count))", sections: [("", rows)]) { i in
            let s = list[i]
            router.open([it.channel(url: s.url, name: label, group: s.addon, userAgent: s.userAgent, referrer: s.referrer)], 0)
        }
    }
}

/// Large gold button used for the main action on detail pages.
struct GoldActionButton: View {
    let title: String
    let busy: Bool
    let action: () -> Void
    @Environment(\.hk) private var hk
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if busy { ProgressView().tint(.black) } else { PlayGlyph().frame(width: 22, height: 22) }
                Text(title).font(hk.f(16, .bold))
            }
            .foregroundColor(Color(hex: 0x1A1204))
            .frame(maxWidth: .infinity).frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 16).fill(GoldPlayButton.gold))
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

// MARK: - YouTube (uygulama içinde)

struct YTRequest: Identifiable {
    let id = UUID()
    let video: String?
    let search: String?

    var url: URL {
        if let video, !video.isEmpty { return URL(string: "https://m.youtube.com/watch?v=\(video)")! }
        if let search, !search.isEmpty { return URL(string: "https://m.youtube.com/results?search_query=\(Api.enc(search))")! }
        return URL(string: "https://m.youtube.com/")!
    }
}

struct YouTubeView: View {
    let request: YTRequest
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            YouTubeWeb(url: request.url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("YouTube")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}

struct YouTubeWeb: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.allowsPictureInPictureMediaPlayback = true
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.allowsBackForwardNavigationGestures = true
        w.isOpaque = false
        w.backgroundColor = .black
        w.load(URLRequest(url: url))
        return w
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

// MARK: - Ayarlar › Katalog & Servisler

struct ServicesView: View {
    @Environment(\.hk) private var hk
    @Environment(\.openURL) private var openURL
    @ObservedObject private var remote = RemoteConfig.shared
    @State private var accounts = MediaServers.accounts
    @State private var addons = Addons.all
    @State private var embyType: String?
    @State private var plexManual = false
    @State private var plexCode: String?
    @State private var addonUrl = ""
    @State private var traktId = Trakt.clientId
    @State private var traktSecret = Trakt.clientSecret
    @State private var traktCode: String?
    @State private var traktUrl = ""
    @State private var signedIn = Trakt.signedIn
    @State private var note: String?
    @State private var youtube: YTRequest?

    var body: some View {
        List {
            if let note {
                Section { Text(note).font(hk.f(14)).foregroundColor(hk.accent) }
            }
            serversSection
            addonsSection
            traktSection
            Section {
                if remote.youtube {
                    Button { youtube = YTRequest(video: nil, search: nil) } label: { Label("YouTube'u aç", systemImage: "play.rectangle.fill") }
                }
                HStack {
                    Label("IMDb puanları", systemImage: "star.fill")
                    Spacer()
                    Text("Açık · anahtarsız").font(hk.f(12)).foregroundColor(hk.dim)
                }
            } header: { Text("YouTube & IMDb") }
            Section {
                HStack {
                    Text("Cihaz kimliği")
                    Spacer()
                    Text(RemoteConfig.deviceId).font(.system(.body, design: .monospaced)).foregroundColor(hk.accent)
                }
                Button { UIPasteboard.general.string = RemoteConfig.deviceId; note = "Cihaz kimliği kopyalandı" } label: { Label("Kimliği kopyala", systemImage: "doc.on.doc") }
                Button {
                    Task { note = await remote.refresh() ? "Uzaktan ayarlar güncellendi" : "Ulaşılamadı" }
                } label: { Label("Duyuruları yenile", systemImage: "arrow.clockwise") }
            } header: { Text("Yönetim paneli") } footer: { Text("Yönetim panelinde bu cihazı tanımak ve gerekirse engellemek için kullanılır.") }
        }
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Katalog & Servisler")
        .sheet(item: Binding(get: { embyType.map { EmbyType(type: $0) } }, set: { embyType = $0?.type })) { t in
            ServerLoginSheet(type: t.type) { acc in MediaServers.add(acc); accounts = MediaServers.accounts; note = "Bağlandı: \(acc.name)" }
                .environment(\.hk, hk)
        }
        .sheet(isPresented: $plexManual) {
            ServerLoginSheet(type: "plex") { acc in MediaServers.add(acc); accounts = MediaServers.accounts; note = "Bağlandı: \(acc.name)" }
                .environment(\.hk, hk)
        }
        .sheet(item: $youtube) { r in YouTubeView(request: r) }
    }

    private var serversSection: some View {
        Section {
            ForEach(accounts) { a in
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(a.icon) \(a.name)").font(hk.f(15, .bold))
                    Text("\(a.label) · \(a.server)" + (a.user.isEmpty ? "" : " · \(a.user)")).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(1)
                }
            }
            .onDelete { idx in
                idx.map { accounts[$0].id }.forEach(MediaServers.remove)
                accounts = MediaServers.accounts
            }
            Button { embyType = "jellyfin" } label: { Label("🪼 Jellyfin sunucusu ekle", systemImage: "plus.circle.fill") }
            Button { embyType = "emby" } label: { Label("🟢 Emby sunucusu ekle", systemImage: "plus.circle.fill") }
            Button { Task { await plexLink() } } label: { Label("🟠 Plex hesabını bağla", systemImage: "link.circle.fill") }
            Button { plexManual = true } label: { Label("Plex (adres + token)", systemImage: "plus.circle") }
            if let plexCode {
                VStack(spacing: 8) {
                    Text("plex.tv/link adresinde bu kodu gir:").font(hk.f(13)).foregroundColor(hk.dim)
                    Text(plexCode).font(.system(size: 34, weight: .bold, design: .monospaced)).tracking(6).foregroundColor(hk.gold)
                    ProgressView()
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
        } header: { Text("Medya sunucuları") } footer: { Text("Kendi Jellyfin, Emby ve Plex arşivin Katalog sekmesinde görünür. Silmek için sola kaydır.") }
    }

    private var addonsSection: some View {
        Section {
            ForEach(addons) { a in
                VStack(alignment: .leading, spacing: 3) {
                    Text("🧩 \(a.name)" + (a.version.isEmpty ? "" : " v\(a.version)")).font(hk.f(15, .bold))
                    Text([a.description, a.base].filter { !$0.isEmpty }.joined(separator: " · ")).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(2)
                }
            }
            .onDelete { idx in
                idx.map { addons[$0].id }.forEach(Addons.remove)
                addons = Addons.all
            }
            HStack {
                TextField("https://…/manifest.json", text: $addonUrl)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Ekle") {
                    let u = addonUrl
                    Task {
                        do {
                            let a = try await Addons.add(u)
                            addons = Addons.all
                            addonUrl = ""
                            note = "Eklendi: \(a.name)"
                        } catch { note = error.localizedDescription }
                    }
                }
                .disabled(addonUrl.trimmed.isEmpty)
            }
        } header: { Text("Eklentiler (medya kaynakları)") } footer: {
            Text("Stremio eklenti protokolüyle uyumlu kendi kaynaklarını ekle: katalogları Katalog sekmesinde, kaynakları film/dizi sayfasındaki \"Kaynaklar\" düğmesinde. Uygulama hiçbir eklentiyle gelmez; eklediğin kaynağın içeriğinden sen sorumlusun. Yalnızca doğrudan video bağlantıları oynatılır (torrent yok).")
        }
    }

    private var traktSection: some View {
        Section {
            TextField("Client ID", text: $traktId).textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField("Client Secret", text: $traktSecret)
            Button("Anahtarı kaydet") { Trakt.clientId = traktId; Trakt.clientSecret = traktSecret; note = "Trakt anahtarı kaydedildi" }
            if !Trakt.clientId.isEmpty {
                if signedIn {
                    Button(role: .destructive) { Trakt.signOut(); signedIn = false } label: { Text("Çıkış yap (\(Trakt.user.nonEmpty("Trakt")))") }
                } else {
                    Button { Task { await traktLogin() } } label: { Label("Trakt hesabına giriş yap", systemImage: "person.crop.circle.badge.checkmark") }
                }
            }
            if let traktCode {
                VStack(spacing: 8) {
                    Text("\(traktUrl) adresinde bu kodu gir:").font(hk.f(13)).foregroundColor(hk.dim)
                    Text(traktCode).font(.system(size: 30, weight: .bold, design: .monospaced)).tracking(4).foregroundColor(hk.gold)
                    ProgressView()
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
        } header: { Text("Trakt") } footer: {
            Text("trakt.tv › Settings › Your API Apps › New Application (Redirect URI: urn:ietf:wg:oauth:2.0:oob). Trend listeler ve izleme listen Katalog'a gelir.")
        }
    }

    @MainActor
    private func plexLink() async {
        guard let pin = try? await MediaServers.plexPin() else { note = "Plex'e ulaşılamadı"; return }
        let id = pin.0, code = pin.1
        plexCode = code
        if let u = URL(string: "https://plex.tv/link") { openURL(u) }
        let until = Date().addingTimeInterval(600)
        while plexCode != nil && Date() < until {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let tok = await MediaServers.plexPinToken(id) else { continue }
            let list = await MediaServers.plexServers(tok)
            plexCode = nil
            if list.isEmpty { note = "Bu Plex hesabında ulaşılabilir sunucu yok"; return }
            list.forEach(MediaServers.add)
            accounts = MediaServers.accounts
            note = "Bağlandı: " + list.map { $0.name }.joined(separator: ", ")
            return
        }
        plexCode = nil
    }

    @MainActor
    private func traktLogin() async {
        guard !Trakt.clientSecret.isEmpty else { note = "Önce Client Secret'ı girip kaydet"; return }
        guard let d = try? await Trakt.startDevice(), !d.str("device_code").isEmpty else { note = "Trakt: Client ID geçersiz"; return }
        traktCode = d.str("user_code")
        traktUrl = d.str("verification_url").nonEmpty("https://trakt.tv/activate")
        if let u = URL(string: traktUrl) { openURL(u) }
        let interval = max(d.num("interval"), 5)
        let until = Date().addingTimeInterval(max(d.num("expires_in"), 600))
        while traktCode != nil && Date() < until {
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            do {
                if try await Trakt.pollDevice(d.str("device_code")) {
                    traktCode = nil
                    signedIn = true
                    note = "Trakt: " + Trakt.user.nonEmpty("giriş yapıldı")
                    return
                }
            } catch {
                traktCode = nil
                note = error.localizedDescription
                return
            }
        }
        traktCode = nil
    }
}

private struct EmbyType: Identifiable {
    let type: String
    var id: String { type }
}

/// Jellyfin / Emby (user + password) or Plex (address + token) form.
struct ServerLoginSheet: View {
    let type: String
    let onDone: (ServerAccount) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hk) private var hk
    @State private var server = ""
    @State private var user = ""
    @State private var pass = ""
    @State private var busy = false
    @State private var error: String?

    private var label: String { type == "plex" ? "Plex" : type == "emby" ? "Emby" : "Jellyfin" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(type == "plex" ? "Adres (ör. 192.168.1.20:32400)" : "Adres (ör. 192.168.1.20:8096)", text: $server).keyboardType(.URL)
                    if type == "plex" {
                        SecureField("X-Plex-Token", text: $pass)
                    } else {
                        TextField("Kullanıcı adı", text: $user)
                        SecureField("Şifre", text: $pass)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                if let error { Text(error).foregroundColor(hk.accent2) }
                Section {
                    Button { Task { await connect() } } label: {
                        HStack { Spacer(); if busy { ProgressView() } else { Text("Bağlan").bold() }; Spacer() }
                    }
                    .disabled(busy || server.trimmed.isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background(hk.bg.ignoresSafeArea())
            .navigationTitle("\(label) sunucusu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } } }
        }
    }

    @MainActor
    private func connect() async {
        busy = true
        error = nil
        do {
            let acc = type == "plex"
                ? try await MediaServers.plexManual(server: server, token: pass.trimmed)
                : try await MediaServers.loginEmby(type: type, server: server, user: user.trimmed, pass: pass)
            busy = false
            onDone(acc)
            dismiss()
        } catch {
            self.error = "Bağlanamadı: " + error.localizedDescription
            busy = false
        }
    }
}
