import Foundation

// 2.15 — TMDB puanı tamamlama, sıralama + yıl filtresi, kişisel öneriler.
// Aynı kurallar: Android data/Recommend.kt, data/VodSort.kt, catalog/Tmdb.kt; masaüstü extras38.js.

// MARK: - TMDB (kullanıcının kendi ücretsiz anahtarıyla)

actor Tmdb {
    static let shared = Tmdb()
    struct Entry: Codable { var r: Double; var at: Double }

    private static let base = "https://api.themoviedb.org/3"
    private static let gate = ImdbGate(free: 3)
    private var map: [String: Entry] = [:]
    private let file: URL
    private var saveTask: Task<Void, Never>?

    static var apiKey: String { (UserDefaults.standard.string(forKey: "tmdbKey") ?? "").trimmed }

    init() {
        file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("HKHAANNS/tmdb_ratings.json")
        if let d = try? Data(contentsOf: file), let m = try? JSONDecoder().decode([String: Entry].self, from: d) { map = m }
    }

    func snapshot() -> [String: Entry] { map }

    /// A new key: titles without a score are asked again.
    func keyChanged() { map = map.filter { $0.value.r > 0 } }

    private static func call(_ path: String, _ params: [String], key: String) async throws -> JSON {
        let bearer = key.count > 40
        let q = (bearer ? params : params + ["api_key=" + Api.enc(key)]).joined(separator: "&")
        return try await Api.obj(base + path + "?" + q, headers: bearer ? ["Authorization": "Bearer " + key] : [:], timeout: 12)
    }

    static func test(_ key: String) async -> Bool { (try? await call("/configuration", [], key: key.trimmed)) != nil }

    /// The provider's score, else TMDB's. 0 = none.
    func rating(_ c: Channel) async -> Double {
        if c.rating > 0 { return c.rating }
        let key = Tmdb.apiKey, series = c.kind == .series
        guard !key.isEmpty, c.kind == .movie || c.isSeriesCard, let k = Imdb.key(c.name, series: series) else { return 0 }
        if let e = map[k], e.r > 0 || Date().timeIntervalSince1970 - e.at < 7 * 86_400 { return e.r }
        await Tmdb.gate.acquire()
        // Network trouble: not remembered as "no score".
        let r: Double? = Task.isCancelled ? nil : try? await Tmdb.lookup(c, series: series, titleKey: k, key: key)
        await Tmdb.gate.release()
        guard let r else { return 0 }
        map[k] = Entry(r: r, at: Date().timeIntervalSince1970)
        saveSoon()
        return r
    }

    private static func lookup(_ c: Channel, series: Bool, titleKey: String, key: String) async throws -> Double {
        let (title, year) = Imdb.cleanTitle(c.name)
        let y = Int(year) ?? 0
        let id = await ImdbCache.shared.title(titleKey) ?? ""
        var hit: JSON?
        if !id.isEmpty { hit = try await call("/find/\(id)", ["external_source=imdb_id"], key: key).arr(series ? "tv_results" : "movie_results").first }
        if hit == nil {
            let list = try await call(series ? "/search/tv" : "/search/movie", ["language=tr-TR", "query=" + Api.enc(title)], key: key).arr("results")
            func yr(_ o: JSON) -> Int { Int(o.str("release_date").nonEmpty(o.str("first_air_date")).prefix(4)) ?? 0 }
            let want = Imdb.plain(title)
            func same(_ o: JSON) -> Bool { ["title", "name", "original_title", "original_name"].contains { Imdb.plain(o.str($0)) == want } }
            hit = list.first { same($0) && (y == 0 || abs(yr($0) - y) <= 1) }
            if hit == nil && y > 0 { hit = list.prefix(3).first { yr($0) == y } }
            // A title IMDb's own search did not know: its id comes from TMDB.
            if let h = hit, id.isEmpty, let x = try? await call("/\(series ? "tv" : "movie")/\(h.int("id"))/external_ids", [], key: key) {
                let tt = x.str("imdb_id")
                if tt.hasPrefix("tt") { await ImdbCache.shared.setTitle(titleKey, tt) }
            }
        }
        guard let h = hit, h.int("vote_count") > 0 else { return 0 }
        return (h.num("vote_average") * 10).rounded() / 10
    }

    private func saveSoon() {
        if saveTask != nil { return }
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            self.writeNow()
        }
    }

    private func writeNow() {
        saveTask = nil
        if let d = try? JSONEncoder().encode(map) { try? d.write(to: file, options: .atomic) }
    }
}

// MARK: - Bilinen puanların anlık kopyası (binlerce yapımı sıralamak için)

struct RatingSnap {
    let imdbData: ImdbCache.Snapshot
    let tmdbData: [String: Tmdb.Entry]
    let imdbOn: Bool
    let tmdbOn: Bool
    let now = Date().timeIntervalSince1970

    static func take() async -> RatingSnap {
        RatingSnap(imdbData: await ImdbCache.shared.snapshot(), tmdbData: await Tmdb.shared.snapshot(),
                   imdbOn: UserDefaults.standard.object(forKey: "imdbRatings") as? Bool ?? true, tmdbOn: !Tmdb.apiKey.isEmpty)
    }

    private func key(_ c: Channel) -> String? { Imdb.key(c.name, series: c.kind == .series) }

    /// > 0 rating, 0 none, nil not asked yet.
    func imdb(_ c: Channel) -> Double? {
        guard imdbOn, c.kind == .movie || c.isSeriesCard, let k = key(c) else { return 0 }
        return imdbData.rating(k, now: now)
    }

    func tmdb(_ c: Channel) -> Double? {
        if c.rating > 0 { return c.rating }
        guard tmdbOn, c.kind == .movie || c.isSeriesCard, let k = key(c) else { return 0 }
        guard let e = tmdbData[k] else { return nil }
        return e.r > 0 || now - e.at < 7 * 86_400 ? e.r : nil
    }

    func unknown(_ c: Channel) -> Bool { imdb(c) == nil || tmdb(c) == nil }

    private func info(_ c: Channel) -> ImdbCache.Info? {
        guard let k = key(c), let id = imdbData.titles[k], !id.isEmpty else { return nil }
        return imdbData.info[id]
    }

    /// 0 = unknown.
    func year(_ c: Channel) -> Int {
        if let y = Int(Imdb.cleanTitle(c.name).1) { return y }
        return Int((info(c)?.y ?? "").prefix(4)) ?? 0
    }

    func genres(_ c: Channel) -> String { info(c)?.g ?? "" }
}

// MARK: - Toplu puan tamamlama

enum RatingFill {
    /// Looks up what is missing, best provider scores first; stops when the task is cancelled. Returns how many were asked.
    static func run(_ items: [Channel], snap: RatingSnap, cap: Int = 1500, tick: ((Int, Int) async -> Void)? = nil) async -> Int {
        var seen = Set<String>()
        let todo = Array(items.filter { snap.unknown($0) }.sorted { $0.rating > $1.rating }.filter { seen.insert($0.name).inserted }.prefix(cap))
        if todo.isEmpty { return 0 }
        var next = 0, done = 0
        var last = Date()
        await withTaskGroup(of: Void.self) { g in
            func add() {
                guard next < todo.count, !Task.isCancelled else { return }
                let c = todo[next]
                next += 1
                g.addTask {
                    if snap.imdb(c) == nil { _ = await Imdb.rating(c.name, series: c.kind == .series) }
                    if snap.tmdb(c) == nil && !Task.isCancelled { _ = await Tmdb.shared.rating(c) }
                }
            }
            for _ in 0..<6 { add() }
            while await g.next() != nil {
                done += 1
                if let tick, Date().timeIntervalSince(last) > 3, !Task.isCancelled {
                    last = Date()
                    await tick(done, todo.count)
                }
                add()
            }
        }
        return todo.count
    }
}

// MARK: - Sıralama + yıl filtresi

enum VodSort: Int, CaseIterable, Identifiable {
    case standard, imdb, tmdb, year, added, az
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .standard: return "Varsayılan sıra"
        case .imdb: return "IMDb puanı (yüksek → düşük)"
        case .tmdb: return "TMDB puanı (yüksek → düşük)"
        case .year: return "Yapım yılı (yeni → eski)"
        case .added: return "Son eklenen"
        case .az: return "A → Z"
        }
    }
    var short: String {
        switch self {
        case .standard: return "Sırala"
        case .imdb: return "IMDb"
        case .tmdb: return "TMDB"
        case .year: return "Yapım yılı"
        case .added: return "Son eklenen"
        case .az: return "A → Z"
        }
    }
    var needsRatings: Bool { self == .imdb || self == .tmdb }

    struct Year: Identifiable, Equatable {
        let from: Int
        let to: Int
        let count: Int
        /// 0 = the year is not known.
        var id: Int { from == to ? from : -from }
        var title: String { from == 0 ? "Yılı bilinmeyen" : from == to ? String(from) : "\(from)–\(to)" }
    }

    static func sort(_ items: [Channel], _ mode: VodSort, _ s: RatingSnap) -> [Channel] {
        func by(_ f: (Channel) -> Double) -> [Channel] {
            var rows: [(c: Channel, v: Double, i: Int)] = []
            rows.reserveCapacity(items.count)
            for (i, c) in items.enumerated() { rows.append((c, f(c), i)) }
            rows.sort { a, b in
                if a.v != b.v { return a.v > b.v }
                if a.c.rating != b.c.rating { return a.c.rating > b.c.rating }
                return a.i < b.i
            }
            return rows.map { $0.c }
        }
        switch mode {
        case .standard: return items
        case .imdb: return by { s.imdb($0) ?? 0 }
        case .tmdb: return by { s.tmdb($0) ?? 0 }
        case .year: return by { Double(s.year($0)) }
        case .added: return by { Double($0.added) }
        case .az:
            let tr = Locale(identifier: "tr_TR")
            return items.sorted { $0.name.compare($1.name, options: [.caseInsensitive], range: nil, locale: tr) == .orderedAscending }
        }
    }

    /// 2000 and later one by one, before that by decade; newest first, unknown last.
    static func years(_ items: [Channel], _ s: RatingSnap) -> [Year] {
        var n: [Int: Int] = [:]
        for c in items {
            let y = s.year(c)
            let k = (y >= 2000 || y == 0) ? y : y / 10 * 10
            n[k, default: 0] += 1
        }
        return n.keys.sorted(by: >).map { Year(from: $0, to: $0 > 0 && $0 < 2000 ? $0 + 9 : $0, count: n[$0] ?? 0) }
    }

    static func filter(_ items: [Channel], year id: Int?, _ s: RatingSnap) -> [Channel] {
        guard let id else { return items }
        let from = abs(id), to = id < 0 ? from + 9 : from
        return items.filter { let y = s.year($0); return y >= from && y <= to }
    }
}

// MARK: - Kişisel öneriler: izlenenlerin türleri + yüksek IMDb

struct RecShelves {
    struct Genre: Identifiable {
        let id: String
        let label: String
        let items: [Channel]
    }
    var personal = false
    var movies: [Channel] = []
    var series: [Channel] = []
    var genres: [Genre] = []
    /// Everything that was considered: their real IMDb ratings are learned in the background.
    var candidates: [Channel] = []
}

enum RecEngine {
    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static func has(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }

    private static let table: [(String, String, NSRegularExpression)] = [
        ("aksiyon", "Aksiyon", rx("aksiyon|action")), ("macera", "Macera ve fantastik", rx("macera|adventure|fantastik|fantazi|fantasy")),
        ("komedi", "Komedi", rx("komedi|comedy")), ("dram", "Dram", rx("dram")), ("korku", "Korku", rx("korku|horror")),
        ("gerilim", "Gerilim", rx("gerilim|thriller")), ("bilimkurgu", "Bilim kurgu", rx("bilim ?-?kurgu|sci-?fi|science fiction")),
        ("suc", "Suç", rx("\\bsuc\\b|crime|soygun|mafya")), ("romantik", "Romantik", rx("romanti|romance")),
        ("animasyon", "Animasyon", rx("animasyon|animation|anime")), ("aile", "Aile ve çocuk", rx("\\baile\\b|family|cocuk|\\bkids\\b")),
        ("belgesel", "Belgesel", rx("belgesel|documentary")), ("savas", "Savaş ve tarih", rx("savas|\\bwar\\b|tarih|history")),
        ("western", "Western", rx("western")), ("gizem", "Gizem", rx("gizem|mystery")),
    ]
    private static let skip = rx("short|ozet|highlight|spor tekrar|mac tekrar|egitim|kurs")

    /// Lower case without Turkish letters; spaces stay.
    private static func fold(_ s: String) -> String {
        s.lowercased(with: Locale(identifier: "tr_TR")).replacingOccurrences(of: "ı", with: "i").folding(options: .diacriticInsensitive, locale: nil)
    }

    static func compute(movies: [Channel], series: [Channel], recents: [Channel], favorites: [Channel], watchlist: [Channel], snap: RatingSnap) -> RecShelves {
        var texts: [String: Set<String>] = [:]
        func ofText(_ t: String) -> Set<String> {
            if t.isEmpty { return [] }
            if let g = texts[t] { return g }
            let f = fold(t)
            let g = Set(table.filter { has($0.2, f) }.map(\.0))
            texts[t] = g
            return g
        }
        func titleKey(_ c: Channel) -> String { Imdb.key(c.name, series: c.kind == .series) ?? c.url }

        // The same film sits in many categories: its genres come from all of them.
        var byTitle: [String: Set<String>] = [:]
        for c in movies + series {
            let g = ofText(c.group).union(ofText(c.genre))
            if !g.isEmpty { byTitle[titleKey(c), default: []].formUnion(g) }
        }
        func genres(_ c: Channel) -> Set<String> { (byTitle[titleKey(c)] ?? []).union(ofText(snap.genres(c))) }

        var w: [String: Double] = [:]
        var seen = Set<String>()
        func add(_ c: Channel, _ weight: Double) {
            guard c.isVod else { return }
            seen.insert(titleKey(c))
            let g = genres(c)
            for x in g { w[x, default: 0] += weight / Double(g.count).squareRoot() }
        }
        for (i, c) in recents.enumerated() { add(c, 3 * exp(-Double(i) / 25)) }
        for c in favorites { add(c, 2) }
        for c in watchlist { add(c, 1.5) }
        if let top = w.values.max(), top > 0 { for k in Array(w.keys) { w[k] = (w[k] ?? 0) / top } }
        let personal = !w.isEmpty

        func imdb(_ c: Channel) -> Double { snap.imdb(c) ?? 0 }
        func guess(_ c: Channel) -> Double { let r = imdb(c); return r > 0 ? r : min(c.rating, 8.6) } // tek oyla 10 olan öne geçmesin
        func affinity(_ c: Channel) -> Double {
            let g = genres(c)
            if g.isEmpty { return 0 }
            var sum: Double = 0
            for x in g { sum += w[x] ?? 0 }
            return sum / Double(g.count).squareRoot()
        }
        var skipped: [String: Bool] = [:]
        func usable(_ c: Channel) -> Bool {
            if c.logo.isEmpty { return false }
            if let s = skipped[c.group] { return !s }
            let s = has(skip, fold(c.group))
            skipped[c.group] = s
            return !s
        }

        func candidates(_ pool: [Channel], _ n: Int, _ score: (Channel) -> Double) -> [Channel] {
            var best: [String: (Channel, Double, Int)] = [:]
            for (i, c) in pool.enumerated() where usable(c) {
                let known = snap.imdb(c)
                guard c.rating >= 6.5 || (known ?? 0) >= 7 || (c.rating == 0 && known == nil) else { continue }
                let s = score(c)
                guard s > 0 else { continue }
                let k = titleKey(c)
                if let e = best[k], e.1 >= s { continue }
                best[k] = (c, s, i)
            }
            let rows = best.values.sorted { a, b in
                if a.1 != b.1 { return a.1 > b.1 }
                return a.2 < b.2
            }
            return rows.prefix(n).map { $0.0 }
        }
        /// IMDb 7 and up; while ratings are still missing, the provider's order fills the row.
        func finish(_ cands: [Channel], _ atLeast: Double, _ score: (Channel) -> Double) -> [Channel] {
            var rows: [(Channel, Double)] = []
            for c in cands where imdb(c) >= atLeast { rows.append((c, score(c))) }
            rows.sort { $0.1 > $1.1 }
            let known: [Channel] = rows.map { $0.0 }
            if known.count >= 8 { return Array(known.prefix(24)) }
            let have = Set(known.map(\.url))
            return Array((known + cands.filter { !have.contains($0.url) && snap.imdb($0) == nil }).prefix(24))
        }

        let m = movies.filter { !seen.contains(titleKey($0)) }, s = series.filter { !seen.contains(titleKey($0)) }
        let pre: (Channel) -> Double = { (personal ? affinity($0) * 3 : 0) + guess($0) }
        let final: (Channel) -> Double = { (personal ? affinity($0) * 2 : 0) + imdb($0) }
        let cm = candidates(m, 120, pre), cs = candidates(s, 120, pre)
        var out = RecShelves(personal: personal, movies: finish(cm, 7, final), series: finish(cs, 7, final), genres: [], candidates: cm + cs)
        let ranked: [String] = w.keys.sorted { a, b in
            let x = w[a] ?? 0, y = w[b] ?? 0
            if x != y { return x > y }
            return a < b
        }
        for id in ranked.prefix(2) {
            guard let label = table.first(where: { $0.0 == id })?.1 else { continue }
            let c = candidates((m + s).filter { genres($0).contains(id) }, 100, guess)
            out.genres.append(RecShelves.Genre(id: id, label: label, items: finish(c, 7.5, imdb)))
            out.candidates += c
        }
        return out
    }
}

@MainActor
final class Recommend: ObservableObject {
    static let shared = Recommend()
    @Published private(set) var shelves = RecShelves()
    private var doneFor = ""

    static func signature(_ s: Store) -> String {
        let day = Int(Date().timeIntervalSince1970 / 86_400)
        let imdb = UserDefaults.standard.object(forKey: "imdbRatings") as? Bool ?? true
        return "\(day)|\(s.channels.count)|\(s.channels.first?.url ?? "")|\(s.recents.prefix(5).map(\.channel.url).joined(separator: ","))|\(s.favorites.count)|\(s.watchlist.count)|\(imdb)"
    }

    /// Runs in the home page's task: leaving the page stops it, coming back continues.
    func refresh(_ store: Store) async {
        let sig = Recommend.signature(store)
        if sig == doneFor { return }
        let movies = store.movies, series = store.seriesCards
        if movies.isEmpty && series.isEmpty { shelves = RecShelves(); return }
        let recents = store.recents.compactMap { store.card(for: $0.channel) }
        let favorites = store.favoriteChannels.filter(\.isVod), watchlist = store.watchChannels
        func compute() async -> (RecShelves, RatingSnap) {
            let snap = await RatingSnap.take()
            return await Task.detached(priority: .utility) {
                (RecEngine.compute(movies: movies, series: series, recents: recents, favorites: favorites, watchlist: watchlist, snap: snap), snap)
            }.value
        }
        let (first, snap) = await compute()
        if Task.isCancelled { return }
        shelves = first
        // The candidates' real IMDb ratings arrive in the background, then the rows are made again.
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        if Task.isCancelled { return }
        let n = await RatingFill.run(first.candidates, snap: snap)
        if Task.isCancelled { return }
        if n > 0 { shelves = await compute().0 }
        doneFor = sig
    }
}
