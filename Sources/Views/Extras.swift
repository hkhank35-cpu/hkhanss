import SwiftUI
import AVKit
import AVFoundation

// 2.9.0 — Android 7.23/7.24 yenilikleri: platform kutuları, IMDb + TMDB, film sürümleri, yaş etiketleri,
// ana sayfa bölümleri, saat/tarih/gün ve canlı TV önizleme.

private func trNorm(_ s: String) -> String {
    s.lowercased(with: Locale(identifier: "tr_TR")).replacingOccurrences(of: "ı", with: "i")
}

// MARK: - Platformlar

struct StreamPlatform: Identifiable, Hashable {
    let id: String
    let name: String
    let keys: [String]
    let image: String?
    let word: String?
    let top: UInt32
    let bottom: UInt32
}

enum Platforms {
    static let all: [StreamPlatform] = [
        StreamPlatform(id: "netflix", name: "Netflix", keys: ["netflix", "nflx"], image: "plat_netflix", word: nil, top: 0x141414, bottom: 0x000000),
        StreamPlatform(id: "prime", name: "Prime Video", keys: ["prime video", "amazon", "prime"], image: "plat_prime", word: nil, top: 0xEDF2F8, bottom: 0xDDE5EF),
        StreamPlatform(id: "disney", name: "Disney+", keys: ["disney", "pixar", "marvel"], image: "plat_disney", word: nil, top: 0x0E2A4F, bottom: 0x2D86A8),
        StreamPlatform(id: "hbo", name: "HBO Max", keys: ["hbo", "hbo max", "hbomax"], image: "plat_hbo", word: nil, top: 0x2A1B6E, bottom: 0x0B0B2B),
        StreamPlatform(id: "apple", name: "Apple TV+", keys: ["apple tv", "apple"], image: "plat_apple", word: nil, top: 0x2E2E33, bottom: 0x1C1C20),
        StreamPlatform(id: "blutv", name: "BluTV", keys: ["blutv", "blu tv"], image: "plat_blutv", word: nil, top: 0x1B2A6B, bottom: 0x2E6BD8),
        // 2.11: the other platforms Android has (square app icon on the brand colour).
        StreamPlatform(id: "exxen", name: "Exxen", keys: ["exxen"], image: "plat_exxen", word: nil, top: 0xFFD200, bottom: 0xFFD200),
        StreamPlatform(id: "gain", name: "Gain", keys: ["gain"], image: "plat_gain", word: nil, top: 0x101010, bottom: 0x101010),
        StreamPlatform(id: "tod", name: "TOD", keys: ["tod", "bein connect", "digiturk"], image: "plat_tod", word: nil, top: 0x1A0838, bottom: 0x1A0838),
        StreamPlatform(id: "tabii", name: "tabii", keys: ["tabii", "trt"], image: "plat_tabii", word: nil, top: 0x07131F, bottom: 0x07131F),
        StreamPlatform(id: "paramount", name: "Paramount+", keys: ["paramount"], image: "plat_paramount", word: nil, top: 0x0064FF, bottom: 0x0A3FB8),
        StreamPlatform(id: "tvplus", name: "TV+", keys: ["tv+", "tvplus", "tv plus"], image: "plat_tvplus", word: nil, top: 0x1C1650, bottom: 0x1C1650),
        StreamPlatform(id: "puhu", name: "puhutv", keys: ["puhu"], image: "plat_puhu", word: nil, top: 0x15002E, bottom: 0x15002E),
        StreamPlatform(id: "mubi", name: "MUBI", keys: ["mubi"], image: "plat_mubi", word: nil, top: 0x001489, bottom: 0x001489),
        StreamPlatform(id: "hulu", name: "Hulu", keys: ["hulu"], image: "plat_hulu", word: nil, top: 0x0B0C0F, bottom: 0x0B0C0F),
    ]

    private static let patterns: [String: [NSRegularExpression]] = Dictionary(uniqueKeysWithValues: all.map { p in
        (p.id, p.keys.compactMap { try? NSRegularExpression(pattern: "(^|[^a-z0-9])" + NSRegularExpression.escapedPattern(for: trNorm($0)) + "([^a-z0-9]|$)") })
    })

    static func ids(forGroup g: String) -> [String] {
        let n = trNorm(g)
        let r = NSRange(n.startIndex..., in: n)
        return all.filter { p in (patterns[p.id] ?? []).contains { $0.firstMatch(in: n, range: r) != nil } }.map(\.id)
    }

    private static var memoKey = ""
    private static var memo: [String: ([Channel], [Channel])] = [:]

    /// id -> (films, series); category names are matched once each.
    static func content(movies: [Channel], series: [Channel]) -> [String: ([Channel], [Channel])] {
        let key = "\(movies.count):\(series.count):\(movies.first?.url ?? ""):\(series.first?.url ?? "")"
        if key == memoKey { return memo }
        var byGroup: [String: [String]] = [:]
        var m: [String: [Channel]] = [:], s: [String: [Channel]] = [:]
        func groupIds(_ g: String) -> [String] {
            if let x = byGroup[g] { return x }
            let x = Platforms.ids(forGroup: g)
            byGroup[g] = x
            return x
        }
        for c in movies { for id in groupIds(c.group) { m[id, default: []].append(c) } }
        for c in series { for id in groupIds(c.group) { s[id, default: []].append(c) } }
        var out: [String: ([Channel], [Channel])] = [:]
        for p in all { out[p.id] = (m[p.id] ?? [], s[p.id] ?? []) }
        memo = out
        memoKey = key
        return out
    }
}

struct PlatformTile: View {
    let p: StreamPlatform
    var height: CGFloat = 96
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: p.top), Color(hex: p.bottom)], startPoint: .top, endPoint: .bottom)
            if let img = p.image, let ui = UIImage(named: img) {
                Image(uiImage: ui).resizable().scaledToFit().padding(.horizontal, height * 0.22).padding(.vertical, height * (ui.size.width < ui.size.height * 1.3 ? 0.2 : 0.16))
            } else {
                Text(p.word ?? p.name).font(.system(size: height * 0.28, weight: .black)).foregroundColor(.white)
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }
}

/// Ana sayfa "Platformlar" satırı: geniş logolu kutular, altında adı.
struct PlatformRow: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk

    var body: some View {
        let movies = store.movies, series = store.seriesCards
        if !movies.isEmpty || !series.isEmpty {
            let content = Platforms.content(movies: movies, series: series)
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Platformlar").padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 14) {
                        ForEach(Platforms.all) { p in
                            let n = (content[p.id]?.0.count ?? 0) + (content[p.id]?.1.count ?? 0)
                            NavigationLink { PlatformView(platform: p) } label: {
                                VStack(spacing: 5) {
                                    PlatformTile(p: p).frame(width: 172)
                                    Text(p.name).font(hk.f(13, .bold)).foregroundColor(.white)
                                    Text(n > 0 ? "\(n) içerik" : "İçerik yok").font(hk.f(11)).foregroundColor(hk.dim)
                                }
                                .opacity(n > 0 ? 1 : 0.55)
                            }
                            .buttonStyle(.plain)
                            .disabled(n == 0)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                }
            }
        }
    }
}

struct PlatformView: View {
    let platform: StreamPlatform
    @EnvironmentObject private var store: Store
    @ObservedObject private var versions = Versions.shared
    @Environment(\.hk) private var hk
    @State private var tab = 0

    var body: some View {
        let c = Platforms.content(movies: store.movies, series: store.seriesCards)[platform.id] ?? ([], [])
        let movies = versions.merge(c.0)
        let list = tab == 0 ? movies : c.1
        ScrollView {
            VStack(spacing: 14) {
                PlatformTile(p: platform, height: 110).padding(.horizontal, 16)
                Picker("", selection: $tab) {
                    Text("Filmler (\(movies.count))").tag(0)
                    Text("Diziler (\(c.1.count))").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108, maximum: 170), spacing: 12, alignment: .top)], spacing: 16) {
                    ForEach(list) { ch in
                        NavigationLink { DetailView(channel: ch) } label: { PosterCard(channel: ch) }.buttonStyle(.plain)
                            .contextMenu { WatchMenuButton(channel: ch) }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 10)
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle(platform.name)
        .onAppear { if movies.isEmpty && !c.1.isEmpty { tab = 1 } }
    }
}

// MARK: - TMDB işareti

struct TmdbBadge: View {
    let rating: Double
    var size: CGFloat = 11
    var body: some View {
        HStack(spacing: size * 0.35) {
            Text("TMDB").font(.system(size: size * 0.92, weight: .black)).foregroundColor(.white)
                .padding(.horizontal, size * 0.32).padding(.vertical, size * 0.08)
                .background(RoundedRectangle(cornerRadius: size * 0.22).fill(Color(hex: 0x1E9FE8)))
            Text(String(format: "%.1f", rating)).font(.system(size: size, weight: .heavy)).foregroundColor(.white)
        }
        .padding(.leading, size * 0.3).padding(.trailing, size * 0.55).padding(.vertical, size * 0.3)
        .background(Capsule().fill(Color(hex: 0x101012).opacity(0.88)))
    }
}

// MARK: - Film sürümleri tek afişte

struct FilmVersion: Identifiable {
    let ch: Channel
    let tags: [String]
    var id: String { ch.url }
    var label: String { tags.isEmpty ? "Standart" : tags.map { Versions.label[$0] ?? $0 }.joined(separator: " · ") }
}

@MainActor
final class Versions: ObservableObject {
    static let shared = Versions()
    nonisolated static let label = ["DUB": "Dublaj", "SUB": "Altyazı", "UHD": "4K", "FHD": "FHD", "HD": "HD"]
    @Published private(set) var ready = 0
    private var index: [String: [(Channel, String)]] = [:]
    private var keys: [String: (String, String)] = [:]
    private var builtFor = ""
    private var on: Bool { UserDefaults.standard.object(forKey: "mergeVersions") as? Bool ?? true }

    nonisolated static func tags(_ c: Channel) -> [String] {
        let n = trNorm(c.name), g = trNorm(c.group)
        func has(_ p: String, _ s: String) -> Bool { s.range(of: p, options: .regularExpression) != nil }
        let dub = "\\b(dublaj|dublajli|dub|tr ?dub|turkce|türkçe)\\b"
        let sub = "\\b(altyazi|altyazili|alt yazi|subtitles?|subtitled|sub)\\b"
        var out: [String] = []
        if has(dub, n) || has(dub, g) { out.append("DUB") } else if has(sub, n) || has(sub, g) { out.append("SUB") }
        if has("\\b(4k|uhd|2160p?)\\b", n) || has("\\b(4k|uhd|2160p?)\\b", g) { out.append("UHD") }
        else if has("\\b(fhd|1080p?|full ?hd)\\b", n) { out.append("FHD") }
        else if has("\\b(hd|720p?)\\b", n) { out.append("HD") }
        return out
    }

    /// Builds the title index off the main thread when the film list changes.
    private func ensure(_ movies: [Channel]) {
        let key = "\(movies.count):\(movies.first?.url ?? ""):\(movies.last?.url ?? "")"
        if key == builtFor { return }
        builtFor = key
        Task.detached(priority: .utility) {
            var m: [String: [(Channel, String)]] = [:]
            for c in movies {
                let (t, y) = Imdb.cleanTitle(c.name)
                let k = t.folded
                if k.count < 2 { continue }
                m[k, default: []].append((c, y))
            }
            let multi = m.filter { $0.value.count > 1 }
            var ks: [String: (String, String)] = [:]
            for (k, list) in multi { for e in list { ks[e.0.url] = (k, e.1) } }
            await MainActor.run {
                guard self.builtFor == key else { return }
                self.index = multi
                self.keys = ks
                self.ready += 1
            }
        }
    }

    private static func compatible(_ a: String, _ b: String) -> Bool { a.isEmpty || b.isEmpty || a == b }

    func of(_ c: Channel) -> [FilmVersion] {
        guard on, c.kind == .movie else { return [] }
        ensure(Store.shared.movies)
        guard let kv = keys[c.url], let list = index[kv.0] else { return [] }
        var seen = Set<String>()
        let same = list.filter { Versions.compatible($0.1, kv.1) && seen.insert($0.0.url).inserted }
        if same.count < 2 { return [] }
        func rank(_ v: FilmVersion) -> Int {
            (v.tags.contains("DUB") ? 0 : v.tags.contains("SUB") ? 1 : 2) * 10
                + (v.tags.contains("UHD") ? 0 : v.tags.contains("FHD") ? 1 : v.tags.contains("HD") ? 2 : 3)
        }
        return same.map { FilmVersion(ch: $0.0, tags: Versions.tags($0.0)) }.sorted { rank($0) < rank($1) }
    }

    func badge(_ c: Channel) -> String {
        guard c.kind == .movie else { return "" }
        let all = of(c)
        let t = all.isEmpty ? Versions.tags(c).filter { $0 == "UHD" } : Array(Set(all.flatMap(\.tags)))
        let shown = ["DUB", "SUB", "UHD"].filter { t.contains($0) }
        if all.count >= 2 && shown.isEmpty { return "\(all.count) SÜRÜM" }
        return shown.map { (Versions.label[$0] ?? $0).uppercased(with: Locale(identifier: "tr_TR")) }.joined(separator: " · ")
    }

    /// One card per film.
    func merge(_ list: [Channel]) -> [Channel] {
        guard on, list.contains(where: { $0.kind == .movie }) else { return list }
        ensure(Store.shared.movies)
        if index.isEmpty { return list }
        var seen: [String: [String]] = [:]
        var out: [Channel] = []
        for c in list {
            guard c.kind == .movie, let kv = keys[c.url] else { out.append(c); continue }
            let ys = seen[kv.0] ?? []
            if ys.contains(where: { Versions.compatible($0, kv.1) }) { continue }
            seen[kv.0] = ys + [kv.1]
            out.append(c)
        }
        return out
    }

    func preferred(_ c: Channel) -> Channel {
        of(c).first { Store.shared.progress[$0.ch.url] != nil }?.ch ?? c
    }
}

// MARK: - Yaş etiketleri ve içerik uyarıları (Wikidata, IMDb kimliğiyle)

enum AgeRating {
    static var on: Bool { UserDefaults.standard.object(forKey: "ageLabels") as? Bool ?? true }

    static func normalize(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespaces).uppercased()
        if s.isEmpty { return "" }
        func yrs(_ n: Int) -> String { n <= 0 ? "Genel" : "\(n)+" }
        if let f = s.firstGroup("FSK\\s*(\\d{1,2})"), let n = Int(f) { return yrs(n) }
        let map = ["G": "Genel", "TV-G": "Genel", "TV-Y": "Genel", "U": "Genel", "GENEL": "Genel", "PG": "7+", "TV-Y7": "7+", "TV-PG": "7+",
                   "PG-13": "13+", "TV-14": "13+", "R": "17+", "NC-17": "18+", "TV-MA": "18+", "X": "18+"]
        if let m = map[s.replacingOccurrences(of: " ", with: "")] { return m }
        if let d = s.firstGroup("(\\d{1,2})"), let n = Int(d) { return yrs(n) }
        return ""
    }

    static func minAge(_ l: String) -> Int? { l.isEmpty ? nil : l == "Genel" ? 0 : Int(l.replacingOccurrences(of: "+", with: "")) }

    static func color(_ l: String) -> Color {
        switch minAge(l) ?? 0 {
        case 0: return Color(hex: 0x2E9E4F)
        case 1...12: return Color(hex: 0x4CA64C)
        case 13...15: return Color(hex: 0xE0A100)
        case 16...17: return Color(hex: 0xE8701A)
        default: return Color(hex: 0xD62828)
        }
    }

    static func warnings(_ genres: String, _ label: String) -> [String] {
        let rules: [(String, String)] = [("korku|horror", "korku öğeleri"), ("gerilim|thriller", "gerilim"), ("su[çc]|crime", "suç ve şiddet"),
                                         ("sava[şs]|war\\b", "savaş sahneleri"), ("aksiyon|action", "şiddet içeren sahneler")]
        var out: [String] = []
        for (p, w) in rules where genres.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil && !out.contains(w) { out.append(w) }
        if (minAge(label) ?? 0) >= 18 { out.insert("yetişkinlere yönelik", at: 0) }
        return out
    }

    /// Label of a film by name ('' none): needs the IMDb id found by the rating lookup.
    static func label(forName name: String) async -> String {
        guard on, let k = Imdb.key(name, series: false), let id = await ImdbCache.shared.title(k), !id.isEmpty else { return "" }
        return await AgeStore.shared.label(id)
    }

    /// Asks Wikidata for up to 60 ids; nil on network trouble.
    static func query(_ ids: [String]) async -> [String: String]? {
        let vals = ids.filter { $0.hasPrefix("tt") }.map { "\"\($0)\"" }.joined(separator: " ")
        if vals.isEmpty { return [:] }
        let q = "SELECT ?id ?mpaaLabel ?fskLabel WHERE { VALUES ?id { \(vals) } ?f wdt:P345 ?id. OPTIONAL { ?f wdt:P1657 ?mpaa } OPTIONAL { ?f wdt:P1981 ?fsk } SERVICE wikibase:label { bd:serviceParam wikibase:language \"en\". } }"
        guard let enc = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: "https://query.wikidata.org/sparql?format=json&query=" + enc) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 25)
        req.setValue("GOKTURKSS-IPTV/2.9 (iOS)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/sparql-results+json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = (o["results"] as? [String: Any])?["bindings"] as? [[String: Any]] else { return nil }
        func v(_ r: [String: Any], _ k: String) -> String { ((r[k] as? [String: Any])?["value"] as? String) ?? "" }
        var found: [String: String] = [:]
        for r in rows {
            let id = v(r, "id"), fsk = normalize(v(r, "fskLabel")), mpaa = normalize(v(r, "mpaaLabel"))
            let l = fsk.isEmpty ? mpaa : fsk
            if !l.isEmpty && ((found[id] ?? "").isEmpty || !fsk.isEmpty) { found[id] = l }
        }
        return found
    }
}

/// Labels cached on the device; requests are gathered and sent 60 at a time.
actor AgeStore {
    static let shared = AgeStore()
    private var labels: [String: String] = (UserDefaults.standard.dictionary(forKey: "ageRatings") as? [String: String]) ?? [:]
    private var waiting: [String: [CheckedContinuation<String, Never>]] = [:]
    private var flushing = false

    func label(_ id: String) async -> String {
        if let l = labels[id] { return l }
        return await withCheckedContinuation { (c: CheckedContinuation<String, Never>) in
            waiting[id, default: []].append(c)
            if !flushing {
                flushing = true
                Task { await self.flush() }
            }
        }
    }

    private func flush() async {
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        while !waiting.isEmpty {
            let ids = Array(waiting.keys.prefix(60))
            let found = await AgeRating.query(ids)
            for i in ids {
                if let found { labels[i] = found[i] ?? "" }
                let l = labels[i] ?? ""
                for c in waiting.removeValue(forKey: i) ?? [] { c.resume(returning: l) }
            }
        }
        UserDefaults.standard.set(labels, forKey: "ageRatings")
        flushing = false
    }
}

struct AgeBadge: View {
    let label: String
    var size: CGFloat = 10.5
    var body: some View {
        Text(label).font(.system(size: size, weight: .heavy)).foregroundColor(.white)
            .padding(.horizontal, size * 0.5).padding(.vertical, size * 0.3)
            .background(RoundedRectangle(cornerRadius: 6).fill(AgeRating.color(label)))
            .shadow(color: .black.opacity(0.5), radius: 3)
    }
}

// MARK: - Ana sayfa bölümleri: gizle / sırala

enum HomeSections {
    static let defaults: [(String, String)] = [
        ("clock", "Saat ve tarih"), ("continue", "İzlemeye devam et"), ("watchlist", "İzleme Listem"), ("new_episodes", "Yeni bölümler"), ("rec_movies", "Sana özel filmler"), ("rec_series", "Sana özel diziler"),
        ("top10_movies", "Bugün İlk 10 · Filmler"),
        ("platforms", "Platformlar"), ("live_sport", "Canlı maçlar"),
        ("pop_movies", "Popüler Filmler"), ("top10_series", "Bugün İlk 10 · Diziler"), ("pop_series", "Popüler Diziler"), ("rec_genres", "Sevdiğin türler"),
        ("recent", "Yeni eklenenler"), ("favorites", "Favoriler"), ("discover", "Bugün ne izlesem?"), ("stats", "Sayılar"),
    ]
    static func title(_ id: String) -> String { defaults.first { $0.0 == id }?.1 ?? id }

    static func order(_ saved: String) -> [String] {
        var out = saved.split(separator: ",").map(String.init).filter { id in defaults.contains { $0.0 == id } }
        for (i, d) in defaults.enumerated() where !out.contains(d.0) {
            let at = i > 0 ? (out.firstIndex(of: defaults[i - 1].0).map { $0 + 1 } ?? out.count) : 0
            out.insert(d.0, at: min(at, out.count))
        }
        return out
    }
    static func hidden(_ saved: String) -> Set<String> { Set(saved.split(separator: ",").map(String.init)) }
}

struct HomeSectionsEditor: View {
    @AppStorage("homeOrder") private var savedOrder = ""
    @AppStorage("homeHidden") private var savedHidden = ""
    @Environment(\.hk) private var hk
    @State private var order: [String] = []
    @State private var hidden: Set<String> = []

    var body: some View {
        List {
            Section(footer: Text("Sürükleyerek sırala, anahtarla gizle ya da göster.")) {
                ForEach(order, id: \.self) { id in
                    Toggle(HomeSections.title(id), isOn: Binding(
                        get: { !hidden.contains(id) },
                        set: { v in if v { hidden.remove(id) } else { hidden.insert(id) }; save() }))
                }
                .onMove { from, to in order.move(fromOffsets: from, toOffset: to); save() }
            }
            Section {
                Button("Varsayılana dön") { savedOrder = ""; savedHidden = ""; order = HomeSections.order(""); hidden = [] }
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Ana sayfa bölümleri")
        .onAppear { order = HomeSections.order(savedOrder); hidden = HomeSections.hidden(savedHidden) }
    }

    private func save() {
        savedOrder = order.joined(separator: ",")
        savedHidden = hidden.sorted().joined(separator: ",")
    }
}

// MARK: - Saat, tarih ve gün

struct HeaderClock: View {
    @Environment(\.hk) private var hk
    private static let tr = Locale(identifier: "tr_TR")
    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { ctx in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(ctx.date.formatted(Date.FormatStyle(locale: HeaderClock.tr).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                    .font(.system(size: 30, weight: .light).monospacedDigit()).foregroundColor(.white)
                VStack(alignment: .leading, spacing: 1) {
                    Text(ctx.date.formatted(Date.FormatStyle(locale: HeaderClock.tr).weekday(.wide)).uppercased(with: HeaderClock.tr))
                        .font(hk.f(12, .bold)).foregroundColor(hk.accent)
                    Text(ctx.date.formatted(Date.FormatStyle(locale: HeaderClock.tr).day().month(.wide).year()).uppercased(with: HeaderClock.tr))
                        .font(hk.f(11, .bold)).foregroundColor(hk.dim)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Canlı TV önizleme (iPhone: üstte; ilk dokunuş önizler, ikinci dokunuş tam ekran)

@MainActor
final class LivePreviewModel: ObservableObject {
    let player = AVPlayer()
    @Published var current: Channel?
    @Published var loading = false
    private var obs: NSKeyValueObservation?

    func show(_ c: Channel) {
        current = c
        loading = true
        guard let asset = PlayerModel.asset(for: c) else { loading = false; return }
        let item = AVPlayerItem(asset: asset)
        item.preferredPeakBitRate = 2_500_000
        player.replaceCurrentItem(with: item)
        obs = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            let playing = p.timeControlStatus == .playing
            Task { @MainActor in if playing { self?.loading = false } }
        }
        player.play()
    }

    func stop() {
        obs = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        loading = false
    }
}

struct LivePreviewBox: View {
    @ObservedObject var model: LivePreviewModel
    let open: (Channel) -> Void
    @Environment(\.hk) private var hk

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Color.black
                if model.current != nil {
                    VideoSurface(player: model.player, gravity: .resizeAspect)
                    if model.loading { ProgressView().tint(.white) }
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: "play.tv").font(.system(size: 26)).foregroundColor(hk.dim)
                        Text("Önizlemek için bir kanala dokun").font(hk.f(13, .semibold)).foregroundColor(hk.dim)
                        Text("İkinci dokunuş tam ekran açar").font(hk.f(11)).foregroundColor(hk.dim.opacity(0.8))
                    }
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(alignment: .topLeading) {
                if model.current != nil {
                    Text("● CANLI").font(.system(size: 11, weight: .heavy)).foregroundColor(.white)
                        .padding(.horizontal, 7).padding(.vertical, 4).background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0xD62828))).padding(10)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let c = model.current {
                    Button { open(c) } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                            .frame(width: 36, height: 36).background(Circle().fill(Color.black.opacity(0.6)))
                    }
                    .padding(10)
                }
            }
            .onTapGesture { if let c = model.current { open(c) } }
            if let c = model.current {
                Text(c.name).font(hk.f(17, .bold)).foregroundColor(.white).lineLimit(1)
                Text(c.group).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - 2.10 Netflix tarzı film/dizi önizlemesi (sayfanın üstünde video bandı)

@MainActor
final class VodPreviewModel: ObservableObject {
    let player = AVPlayer()
    @Published var ready = false
    @Published var sound = UserDefaults.standard.bool(forKey: "heroSound")
    private var obs: NSKeyValueObservation?
    private var task: Task<Void, Never>?

    func start(_ c: Channel) {
        guard UserDefaults.standard.object(forKey: "vodPreview") as? Bool ?? true, task == nil, player.currentItem == nil else { return }
        task = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if Task.isCancelled { return }
            var target = c
            if c.isSeriesCard {
                guard let eps = try? await Store.shared.episodes(of: c), let first = eps.first(where: { Store.shared.progress[$0.url] != nil }) ?? eps.first else { return }
                target = first
            }
            if Task.isCancelled { return }
            guard let asset = PlayerModel.asset(for: target) else { return }
            let item = AVPlayerItem(asset: asset)
            item.preferredPeakBitRate = 3_000_000
            let at = Store.shared.progress[target.url] ?? (target.kind == .series ? 180 : 540)
            player.replaceCurrentItem(with: item)
            player.isMuted = !sound
            obs = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
                let playing = p.timeControlStatus == .playing
                Task { @MainActor in if playing { withAnimation(.easeIn(duration: 0.6)) { self?.ready = true } } }
            }
            await player.seek(to: CMTime(seconds: at, preferredTimescale: 600))
            if Task.isCancelled { return }
            player.play()
        }
    }

    func toggleSound() {
        sound.toggle()
        UserDefaults.standard.set(sound, forKey: "heroSound")
        player.isMuted = !sound
    }

    func stop() {
        task?.cancel()
        task = nil
        obs = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        ready = false
    }
}

/// Video bandı: önce görsel, sonra içeriğin kendisi (sessiz; 🔇/🔊 ile ses).
struct VodPreviewBand: View {
    let channel: Channel
    @ObservedObject var model: VodPreviewModel
    @Environment(\.hk) private var hk

    var body: some View {
        ZStack {
            RemoteImage(url: channel.logo).scaledToFill()
            if model.ready { VideoSurface(player: model.player, gravity: .resizeAspectFill).transition(.opacity) }
            LinearGradient(colors: [.clear, .clear, hk.bg], startPoint: .top, endPoint: .bottom)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 230)
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            if model.ready {
                Button { model.toggleSound() } label: {
                    Image(systemName: model.sound ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                        .frame(width: 36, height: 36).background(Circle().fill(Color.black.opacity(0.6)))
                }
                .padding(.trailing, 14).padding(.bottom, 26)
            }
        }
    }
}
