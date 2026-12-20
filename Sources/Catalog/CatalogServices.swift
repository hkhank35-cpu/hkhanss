import Foundation
import SwiftUI

// MARK: - JSON + network helpers

typealias JSON = [String: Any]

enum NetError: LocalizedError {
    case status(Int)
    case bad(String)
    var errorDescription: String? {
        switch self {
        case .status(let c): return c == 401 ? "Kullanıcı adı veya şifre hatalı" : "Sunucu hatası (HTTP \(c))"
        case .bad(let m): return m
        }
    }
}

enum Api {
    private static let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~")
    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: safe) ?? s }

    static func data(_ url: String, method: String = "GET", headers: [String: String] = [:], body: Any? = nil, timeout: TimeInterval = 20) async throws -> (Data, Int) {
        guard let u = URL(string: url) else { throw NetError.bad("Geçersiz adres") }
        var r = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        r.httpMethod = method
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        if let body {
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (d, resp) = try await URLSession.shared.data(for: r)
        return (d, (resp as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func json(_ url: String, method: String = "GET", headers: [String: String] = [:], body: Any? = nil, timeout: TimeInterval = 20) async throws -> Any {
        let r = try await data(url, method: method, headers: headers, body: body, timeout: timeout)
        guard (200..<300).contains(r.1) else { throw NetError.status(r.1) }
        if r.0.isEmpty { return JSON() }
        return try JSONSerialization.jsonObject(with: r.0, options: [.fragmentsAllowed])
    }

    static func obj(_ url: String, method: String = "GET", headers: [String: String] = [:], body: Any? = nil, timeout: TimeInterval = 20) async throws -> JSON {
        let o = try await json(url, method: method, headers: headers, body: body, timeout: timeout)
        return o as? JSON ?? [:]
    }
}

extension Dictionary where Key == String, Value == Any {
    func str(_ k: String) -> String {
        if let v = self[k] as? String { return v == "null" ? "" : v }
        if let n = self[k] as? NSNumber { return n.stringValue }
        return ""
    }
    func num(_ k: String) -> Double {
        if let n = self[k] as? NSNumber { return n.doubleValue }
        return Double(str(k).replacingOccurrences(of: ",", with: ".")) ?? 0
    }
    func int(_ k: String) -> Int { Int(num(k)) }
    func obj(_ k: String) -> JSON? { self[k] as? JSON }
    func arr(_ k: String) -> [JSON] { self[k] as? [JSON] ?? [] }
    func strs(_ k: String) -> [String] { (self[k] as? [Any])?.compactMap { $0 as? String }.filter { !$0.isEmpty } ?? [] }
    func list(_ k: String) -> String {
        let a = strs(k)
        return a.isEmpty ? str(k) : a.joined(separator: ", ")
    }
}

extension String {
    func replacingRegex(_ pattern: String, with t: String, ci: Bool = false) -> String {
        guard let r = try? NSRegularExpression(pattern: pattern, options: ci ? [.caseInsensitive] : []) else { return self }
        return r.stringByReplacingMatches(in: self, range: NSRange(startIndex..., in: self), withTemplate: t)
    }

    func firstGroup(_ pattern: String) -> String? {
        guard let r = try? NSRegularExpression(pattern: pattern),
              let m = r.firstMatch(in: self, range: NSRange(startIndex..., in: self)), m.numberOfRanges > 1,
              let g = Range(m.range(at: 1), in: self) else { return nil }
        return String(self[g])
    }

    /// Every whole match of a pattern ("2005–2014" → ["2005", "2014"]).
    func allMatches(_ pattern: String) -> [String] {
        guard let r = try? NSRegularExpression(pattern: pattern) else { return [] }
        return r.matches(in: self, range: NSRange(startIndex..., in: self)).compactMap { Range($0.range, in: self).map { String(self[$0]) } }
    }

    /// Lower-case, Turkish-aware, accents and punctuation removed: "Kurtlar Vadisi: Pusu" → "kurtlarvadisipusu".
    var folded: String {
        lowercased(with: Locale(identifier: "tr_TR")).replacingOccurrences(of: "ı", with: "i")
            .folding(options: .diacriticInsensitive, locale: nil).filter { $0.isLetter || $0.isNumber }
    }
}

// MARK: - Catalog model

struct CatalogItem: Identifiable, Hashable {
    var id: String
    var title: String
    var series = false
    var year = ""
    var poster = ""
    var backdrop = ""
    var plot = ""
    var imdbId = ""
    var rating: Double = 0
    var genres = ""
    var runtime = ""
    var trailers: [String] = []
    var cast = ""
    var director = ""
    /// Jellyfin/Emby/Plex: account id + item id.
    var serverAcc = ""
    var serverItem = ""
    var progress: Double = 0
    var badge = ""
    var episode = false
    /// User-added add-on: base address, Stremio type and id.
    var addonBase = ""
    var addonType = ""
    var addonId = ""

    var isServer: Bool { !serverAcc.isEmpty }
    var isAddon: Bool { !addonBase.isEmpty }

    func channel(url: String, name: String? = nil, group: String = "Katalog", userAgent: String = "", referrer: String = "",
                 season: Int = 0, episode: Int = 0, seriesKey: String = "") -> Channel {
        var c = Channel(name: name ?? title, url: url)
        c.logo = poster
        c.group = group
        c.kind = series ? .series : .movie
        c.rating = rating
        c.plot = plot
        c.genre = genres
        c.userAgent = userAgent
        c.referrer = referrer
        c.season = season
        c.episode = episode
        c.seriesKey = seriesKey
        c.sourceId = "catalog"
        return c
    }
}

struct CatalogRow: Identifiable {
    let id: String
    let title: String
    let items: [CatalogItem]
}

// MARK: - IMDb (Stremio Cinemeta, anahtarsız)

actor ImdbCache {
    static let shared = ImdbCache()
    private var metas: [String: CatalogItem] = [:]
    private var titles: [String: String] = [:]
    /// 2.5: imdb id → rating for every title, and when a title had no match (asked again after a week).
    private var ratings: [String: Double] = [:]
    private var missAt: [String: Double] = [:]
    /// 2.15: year and genres by imdb id (year filter, recommendations).
    struct Info: Codable { var y: String; var g: String }
    private var info: [String: Info] = [:]
    private let file: URL
    private let ratingsFile: URL
    private let infoFile: URL
    private var saveTask: Task<Void, Never>?

    init() {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("HKHAANNS", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        file = d.appendingPathComponent("imdb_titles.json")
        ratingsFile = d.appendingPathComponent("imdb_ratings.json")
        infoFile = d.appendingPathComponent("imdb_info.json")
        if let data = try? Data(contentsOf: infoFile), let i = try? JSONDecoder().decode([String: Info].self, from: data) { info = i }
        if let data = try? Data(contentsOf: file), let t = try? JSONDecoder().decode([String: String].self, from: data) { titles = t }
        if let data = try? Data(contentsOf: ratingsFile), let r = try? JSONDecoder().decode(Saved.self, from: data) { ratings = r.ratings; missAt = r.miss }
    }

    private struct Saved: Codable { var ratings: [String: Double]; var miss: [String: Double] }

    func meta(_ id: String) -> CatalogItem? { metas[id] }

    func put(_ m: CatalogItem, force: Bool = false) {
        if force || m.rating > 0 || metas[m.imdbId] == nil { metas[m.imdbId] = m }
        if m.rating > 0 && !m.imdbId.isEmpty { ratings[m.imdbId] = m.rating; saveSoon() }
        if !m.imdbId.isEmpty && !(m.year.isEmpty && m.genres.isEmpty) { info[m.imdbId] = Info(y: m.year, g: m.genres); saveSoon() }
    }

    /// Known title that nobody rated yet: asked again after a week.
    func unrated(_ id: String) { missAt[id] = Date().timeIntervalSince1970; saveSoon() }

    /// Copy of everything known, for sorting thousands of titles at once.
    struct Snapshot {
        let titles: [String: String]
        let ratings: [String: Double]
        let missAt: [String: Double]
        let info: [String: Info]
        func rating(_ k: String, now: Double) -> Double? { ImdbCache.known(k, titles, ratings, missAt, now) }
    }
    func snapshot() -> Snapshot { Snapshot(titles: titles, ratings: ratings, missAt: missAt, info: info) }

    private static func known(_ k: String, _ titles: [String: String], _ ratings: [String: Double], _ missAt: [String: Double], _ now: Double) -> Double? {
        guard let id = titles[k] else { return nil }
        if !id.isEmpty, let r = ratings[id] { return r }
        return now - (missAt[id.isEmpty ? k : id] ?? 0) > 7 * 86_400 ? nil : 0
    }

    func title(_ k: String) -> String? { titles[k] }

    func setTitle(_ k: String, _ v: String) {
        titles[k] = v
        if v.isEmpty { missAt[k] = Date().timeIntervalSince1970 } else { missAt[k] = nil }
        saveSoon()
    }

    /// > 0 rating, 0 no IMDb match, nil not looked up yet (or a week-old miss).
    func cachedRating(_ k: String) -> Double? {
        ImdbCache.known(k, titles, ratings, missAt, Date().timeIntervalSince1970)
    }

    /// Cards ask for hundreds of titles: write at most every 4 s.
    private func saveSoon() {
        if saveTask != nil { return }
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            self.writeNow()
        }
    }

    private func writeNow() {
        saveTask = nil
        if let d = try? JSONEncoder().encode(titles) { try? d.write(to: file, options: .atomic) }
        if let d = try? JSONEncoder().encode(info) { try? d.write(to: infoFile, options: .atomic) }
        if let d = try? JSONEncoder().encode(Saved(ratings: ratings, miss: missAt)) { try? d.write(to: ratingsFile, options: .atomic) }
    }
}

/// At most 4 Cinemeta lookups at a time (a grid of posters asks for many at once).
actor ImdbGate {
    static let shared = ImdbGate()
    private var free: Int
    init(free: Int = 4) { self.free = free }
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func acquire() async {
        if free > 0 { free -= 1; return }
        await withCheckedContinuation { waiting.append($0) }
    }
    func release() {
        if waiting.isEmpty { free += 1 } else { waiting.removeFirst().resume() }
    }
}

enum Imdb {
    static let base = "https://v3-cinemeta.strem.io"

    static func parse(_ o: JSON) -> CatalogItem {
        let id = o.str("imdb_id").nonEmpty(o.str("id"))
        var tr: [String] = []
        for t in o.arr("trailerStreams") { let y = t.str("ytId"); if !y.isEmpty && !tr.contains(y) { tr.append(y) } }
        for t in o.arr("trailers") { let y = t.str("source"); if !y.isEmpty && !tr.contains(y) { tr.append(y) } }
        var it = CatalogItem(id: id, title: o.str("name"))
        it.series = o.str("type") == "series"
        it.year = o.str("releaseInfo").nonEmpty(o.str("year"))
        let p = o.str("poster")
        it.poster = p.hasPrefix("http") ? p.replacingOccurrences(of: "/poster/small/", with: "/poster/medium/") : ""
        let b = o.str("background")
        it.backdrop = b.hasPrefix("http") ? b : ""
        it.plot = o.str("description")
        it.imdbId = id.hasPrefix("tt") ? id : ""
        it.rating = o.num("imdbRating")
        it.genres = o.list("genres").nonEmpty(o.list("genre"))
        it.runtime = o.str("runtime")
        it.trailers = tr
        it.cast = o.list("cast")
        it.director = o.list("director")
        return it
    }

    /// type movie/series, id top/year/imdbRating, extra "genre=Action" / "search=…".
    static func catalog(series: Bool, id: String, extra: String = "") async -> [CatalogItem] {
        let url = "\(base)/catalog/\(series ? "series" : "movie")/\(id)\(extra.isEmpty ? "" : "/" + extra).json"
        guard let o = try? await Api.obj(url) else { return [] }
        let items = o.arr("metas").map(parse).filter { !$0.title.isEmpty && !$0.imdbId.isEmpty }
        for m in items { await ImdbCache.shared.put(m) }
        return items
    }

    static func search(_ q: String, series: Bool) async -> [CatalogItem] {
        await catalog(series: series, id: "top", extra: "search=" + Api.enc(q.trimmed))
    }

    static func meta(_ id: String, series: Bool) async -> CatalogItem? {
        if let c = await ImdbCache.shared.meta(id), !c.plot.isEmpty, c.rating > 0 { return c }
        for t in (series ? ["series", "movie"] : ["movie", "series"]) {
            if let o = try? await Api.obj("\(base)/meta/\(t)/\(id).json"), let m = o.obj("meta"), !m.str("name").isEmpty {
                let it = parse(m)
                await ImdbCache.shared.put(it, force: true)
                return it
            }
        }
        return await ImdbCache.shared.meta(id)
    }

    // 2.15: compiled once, and every list title is worked out once (sorting asks for thousands of them).
    private static func rx(_ p: String, ci: Bool = false) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: ci ? [.caseInsensitive] : []) }
    private static let yearRx = rx("[(\\[]?\\b(19\\d{2}|20\\d{2})\\b[)\\]]?")
    private static let prefixRx = rx("^\\s*[A-Za-z]{2,3}\\s*[:|-]\\s+")
    private static let tagsRx = rx("\\[[^\\]]*]|\\([^)]*\\)|\\b(tr|türkçe|turkce|dublaj|altyazı|altyazi|altyazılı|subtitles|dual|multi|1080p|720p|2160p|4k|uhd|fhd|hd|webrip|web-dl|bluray|hevc|x264|x265)\\b", ci: true)
    private static let endRx = rx("(\\s*[-|:]\\s*)+$")
    private static let sepRx = rx("(\\s+[-|]\\s*)+(?=\\s)")
    private static let spaceRx = rx("\\s+")
    private static let segTagRx = rx("^(?:(?:tr|en|eng|de|es|fr|it|ar|ru|pt|nl|jp|ja|kr|ko|zh|hi|multi|dual|short|4k|uhd|fhd|hd|hdr|sub|dub|dublaj|dublajl[ıi]|altyaz[ıi]|altyaz[ıi]l[ıi]|subtitles?|türkçe|turkce)(?:[\\s\\-+/,]+|$))+$", ci: true)
    private static let segYearRx = rx("^\\(?((?:19|20)\\d{2})\\)?$")

    private static func sub(_ r: NSRegularExpression, _ s: String, _ with: String) -> String {
        r.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with)
    }
    private static func group(_ r: NSRegularExpression, _ s: String) -> String? {
        guard let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let g = Range(m.range(at: 1), in: s) else { return nil }
        return String(s[g])
    }
    private static func matches(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }

    struct Parts { let title: String; let folded: String; let year: String }
    private static let partsLock = NSLock()
    private static var partsMemo: [String: Parts] = [:]

    static func parts(_ raw: String) -> Parts {
        partsLock.lock()
        let hit = partsMemo[raw]
        partsLock.unlock()
        if let hit { return hit }
        let (t, y) = workOut(raw)
        let p = Parts(title: t, folded: t.folded, year: y)
        partsLock.lock()
        partsMemo[raw] = p
        partsLock.unlock()
        return p
    }

    /// "TR: Inception (2010) [Dublaj]" → ("Inception", "2010"); "Film | 2019 | TR Subtitles" → ("Film", "2019").
    static func cleanTitle(_ raw: String) -> (String, String) {
        let p = parts(raw)
        return (p.title, p.year)
    }

    private static func workOut(_ raw: String) -> (String, String) {
        if raw.contains("|") {
            let segs = raw.components(separatedBy: "|").map(\.trimmed).filter { !$0.isEmpty }
            if segs.count > 1 {
                let i = segs.firstIndex { !matches(segTagRx, $0) && !matches(segYearRx, $0) } ?? 0
                let year = segs.enumerated().filter { $0.offset != i }.compactMap { group(segYearRx, $0.element) }.first
                let (t, y) = cleanPlain(segs[i], hasYear: year != nil)
                return (t.nonEmpty(segs[i]), year ?? y)
            }
        }
        return cleanPlain(raw, hasYear: false)
    }

    /// hasYear: the year stood on its own, so a number in the name ("Blade Runner 2049") belongs to it.
    private static func cleanPlain(_ raw: String, hasYear: Bool) -> (String, String) {
        let year = hasYear ? "" : group(yearRx, raw) ?? ""
        var t = sub(prefixRx, raw, "")
        if !hasYear { t = sub(yearRx, t, " ") }
        t = sub(tagsRx, t, " ")
        t = sub(spaceRx, sub(sepRx, sub(endRx, t, ""), " "), " ").trimmed
        return (t, year)
    }

    /// Name for comparing: no accents or punctuation, "&" = "and".
    static func plain(_ s: String) -> String { s.replacingOccurrences(of: "&", with: " and ").folded }

    static func key(_ raw: String, series: Bool, year: String = "") -> String? {
        let p = parts(raw)
        guard p.title.count >= 2 else { return nil }
        return p.folded + "|" + (year.isEmpty ? p.year : year) + "|" + (series ? "s" : "m")
    }

    /// Without network: > 0 rating, 0 no match, nil unknown.
    static func cachedRating(_ raw: String, series: Bool) async -> Double? {
        guard let k = key(raw, series: series) else { return 0 }
        return await ImdbCache.shared.cachedRating(k)
    }

    /// Poster cards: the cached rating, else a gated lookup. 0 = none.
    static func rating(_ raw: String, series: Bool) async -> Double {
        if let r = await cachedRating(raw, series: series) { return r }
        await ImdbGate.shared.acquire()
        if Task.isCancelled { await ImdbGate.shared.release(); return 0 }
        let m = await lookup(raw, series: series)
        await ImdbGate.shared.release()
        return m?.rating ?? 0
    }

    /// Same rule as Android Imdb.pick: Cinemeta answers in English ("Başlangıç" → "Inception"), so a
    /// different name is accepted only when the year agrees; a wrong rating is worse than none.
    static func pick(_ found: [CatalogItem], title: String, year y: String) -> CatalogItem? {
        let want = title.folded
        let yi = Int(y) ?? 0
        func yearOk(_ m: CatalogItem) -> Bool { yi > 0 && Int(String(m.year.prefix(4))) == yi }
        func inRun(_ m: CatalogItem) -> Bool {
            guard yi > 0 else { return false }
            let ys = m.year.allMatches("\\d{4}").compactMap { Int($0) }
            guard let from = ys.first else { return false }
            let open = m.year.trimmed.hasSuffix("–") || m.year.trimmed.hasSuffix("-")
            let to = ys.count > 1 ? ys[1] : (open ? 9999 : from)
            return yi >= from && yi <= to
        }
        return found.first(where: { $0.title.folded == want && (yi == 0 || yearOk($0)) })
            ?? found.first(where: { $0.title.folded == want && inRun($0) })
            ?? found.prefix(3).first(where: { yearOk($0) && ($0.title.folded.contains(want) || want.contains($0.title.folded)) })
            ?? found.prefix(2).first(where: { yearOk($0) })
    }

    private static let filmIds: Set<String> = ["movie", "tvMovie", "video", "short", "tvSpecial", "tvShort"]
    private static let showIds: Set<String> = ["tvSeries", "tvMiniSeries"]

    /// IMDb's own suggestion service ("Esaretin Bedeli" → tt0111161); nil = network trouble.
    private static func suggest(_ title: String, series: Bool) async -> [CatalogItem]? {
        let q = title.lowercased(with: Locale(identifier: "tr_TR")).replacingRegex("[/?#%\\\\]+", with: " ").trimmed
        if q.isEmpty { return [] }
        guard let o = try? await Api.obj("https://v3.sg.media-imdb.com/suggestion/x/\(Api.enc(q)).json") else { return nil }
        let want = series ? showIds : filmIds
        return o.arr("d").filter { $0.str("id").hasPrefix("tt") && want.contains($0.str("qid")) }.map { d in
            var it = CatalogItem(id: d.str("id"), title: d.str("l"))
            it.series = series
            it.imdbId = d.str("id")
            it.year = d.str("yr").nonEmpty(d.str("y"))
            return it
        }
    }

    /// Same name and year; a year off by one; a season's year; then (Turkish name, English answer) the year alone among the first three.
    static func pickSuggest(_ found: [CatalogItem], title: String, year y: String) -> CatalogItem? {
        let want = plain(title)
        let same = found.filter { plain($0.title) == want }
        guard let yi = Int(y) else { return same.first }
        func from(_ m: CatalogItem) -> Int { Int(m.year.prefix(4)) ?? 0 }
        func inRun(_ m: CatalogItem) -> Bool {
            let ys = m.year.allMatches("\\d{4}").compactMap { Int($0) }
            guard let a = ys.first else { return false }
            let open = m.year.trimmed.hasSuffix("–") || m.year.trimmed.hasSuffix("-")
            return yi >= a && yi <= (ys.count > 1 ? ys[1] : (open ? 9999 : a))
        }
        return same.first { from($0) == yi } ?? same.first { abs(from($0) - yi) <= 1 } ?? same.first { inRun($0) }
            ?? found.prefix(3).first { from($0) == yi }
    }

    /// IPTV title → IMDb entry (remembered on disk).
    static func lookup(_ raw: String, series: Bool, year: String = "") async -> CatalogItem? {
        guard let k = key(raw, series: series, year: year) else { return nil }
        let p = parts(raw)
        let y = year.isEmpty ? p.year : year
        let known = await ImdbCache.shared.title(k)
        let knownMiss = await ImdbCache.shared.cachedRating(k) == 0
        if let id = known, !id.isEmpty || knownMiss {
            return id.isEmpty ? nil : await rated(id, series: series)
        }
        // 2.15: IMDb's suggestions first (they know the Turkish names), then Cinemeta's search.
        let sug = await suggest(p.title, series: series)
        var best = sug.flatMap { pickSuggest($0, title: p.title, year: y) }
        if best == nil {
            let o = try? await Api.obj("\(base)/catalog/\(series ? "series" : "movie")/top/search=\(Api.enc(p.title)).json")
            let found = o?.arr("metas").map(parse).filter { !$0.title.isEmpty && !$0.imdbId.isEmpty }
            best = found.flatMap { pick($0, title: p.title, year: y) }
            // Network trouble: not remembered as "no match".
            if best == nil && (sug == nil || found == nil) { return nil }
        }
        await ImdbCache.shared.setTitle(k, best?.imdbId ?? "")
        guard let b = best else { return nil }
        if !b.plot.isEmpty && b.rating > 0 { await ImdbCache.shared.put(b); return b }
        return await rated(b.imdbId, series: series) ?? b
    }

    private static func rated(_ id: String, series: Bool) async -> CatalogItem? {
        if let m = await ImdbCache.shared.meta(id), m.rating > 0 { return m }
        let m = await meta(id, series: series)
        if let m, m.rating <= 0 { await ImdbCache.shared.unrated(id) }
        return m
    }
}

// MARK: - Jellyfin / Emby / Plex

struct ServerAccount: Codable, Identifiable, Hashable {
    var id: String
    var type: String
    var name: String
    var server: String
    var userId: String
    var token: String
    var user: String

    var icon: String { type == "plex" ? "🟠" : type == "emby" ? "🟢" : "🪼" }
    var label: String { type == "plex" ? "Plex" : type == "emby" ? "Emby" : "Jellyfin" }
}

struct ServerEpisode: Identifiable, Hashable {
    let id: String
    let title: String
    let season: Int
    let episode: Int
    let url: String
    let thumb: String
    let plot: String
    let progress: Double
}

enum MediaServers {
    static var accounts: [ServerAccount] {
        get { (try? JSONDecoder().decode([ServerAccount].self, from: UserDefaults.standard.data(forKey: "srv_accounts") ?? Data())) ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "srv_accounts") }
    }
    static func add(_ a: ServerAccount) { accounts = accounts.filter { $0.id != a.id } + [a] }
    static func remove(_ id: String) { accounts = accounts.filter { $0.id != id } }
    static func byId(_ id: String) -> ServerAccount? { accounts.first { $0.id == id } }

    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0" }
    static var deviceId: String {
        let d = UserDefaults.standard
        if let v = d.string(forKey: "srv_device"), !v.isEmpty { return v }
        let v = UUID().uuidString
        d.set(v, forKey: "srv_device")
        return v
    }

    static func normalize(_ u: String) -> String {
        var s = u.trimmed
        while s.hasSuffix("/") { s.removeLast() }
        return s.lowercased().hasPrefix("http") ? s : "http://" + s
    }

    // Jellyfin / Emby
    static func embyAuth(_ token: String) -> String {
        "MediaBrowser Client=\"GOKTURKSS\", Device=\"iPhone\", DeviceId=\"\(deviceId)\", Version=\"\(version)\"" + (token.isEmpty ? "" : ", Token=\"\(token)\"")
    }

    static func eget(_ a: ServerAccount, _ path: String) async throws -> Any {
        try await Api.json(a.server + path, headers: ["X-Emby-Authorization": embyAuth(a.token), "X-Emby-Token": a.token])
    }

    static func loginEmby(type: String, server: String, user: String, pass: String) async throws -> ServerAccount {
        let b0 = normalize(server)
        var last: Error = NetError.bad("Sunucuya ulaşılamadı")
        for b in [b0, b0 + (type == "emby" ? "/emby" : "/jellyfin")] {
            do {
                let o = try await Api.obj(b + "/Users/AuthenticateByName", method: "POST",
                                          headers: ["X-Emby-Authorization": embyAuth(""), "Authorization": embyAuth("")],
                                          body: ["Username": user, "Pw": pass, "Password": pass])
                let u = o.obj("User") ?? [:]
                var name = type == "emby" ? "Emby" : "Jellyfin"
                if let i = try? await Api.obj(b + "/System/Info/Public"), !i.str("ServerName").isEmpty { name = i.str("ServerName") }
                return ServerAccount(id: "\(type):\(o.str("ServerId").nonEmpty(b)):\(u.str("Id"))", type: type, name: name, server: b,
                                     userId: u.str("Id"), token: o.str("AccessToken"), user: u.str("Name").nonEmpty(user))
            } catch NetError.status(let c) where c == 401 {
                throw NetError.status(401)
            } catch {
                last = error
            }
        }
        throw last
    }

    static func eimg(_ a: ServerAccount, _ id: String, _ kind: String = "Primary", _ w: Int = 360) -> String {
        "\(a.server)/Items/\(id)/Images/\(kind)?maxWidth=\(w)&quality=85&api_key=\(a.token)"
    }

    static let ef = "Fields=Overview,ProviderIds,Genres,ProductionYear,CommunityRating&EnableImageTypes=Primary,Backdrop"

    static func eitem(_ a: ServerAccount, _ o: JSON) -> CatalogItem {
        let ep = o.str("Type") == "Episode"
        let img = ep ? o.str("SeriesId").nonEmpty(o.str("Id")) : o.str("Id")
        let p = o.obj("ProviderIds") ?? [:]
        let mins = Int(o.num("RunTimeTicks") / 600_000_000)
        var it = CatalogItem(id: "\(a.id):\(o.str("Id"))", title: ep ? o.str("SeriesName") : o.str("Name"))
        it.series = o.str("Type") == "Series" || ep
        it.year = o.str("ProductionYear")
        it.poster = eimg(a, img)
        it.backdrop = eimg(a, ep ? o.str("Id") : img, ep ? "Primary" : "Backdrop/0", 1280)
        it.plot = o.str("Overview")
        it.imdbId = p.str("Imdb").nonEmpty(p.str("IMDB"))
        it.rating = o.num("CommunityRating")
        it.genres = o.list("Genres")
        it.runtime = mins > 0 ? "\(mins) dk" : ""
        it.serverAcc = a.id
        it.serverItem = o.str("Id")
        it.progress = (o.obj("UserData")?.num("PlayedPercentage") ?? 0) / 100
        it.badge = ep ? "S\(o.int("ParentIndexNumber"))·B\(o.int("IndexNumber"))" : ""
        it.episode = ep
        return it
    }

    static func eitems(_ a: ServerAccount, _ path: String) async throws -> [CatalogItem] {
        let o = try await eget(a, path)
        let list: [JSON] = (o as? [JSON]) ?? ((o as? JSON)?.arr("Items") ?? [])
        return list.map { eitem(a, $0) }
    }

    static func estream(_ a: ServerAccount, _ id: String) -> String {
        "\(a.server)/Videos/\(id)/stream?static=true&MediaSourceId=\(id)&api_key=\(a.token)&DeviceId=\(deviceId)"
    }

    // Plex
    static func plexHeaders(_ token: String = "") -> [String: String] {
        var h = ["X-Plex-Product": "GOKTURKSS", "X-Plex-Version": version, "X-Plex-Client-Identifier": deviceId, "X-Plex-Device-Name": "iPhone", "X-Plex-Platform": "iOS"]
        if !token.isEmpty { h["X-Plex-Token"] = token }
        return h
    }

    static func plexPin() async throws -> (Int, String) {
        let o = try await Api.obj("https://plex.tv/api/v2/pins", method: "POST", headers: plexHeaders())
        return (o.int("id"), o.str("code"))
    }

    static func plexPinToken(_ id: Int) async -> String? {
        guard let o = try? await Api.obj("https://plex.tv/api/v2/pins/\(id)", headers: plexHeaders()) else { return nil }
        let t = o.str("authToken")
        return t.isEmpty ? nil : t
    }

    private static func flag(_ o: JSON, _ k: String) -> Bool { (o[k] as? Bool) == true || (o[k] as? NSNumber)?.boolValue == true }

    static func plexServers(_ tok: String) async -> [ServerAccount] {
        guard let res = try? await Api.json("https://plex.tv/api/v2/resources?includeHttps=1&includeRelay=1", headers: plexHeaders(tok)),
              let arr = res as? [JSON] else { return [] }
        var out: [ServerAccount] = []
        for r in arr where r.str("provides").contains("server") {
            let token = r.str("accessToken").nonEmpty(tok)
            let conns = r.arr("connections").sorted { a, b in
                if flag(a, "relay") != flag(b, "relay") { return !flag(a, "relay") }
                return flag(a, "local") && !flag(b, "local")
            }
            for c in conns {
                let uri = c.str("uri")
                if (try? await Api.json(uri + "/identity", headers: plexHeaders(token), timeout: 4)) != nil {
                    out.append(ServerAccount(id: "plex:" + r.str("clientIdentifier"), type: "plex", name: r.str("name").nonEmpty("Plex"),
                                             server: normalize(uri), userId: "", token: token, user: ""))
                    break
                }
            }
        }
        return out
    }

    static func plexManual(server: String, token: String) async throws -> ServerAccount {
        let b = normalize(server)
        let o = try await Api.obj(b + "/identity", headers: plexHeaders(token))
        let mid = o.obj("MediaContainer")?.str("machineIdentifier") ?? ""
        return ServerAccount(id: "plex:" + mid.nonEmpty(b), type: "plex", name: "Plex", server: b, userId: "", token: token, user: "")
    }

    static func pget(_ a: ServerAccount, _ path: String) async throws -> JSON {
        let o = try await Api.obj(a.server + path, headers: plexHeaders(a.token))
        return o.obj("MediaContainer") ?? [:]
    }

    static func pimg(_ a: ServerAccount, _ p: String, _ w: Int = 360, _ h: Int = 540) -> String {
        p.isEmpty ? "" : "\(a.server)/photo/:/transcode?width=\(w)&height=\(h)&minSize=1&upscale=1&url=\(Api.enc(p))&X-Plex-Token=\(a.token)"
    }

    static func pitem(_ a: ServerAccount, _ o: JSON) -> CatalogItem {
        let ep = o.str("type") == "episode"
        let guid = o.arr("Guid").map { $0.str("id") }.first(where: { $0.hasPrefix("imdb://") }) ?? ""
        var it = CatalogItem(id: "\(a.id):\(o.str("ratingKey"))", title: ep ? o.str("grandparentTitle") : o.str("title"))
        it.series = o.str("type") == "show" || ep
        it.year = o.str("year")
        it.poster = pimg(a, ep ? o.str("grandparentThumb") : o.str("thumb"))
        it.backdrop = pimg(a, o.str("art").nonEmpty(o.str("thumb")), 1280, 720)
        it.plot = o.str("summary")
        it.imdbId = guid.replacingOccurrences(of: "imdb://", with: "")
        it.rating = o.num("audienceRating") > 0 ? o.num("audienceRating") : o.num("rating")
        it.genres = o.arr("Genre").map { $0.str("tag") }.joined(separator: ", ")
        let d = o.num("duration")
        it.runtime = d > 0 ? "\(Int(d / 60000)) dk" : ""
        it.serverAcc = a.id
        it.serverItem = o.str("ratingKey")
        it.progress = d > 0 ? o.num("viewOffset") / d : 0
        it.badge = ep ? "S\(o.int("parentIndex"))·B\(o.int("index"))" : ""
        it.episode = ep
        return it
    }

    static func ppart(_ a: ServerAccount, _ o: JSON) -> String {
        guard let k = o.arr("Media").first?.arr("Part").first?.str("key"), !k.isEmpty else { return "" }
        return "\(a.server)\(k)?X-Plex-Token=\(a.token)"
    }

    static func pitems(_ a: ServerAccount, _ path: String) async throws -> [CatalogItem] {
        let c = try await pget(a, path)
        return c.arr("Metadata").map { pitem(a, $0) }
    }

    // Common
    static func rows(_ a: ServerAccount) async -> [CatalogRow] {
        let name = "\(a.icon) \(a.name)"
        var out: [CatalogRow] = []
        func add(_ k: String, _ t: String, _ items: [CatalogItem]) {
            if !items.isEmpty { out.append(CatalogRow(id: a.id + ":" + k, title: "\(name) · \(t)", items: items)) }
        }
        if a.type == "plex" {
            add("deck", "İzlemeye devam et", (try? await pitems(a, "/library/onDeck?includeGuids=1")) ?? [])
            let secs = (try? await pget(a, "/library/sections"))?.arr("Directory") ?? []
            for s in secs where s.str("type") == "movie" || s.str("type") == "show" {
                let path = "/library/sections/\(s.str("key"))/all?sort=addedAt:desc&includeGuids=1&X-Plex-Container-Start=0&X-Plex-Container-Size=40"
                add(s.str("key"), s.str("title"), (try? await pitems(a, path)) ?? [])
            }
        } else {
            let u = "/Users/\(a.userId)"
            add("resume", "İzlemeye devam et", (try? await eitems(a, "\(u)/Items/Resume?Limit=24&MediaTypes=Video&\(ef)")) ?? [])
            add("movies", "Filmler", (try? await eitems(a, "\(u)/Items?IncludeItemTypes=Movie&Recursive=true&SortBy=DateCreated&SortOrder=Descending&Limit=40&\(ef)")) ?? [])
            add("series", "Diziler", (try? await eitems(a, "\(u)/Items?IncludeItemTypes=Series&Recursive=true&SortBy=DateCreated&SortOrder=Descending&Limit=40&\(ef)")) ?? [])
        }
        return out
    }

    static func search(_ a: ServerAccount, _ q: String) async -> [CatalogItem] {
        if a.type == "plex" {
            let l = (try? await pitems(a, "/search?query=\(Api.enc(q))&includeGuids=1")) ?? []
            return l.filter { !$0.episode }
        }
        return (try? await eitems(a, "/Users/\(a.userId)/Items?searchTerm=\(Api.enc(q))&IncludeItemTypes=Movie,Series&Recursive=true&Limit=30&\(ef)")) ?? []
    }

    static func streamUrl(_ a: ServerAccount, _ id: String) async throws -> String {
        if a.type != "plex" { return estream(a, id) }
        let c = try await pget(a, "/library/metadata/\(id)")
        guard let o = c.arr("Metadata").first else { throw NetError.bad("Oynatılabilir dosya yok") }
        let u = ppart(a, o)
        if u.isEmpty { throw NetError.bad("Oynatılabilir dosya yok") }
        return u
    }

    static func episodes(_ a: ServerAccount, _ sid: String) async throws -> [ServerEpisode] {
        if a.type == "plex" {
            let c = try await pget(a, "/library/metadata/\(sid)/allLeaves")
            return c.arr("Metadata").compactMap { o -> ServerEpisode? in
                let u = ppart(a, o)
                if u.isEmpty { return nil }
                let d = o.num("duration")
                return ServerEpisode(id: o.str("ratingKey"), title: o.str("title"), season: o.int("parentIndex"), episode: o.int("index"), url: u,
                                     thumb: pimg(a, o.str("thumb"), 400, 225), plot: o.str("summary"), progress: d > 0 ? o.num("viewOffset") / d : 0)
            }
        }
        let raw = try await eget(a, "/Shows/\(sid)/Episodes?UserId=\(a.userId)&Fields=Overview")
        let o = raw as? JSON ?? [:]
        return o.arr("Items").map { x in
            ServerEpisode(id: x.str("Id"), title: x.str("Name"), season: x.int("ParentIndexNumber"), episode: x.int("IndexNumber"), url: estream(a, x.str("Id")),
                          thumb: eimg(a, x.str("Id"), "Primary", 400), plot: x.str("Overview"), progress: (x.obj("UserData")?.num("PlayedPercentage") ?? 0) / 100)
        }
    }

    static func seriesOf(_ a: ServerAccount, _ epId: String) async -> String? {
        if a.type == "plex" {
            let k = (try? await pget(a, "/library/metadata/\(epId)"))?.arr("Metadata").first?.str("grandparentRatingKey") ?? ""
            return k.isEmpty ? nil : k
        }
        let raw = try? await eget(a, "/Users/\(a.userId)/Items/\(epId)")
        let k = (raw as? JSON)?.str("SeriesId") ?? ""
        return k.isEmpty ? nil : k
    }
}

// MARK: - Trakt (kullanıcının kendi API anahtarı ile)

enum Trakt {
    static let api = "https://api.trakt.tv"
    private static var d: UserDefaults { UserDefaults.standard }
    static var clientId: String {
        get { d.string(forKey: "trakt_id") ?? "" }
        set { d.set(newValue.trimmed, forKey: "trakt_id") }
    }
    static var clientSecret: String {
        get { d.string(forKey: "trakt_secret") ?? "" }
        set { d.set(newValue.trimmed, forKey: "trakt_secret") }
    }
    static var access: String {
        get { d.string(forKey: "trakt_access") ?? "" }
        set { d.set(newValue, forKey: "trakt_access") }
    }
    static var user: String {
        get { d.string(forKey: "trakt_user") ?? "" }
        set { d.set(newValue, forKey: "trakt_user") }
    }
    static var signedIn: Bool { !access.isEmpty }

    static func headers(_ auth: Bool = false) -> [String: String] {
        var h = ["trakt-api-version": "2", "trakt-api-key": clientId]
        if auth && signedIn { h["Authorization"] = "Bearer " + access }
        return h
    }

    private static func list(_ path: String, series: Bool, auth: Bool = false) async -> [CatalogItem] {
        guard let res = try? await Api.json(api + path, headers: headers(auth)), let arr = res as? [JSON] else { return [] }
        var out: [CatalogItem] = []
        for x in arr {
            let o = x.obj(series ? "show" : "movie") ?? x
            let imdb = o.obj("ids")?.str("imdb") ?? ""
            if imdb.isEmpty { continue }
            let c = await ImdbCache.shared.meta(imdb)
            var it = CatalogItem(id: imdb, title: o.str("title"))
            it.series = series
            it.year = o.str("year")
            it.imdbId = imdb
            it.plot = o.str("overview")
            it.poster = (c?.poster ?? "").nonEmpty("https://images.metahub.space/poster/medium/\(imdb)/img")
            it.backdrop = (c?.backdrop ?? "").nonEmpty("https://images.metahub.space/background/medium/\(imdb)/img")
            it.rating = c?.rating ?? 0
            out.append(it)
        }
        return out
    }

    static func rows() async -> [CatalogRow] {
        guard !clientId.isEmpty else { return [] }
        var out: [CatalogRow] = []
        if signedIn {
            let m = await list("/sync/watchlist/movies/added", series: false, auth: true)
            let s = await list("/sync/watchlist/shows/added", series: true, auth: true)
            if !(m + s).isEmpty { out.append(CatalogRow(id: "trakt:wl", title: "Trakt · İzleme listem", items: m + s)) }
        }
        let defs: [(String, String, String, Bool)] = [
            ("tm", "Şu an trend filmler", "/movies/trending?limit=30", false),
            ("ts", "Şu an trend diziler", "/shows/trending?limit=30", true),
            ("ta", "Merakla beklenenler", "/movies/anticipated?limit=30", false),
        ]
        for (k, t, p, s) in defs {
            let items = await list(p, series: s)
            if !items.isEmpty { out.append(CatalogRow(id: "trakt:" + k, title: "Trakt · " + t, items: items)) }
        }
        return out
    }

    static func startDevice() async throws -> JSON {
        try await Api.obj(api + "/oauth/device/code", method: "POST", headers: headers(), body: ["client_id": clientId])
    }

    /// true = signed in, false = still waiting; throws when the code expired or was denied.
    static func pollDevice(_ code: String) async throws -> Bool {
        let r = try await Api.data(api + "/oauth/device/token", method: "POST", headers: headers(),
                                   body: ["code": code, "client_id": clientId, "client_secret": clientSecret])
        if r.1 == 200, let o = (try? JSONSerialization.jsonObject(with: r.0)) as? JSON {
            access = o.str("access_token")
            if let u = try? await Api.obj(api + "/users/settings", headers: headers(true)) { user = u.obj("user")?.str("username") ?? "" }
            return true
        }
        if r.1 == 400 || r.1 == 429 { return false }
        throw NetError.bad(r.1 == 418 ? "Trakt girişi reddedildi" : "Trakt kodunun süresi doldu")
    }

    static func setWatchlist(_ it: CatalogItem, add: Bool) async -> Bool {
        guard signedIn, !it.imdbId.isEmpty else { return false }
        let body: JSON = [it.series ? "shows" : "movies": [["ids": ["imdb": it.imdbId]]]]
        guard let r = try? await Api.data(api + (add ? "/sync/watchlist" : "/sync/watchlist/remove"), method: "POST", headers: headers(true), body: body) else { return false }
        return (200..<300).contains(r.1)
    }

    static func signOut() {
        access = ""
        user = ""
    }
}

// MARK: - Eklentiler (kullanıcının eklediği medya kaynakları, Stremio eklenti protokolü)
// Uygulama hiçbir eklentiyle gelmez; yalnızca doğrudan http(s) video bağlantıları oynatılır (torrent yok).

struct AddonInfo: Codable, Identifiable, Hashable {
    var id: String
    var base: String
    var name: String
    var version: String
    var description: String
    /// The manifest as JSON text (resources, catalogs, types).
    var manifest: String

    var json: JSON { ((try? JSONSerialization.jsonObject(with: Data(manifest.utf8))) as? JSON) ?? [:] }
}

struct AddonVideo: Identifiable, Hashable {
    let id: String
    let season: Int
    let episode: Int
    let title: String
    let released: String
}

struct AddonStream: Identifiable, Hashable {
    var id: String { url + "|" + title }
    let addon: String
    let title: String
    let url: String
    let userAgent: String
    let referrer: String
}

enum Addons {
    static var all: [AddonInfo] {
        get { (try? JSONDecoder().decode([AddonInfo].self, from: UserDefaults.standard.data(forKey: "addons") ?? Data())) ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "addons") }
    }

    static func baseOf(_ url: String) -> String {
        var u = url.trimmed.replacingRegex("^stremio://", with: "https://", ci: true)
        if u.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) == nil { u = "https://" + u }
        u = u.replacingRegex("/manifest\\.json(\\?.*)?$", with: "", ci: true)
        while u.hasSuffix("/") { u.removeLast() }
        return u
    }

    static func add(_ url: String) async throws -> AddonInfo {
        let base = baseOf(url)
        let r = try await Api.data(base + "/manifest.json", timeout: 12)
        guard r.1 == 200, let m = (try? JSONSerialization.jsonObject(with: r.0)) as? JSON, !m.str("id").isEmpty, !m.str("name").isEmpty else {
            throw NetError.bad("Geçerli bir eklenti adresi değil (manifest.json okunamadı)")
        }
        let a = AddonInfo(id: m.str("id"), base: base, name: m.str("name"), version: m.str("version"), description: m.str("description"),
                          manifest: String(decoding: r.0, as: UTF8.self))
        all = all.filter { $0.id != a.id } + [a]
        return a
    }

    static func remove(_ id: String) { all = all.filter { $0.id != id } }

    /// Does this add-on serve `res` ("stream", "meta", "catalog") for the type and id? Empty type/id = any.
    static func handles(_ a: AddonInfo, _ res: String, _ type: String, _ id: String) -> Bool {
        let m = a.json
        for r in (m["resources"] as? [Any]) ?? [] {
            let o = r as? JSON
            let name = o?.str("name") ?? ((r as? String) ?? "")
            if name != res { continue }
            var types = o?.strs("types") ?? []
            if types.isEmpty { types = m.strs("types") }
            var pre: [String] = m.strs("idPrefixes")
            if let o, o["idPrefixes"] != nil { pre = o.strs("idPrefixes") }
            let typeOk = types.isEmpty || type.isEmpty || types.contains(type)
            let idOk = pre.isEmpty || id.isEmpty || pre.contains(where: { id.hasPrefix($0) })
            return typeOk && idOk
        }
        return false
    }

    static var hasStreams: Bool { all.contains(where: { handles($0, "stream", "", "") }) }

    private static func item(_ a: AddonInfo, _ o: JSON) -> CatalogItem {
        var it = Imdb.parse(o)
        it.id = "addon:\(a.id):\(o.str("id"))"
        it.series = o.str("type") == "series"
        it.addonBase = a.base
        it.addonType = o.str("type")
        it.addonId = o.str("id")
        return it
    }

    private static func metas(_ a: AddonInfo, _ url: String, _ limit: Int) async -> [CatalogItem] {
        guard let o = try? await Api.obj(url, timeout: 15) else { return [] }
        let ok = o.arr("metas").filter { !$0.str("id").isEmpty && !$0.str("name").isEmpty }
        return Array(ok.prefix(limit)).map { item(a, $0) }
    }

    private static func required(_ c: JSON) -> Bool {
        !c.strs("extraRequired").isEmpty || c.arr("extra").contains(where: { ($0["isRequired"] as? Bool) == true })
    }

    private static func searchable(_ c: JSON) -> Bool {
        c.strs("extraRequired").contains("search") || c.arr("extra").contains(where: { $0.str("name") == "search" })
    }

    static func rows() async -> [CatalogRow] {
        var out: [CatalogRow] = []
        for a in all {
            let cats = Array(a.json.arr("catalogs").filter { !required($0) }.prefix(6))
            for c in cats {
                let items = await metas(a, "\(a.base)/catalog/\(c.str("type"))/\(Api.enc(c.str("id"))).json", 60)
                if !items.isEmpty {
                    out.append(CatalogRow(id: "addon:\(a.id):\(c.str("type")):\(c.str("id"))", title: "🧩 \(a.name) · \(c.str("name").nonEmpty(c.str("id")))", items: items))
                }
            }
        }
        return out
    }

    static func search(_ q: String) async -> [CatalogItem] {
        var out: [CatalogItem] = []
        for a in all {
            for c in a.json.arr("catalogs") where searchable(c) {
                out += await metas(a, "\(a.base)/catalog/\(c.str("type"))/\(Api.enc(c.str("id")))/search=\(Api.enc(q)).json", 20)
            }
        }
        return out
    }

    /// Episodes of a series, from an add-on's meta or from Cinemeta for IMDb ids.
    static func videos(_ it: CatalogItem) async -> [AddonVideo] {
        let id = it.addonId.nonEmpty(it.imdbId)
        var bases = all.filter { handles($0, "meta", "series", id) }.map { $0.base }
        if id.hasPrefix("tt") { bases.append(Imdb.base) }
        for b in bases {
            guard let o = try? await Api.obj("\(b)/meta/series/\(Api.enc(id)).json", timeout: 15), let m = o.obj("meta") else { continue }
            let v = m.arr("videos").map { x in
                AddonVideo(id: x.str("id"), season: x.int("season"), episode: x.int("episode") > 0 ? x.int("episode") : x.int("number"),
                           title: x.str("name").nonEmpty(x.str("title")), released: String(x.str("released").prefix(10)))
            }
            let sorted = v.filter { !$0.id.isEmpty }.sorted { $0.season != $1.season ? $0.season < $1.season : $0.episode < $1.episode }
            if !sorted.isEmpty { return sorted }
        }
        return []
    }

    /// Playable links for a film or an episode from every add-on that serves streams.
    static func streams(type: String, id: String) async -> [AddonStream] {
        var out: [AddonStream] = []
        for a in all where handles(a, "stream", type, id) {
            guard let o = try? await Api.obj("\(a.base)/stream/\(type)/\(Api.enc(id)).json", timeout: 20) else { continue }
            for s in o.arr("streams") {
                let url = s.str("url")
                guard url.hasPrefix("http://") || url.hasPrefix("https://") else { continue }
                let h = s.obj("behaviorHints")?.obj("proxyHeaders")?.obj("request") ?? [:]
                let title = [s.str("name"), s.str("title").nonEmpty(s.str("description"))].filter { !$0.isEmpty }
                    .joined(separator: " · ").replacingOccurrences(of: "\n", with: " · ")
                out.append(AddonStream(addon: a.name, title: title.nonEmpty(a.name), url: url,
                                       userAgent: h.str("User-Agent").nonEmpty(h.str("user-agent")),
                                       referrer: h.str("Referer").nonEmpty(h.str("referer"))))
            }
        }
        return out
    }
}

// MARK: - Uzaktan ayar (Yönetim paneli: remote.json)

struct Announcement: Identifiable {
    let id: String
    let title: String
    let text: String
    let level: String
    let url: String
}

@MainActor
final class RemoteConfig: ObservableObject {
    static let shared = RemoteConfig()
    nonisolated static let url = "https://raw.githubusercontent.com/hkhank35-cpu/hkhanss/main/remote.json"
    @Published private(set) var cfg: JSON = [:]

    init() {
        if let d = UserDefaults.standard.data(forKey: "remote_cfg"), let o = (try? JSONSerialization.jsonObject(with: d)) as? JSON { cfg = o }
    }

    nonisolated static var deviceId: String {
        let d = UserDefaults.standard
        if let v = d.string(forKey: "gk_device"), !v.isEmpty { return v }
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        let v = "GK-" + String((0..<6).map { _ in chars.randomElement() ?? "X" })
        d.set(v, forKey: "gk_device")
        return v
    }

    @discardableResult
    func refresh() async -> Bool {
        guard let r = try? await Api.data(Self.url + "?t=\(Int(Date().timeIntervalSince1970 / 60))", timeout: 15), r.1 == 200,
              let o = (try? JSONSerialization.jsonObject(with: r.0)) as? JSON else { return false }
        cfg = o
        UserDefaults.standard.set(r.0, forKey: "remote_cfg")
        return true
    }

    private func feature(_ n: String) -> Bool { (cfg.obj("features")?[n] as? Bool) != false }
    var youtube: Bool { feature("youtube") }
    var catalog: Bool { feature("catalog") }
    var featured: [String] { cfg.strs("featured").filter { $0.hasPrefix("tt") } }
    var blocked: Bool { cfg.strs("blocked").contains(where: { $0.uppercased() == Self.deviceId }) }

    /// Minimum iOS version from the panel, when this build is older.
    var needsUpdate: String? {
        guard let min = cfg.obj("minVersion")?.str("ios"), !min.isEmpty else { return nil }
        let cur = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        return cur.compare(min, options: .numeric) == .orderedAscending ? min : nil
    }

    private func time(_ s: String) -> Date? {
        guard !s.isEmpty else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Istanbul")
        f.dateFormat = s.count > 10 ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd"
        return f.date(from: s)
    }

    /// Next announcement to show (warnings repeat, others once).
    func nextAnnouncement() -> Announcement? {
        let now = Date()
        let seen = UserDefaults.standard.stringArray(forKey: "rc_seen") ?? []
        for a in cfg.arr("announcements") {
            let pf = a.strs("platforms")
            if !pf.isEmpty && !pf.contains("ios") { continue }
            if let u = time(a.str("until")), u < now { continue }
            if let f = time(a.str("from")), f > now { continue }
            let id = a.str("id").nonEmpty(a.str("title"))
            if a.str("level") != "warn" && seen.contains(id) { continue }
            UserDefaults.standard.set(Array((seen + [id]).suffix(100)), forKey: "rc_seen")
            return Announcement(id: id, title: a.str("title").nonEmpty("Duyuru"), text: a.str("text"), level: a.str("level"), url: a.str("url"))
        }
        return nil
    }
}
