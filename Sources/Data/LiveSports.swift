import Foundation

/// One football match being played right now (ESPN's public scoreboard, every league it follows).
struct LiveMatch: Identifiable, Hashable {
    let id: String
    let league: String
    let slug: String
    let home: String
    let away: String
    let homeFull: String
    let awayFull: String
    let homeLogo: String
    let awayLogo: String
    let homeScore: String
    let awayScore: String
    let clock: String
    var homeId: String = ""
    var awayId: String = ""
    /// Kick-off, Unix seconds (0 = unknown).
    var time: Double = 0
}

struct LiveMatchItem: Identifiable, Hashable {
    let match: LiveMatch
    /// The channel showing it, when the programme guide says so.
    let channel: Channel?
    var id: String { match.id }
}

struct SportChannel: Identifiable, Hashable {
    let channel: Channel
    let caption: String
    var id: String { channel.url }
}

/// "Şu an canlı maçlar" (Giriş): every live football match, all leagues (Süper Lig first), plus the
/// channels showing sport right now according to the Xtream guide — this also catches what ESPN
/// does not have (1. Lig, 2. Lig, 3. Lig, Türkiye Kupası, basketbol...). Port of the desktop
/// livesports.js / Android LiveSports.kt.
@MainActor
enum LiveSports {
    struct Result { var matches: [LiveMatchItem] = []; var channels: [SportChannel] = [] }

    private static let trNames: [String: String] = [
        "tur.1": "Süper Lig", "uefa.champions": "Şampiyonlar Ligi", "uefa.europa": "Avrupa Ligi", "uefa.europa.conf": "Konferans Ligi",
        "eng.1": "Premier Lig", "esp.1": "La Liga", "ita.1": "Serie A", "ger.1": "Bundesliga", "fra.1": "Ligue 1", "ned.1": "Eredivisie",
        "por.1": "Portekiz Ligi", "ksa.1": "Suudi Pro Lig", "usa.1": "MLS", "eng.2": "Championship", "ger.2": "2. Bundesliga",
        "ita.2": "Serie B", "esp.2": "La Liga 2", "fra.2": "Ligue 2", "sco.1": "İskoçya Premiership", "bel.1": "Belçika Ligi",
        "eng.fa": "FA Cup", "eng.league_cup": "Lig Kupası", "esp.copa_del_rey": "Kral Kupası", "ita.coppa_italia": "İtalya Kupası",
        "ger.dfb_pokal": "Almanya Kupası", "fra.coupe_de_france": "Fransa Kupası", "fifa.world": "Dünya Kupası",
        "uefa.nations": "Uluslar Ligi", "uefa.euro": "Avrupa Şampiyonası", "fifa.worldq.uefa": "Dünya Kupası Elemeleri",
        "uefa.euroq": "EURO Elemeleri", "fifa.friendly": "Hazırlık Maçı", "club.friendly": "Hazırlık Maçı",
        "conmebol.libertadores": "Copa Libertadores", "uefa.super_cup": "UEFA Süper Kupa", "fifa.cwc": "Kulüpler Dünya Kupası",
    ]
    /// v1.9: only the important leagues (same list as Android Sports.POPULAR).
    private static let popular: Set<String> = [
        "tur.1", "tur.cup", "tur.super_cup", "uefa.champions", "uefa.europa", "uefa.europa.conf", "uefa.super_cup",
        "eng.1", "esp.1", "ita.1", "ger.1", "fra.1", "ned.1", "por.1", "ksa.1", "eng.fa", "eng.league_cup", "esp.copa_del_rey",
        "ita.coppa_italia", "ger.dfb_pokal", "fra.coupe_de_france", "fifa.world", "fifa.worldq.uefa", "uefa.euro", "uefa.euroq",
        "uefa.nations", "fifa.cwc", "conmebol.libertadores",
    ]
    private static let priority = ["tur.", "uefa.champions", "uefa.europa", "uefa.europa.conf", "fifa.", "uefa.", "eng.1", "esp.1", "ita.1", "ger.1", "fra.1"]
    private static let broadcasters: [String: [String]] = [
        "tur.1": ["bein sports 1", "bein sports 2", "bein sports 3", "bein sports 4", "bein sports", "bein"],
        "uefa.champions": ["trt 1", "tabii spor", "tabii", "trt spor", "exxen"],
        "uefa.europa": ["tabii spor", "trt spor", "tabii", "exxen", "trt 1"],
        "uefa.europa.conf": ["tabii spor", "trt spor", "tabii", "exxen"],
        "eng.1": ["bein sports", "bein", "s sport"], "esp.1": ["s sport", "bein sports", "bein"],
        "ita.1": ["s sport", "bein sports", "tivibu spor"], "ger.1": ["s sport", "tivibu spor", "bein sports"],
        "fra.1": ["bein sports", "bein", "s sport"],
    ]
    private static let big = ["bein sports", "s sport", "tabii spor", "trt spor", "exxen", "tivibu spor", "a spor", "eurosport", "smart spor", "ht spor", "tod"]
    private static let stopWords: Set<String> = ["fc", "sk", "as", "ac", "cf", "afc", "fk", "jk", "spor", "kulubu", "club", "de", "united", "city",
                                                 "the", "real", "sporting", "athletic", "istanbul", "belediye", "belediyespor"]

    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static let sportWords = re("\\b(mac|maci|derbi|futbol|basketbol|voleybol|hentbol|tenis|super lig|1\\. lig|sampiyonlar ligi|avrupa ligi|konferans ligi|premier lig|la liga|serie a|bundesliga|ligue 1|euroleague|eurocup|nba|uefa|fifa|formula ?1|f1|motogp|grand prix|ufc|boks|gures|kupa|cup|league|match|vs|canli)\\b")
    private static let teamsSep = re("\\S\\s+(-|–|vs\\.?|v)\\s+\\S")
    private static let notSport = re("\\b(ozet|ozeti|highlights|tekrar|magazin|haber|program|analiz|studyo|yorum|belgesel|dizi|film)\\b")
    private static let sportChannel = re("\\b(spor|sport|sports|eurosport|nba)\\b|sporx|sportstv")
    private static let noise = re("\\b(fhd|uhd|hd|sd|4k|hevc|h265|raw|backup|yedek|mobil|ticari|tr|tur|turk)\\b|[|:\\[\\]()]")
    private static let xtream = re("^(https?://[^/]+)/(?:live/)?([^/]+)/([^/]+)/(\\d+)(?:\\.[A-Za-z0-9]+)?(?:\\?.*)?$")

    private static func has(_ r: NSRegularExpression, _ s: String) -> Bool {
        r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    static func fold(_ s: String) -> String {
        var t = s.lowercased(with: Locale(identifier: "tr_TR"))
        for (a, b) in [("ş", "s"), ("ğ", "g"), ("ü", "u"), ("ö", "o"), ("ç", "c"), ("ı", "i")] { t = t.replacingOccurrences(of: a, with: b) }
        return t
    }

    private static func tokens(_ name: String) -> [String] {
        let w = fold(name).components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 3 && !stopWords.contains($0) }
        return w.isEmpty ? [fold(name).trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty } : w
    }

    static func isSport(_ c: Channel) -> Bool { has(sportChannel, fold(c.name)) }
    private static func bigRank(_ c: Channel) -> Int { let n = fold(c.name); return big.firstIndex { n.contains($0) } ?? big.count }
    private static func baseName(_ c: Channel) -> String {
        let n = fold(c.name)
        return noise.stringByReplacingMatches(in: n, range: NSRange(n.startIndex..., in: n), withTemplate: " ")
            .split(separator: " ").joined(separator: " ")
    }

    // ---- ESPN ----------------------------------------------------------------------------------

    private static var leagueNames: [String: (slug: String, name: String)] = [:]
    private static var leagueNamesAt = Date.distantPast
    private static var cache: (at: Date, result: Result)?

    static func json(_ url: String) async -> [String: Any]? {
        guard let d = try? await Net.get(url) else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }

    private static func leagues() async -> [String: (slug: String, name: String)] {
        if !leagueNames.isEmpty && Date().timeIntervalSince(leagueNamesAt) < 86_400 { return leagueNames }
        guard let o = await json("https://site.api.espn.com/apis/site/v2/leagues/dropdown?sport=soccer&limit=1000"),
              let arr = o["leagues"] as? [[String: Any]] else { return leagueNames }
        var m: [String: (slug: String, name: String)] = [:]
        for l in arr {
            let slug = l["slug"] as? String ?? ""
            let id = (l["id"] as? String) ?? "\(l["id"] ?? "")"
            m[id] = (slug, trNames[slug] ?? (l["name"] as? String ?? slug))
        }
        if !m.isEmpty { leagueNames = m; leagueNamesAt = Date() }
        return leagueNames
    }

    private static func ymd(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"; f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: d)
    }

    private static var liveCache: (at: Date, list: [LiveMatch])?

    /// 2.3: 8 s cache (was 45 s) so goals show up fast; force = skip it.
    static func liveMatches(force: Bool = false) async -> [LiveMatch] {
        if !force, let c = liveCache, Date().timeIntervalSince(c.at) < 8 { return c.list }
        let list = await liveMatchesFetch()
        liveCache = (Date(), list)
        return list
    }

    private static func liveMatchesFetch() async -> [LiveMatch] {
        let names = await leagues()
        var out: [LiveMatch] = []
        var seen = Set<String>()
        // Yesterday too: late kick-offs in the Americas are still "yesterday" in ESPN's calendar.
        for day in [ymd(Date().addingTimeInterval(-86_400)), ymd(Date())] {
            guard let o = await json("https://site.api.espn.com/apis/site/v2/sports/soccer/all/scoreboard?dates=\(day)&limit=1000&_=\(Int(Date().timeIntervalSince1970 / 5))"),
                  let events = o["events"] as? [[String: Any]] else { continue }
            for e in events {
                guard let comp = (e["competitions"] as? [[String: Any]])?.first else { continue }
                let st = (comp["status"] as? [String: Any]) ?? (e["status"] as? [String: Any]) ?? [:]
                let type = st["type"] as? [String: Any] ?? [:]
                guard (type["state"] as? String) == "in" else { continue }
                let teams = comp["competitors"] as? [[String: Any]] ?? []
                guard let home = teams.first(where: { ($0["homeAway"] as? String) == "home" }),
                      let away = teams.first(where: { ($0["homeAway"] as? String) == "away" }) else { continue }
                let id = e["id"] as? String ?? ""
                if id.isEmpty || seen.contains(id) { continue }
                seen.insert(id)
                let uid = e["uid"] as? String ?? ""
                let lid = uid.components(separatedBy: "l:").dropFirst().first?.components(separatedBy: "~").first ?? ""
                let lg = names[lid] ?? ("all", "Futbol")
                if !popular.contains(lg.slug) { continue }
                func team(_ x: [String: Any]) -> [String: Any] { x["team"] as? [String: Any] ?? [:] }
                func short(_ x: [String: Any]) -> String { (team(x)["shortDisplayName"] as? String) ?? (team(x)["displayName"] as? String) ?? "" }
                func full(_ x: [String: Any]) -> String { [team(x)["displayName"], team(x)["name"], team(x)["location"]].compactMap { $0 as? String }.joined(separator: " ") }
                out.append(LiveMatch(
                    id: id, league: lg.name, slug: lg.slug, home: short(home), away: short(away),
                    homeFull: full(home), awayFull: full(away),
                    homeLogo: team(home)["logo"] as? String ?? "", awayLogo: team(away)["logo"] as? String ?? "",
                    homeScore: home["score"] as? String ?? "0", awayScore: away["score"] as? String ?? "0",
                    clock: (st["displayClock"] as? String) ?? (type["shortDetail"] as? String) ?? "",
                    homeId: idString(team(home)["id"]), awayId: idString(team(away)["id"]),
                    time: isoTime(e["date"] as? String ?? "")))
            }
        }
        func rank(_ m: LiveMatch) -> Int { priority.firstIndex { m.slug.hasPrefix($0) } ?? priority.count }
        return out.sorted { rank($0) != rank($1) ? rank($0) < rank($1) : $0.league < $1.league }
    }

    // ---- Xtream short EPG ------------------------------------------------------------------------

    struct Prog { let title: String; let start: Double; let end: Double }

    static func idString(_ v: Any?) -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    /// "2026-12-05T12:46:34Z" / "2026-12-05T12:30Z" -> Unix seconds (0 when missing).
    static func isoTime(_ s: String) -> Double {
        if s.isEmpty { return 0 }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        for p in ["yyyy-MM-dd'T'HH:mm:ss'Z'", "yyyy-MM-dd'T'HH:mm'Z'", "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"] {
            f.dateFormat = p
            if let d = f.date(from: s) { return d.timeIntervalSince1970 }
        }
        return 0
    }

    static func nowShowing(_ c: Channel, playlists: [Playlist]) async -> Prog? {
        let u = c.url
        guard let m = xtream.firstMatch(in: u, range: NSRange(u.startIndex..., in: u)), m.numberOfRanges >= 5,
              let r1 = Range(m.range(at: 1), in: u), let r2 = Range(m.range(at: 2), in: u),
              let r3 = Range(m.range(at: 3), in: u), let r4 = Range(m.range(at: 4), in: u) else { return nil }
        var base = String(u[r1]), user = String(u[r2]), pass = String(u[r3])
        let sid = String(u[r4])
        if let p = playlists.first(where: { $0.id == c.sourceId && $0.type == .xtream }) {
            base = XtreamClient.normalize(p.server); user = p.user; pass = p.pass
        }
        let enc: (String) -> String = { $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0 }
        guard let o = await json("\(base)/player_api.php?username=\(enc(user))&password=\(enc(pass))&action=get_short_epg&stream_id=\(sid)&limit=4"),
              let list = o["epg_listings"] as? [[String: Any]] else { return nil }
        let now = Date().timeIntervalSince1970
        func b64(_ s: String) -> String {
            guard let d = Data(base64Encoded: s), let t = String(data: d, encoding: .utf8) else { return s }
            return t.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func num(_ v: Any?) -> Double { (v as? Double) ?? Double(v as? String ?? "") ?? Double(v as? Int ?? 0) }
        for e in list {
            let s = num(e["start_timestamp"]), en = num(e["stop_timestamp"])
            if s <= now && en > now { return Prog(title: b64(e["title"] as? String ?? ""), start: s, end: en) }
        }
        return nil
    }

    // ---- Both together ------------------------------------------------------------------------

    static func find(live: [Channel], favorites: [Channel], playlists: [Playlist]) async -> Result {
        if let c = cache, Date().timeIntervalSince(c.at) < 60 { return c.result }
        var seenBase = Set<String>()
        let favUrls = Set(favorites.map(\.url))
        let cands = (live.filter(isSport).sorted { bigRank($0) < bigRank($1) } + live.filter { favUrls.contains($0.url) && !isSport($0) })
            .filter { seenBase.insert(baseName($0)).inserted }
            .prefix(40)
        async let matchesTask = liveMatches()
        var progs: [String: Prog] = [:]
        await withTaskGroup(of: (String, Prog?).self) { g in
            for c in cands { g.addTask { (c.url, await nowShowing(c, playlists: playlists)) } }
            for await (url, p) in g { if let p { progs[url] = p } }
        }
        let matches = await matchesTask
        var byMatch: [String: Channel] = [:]
        var channels: [SportChannel] = []
        for c in cands {
            guard let p = progs[c.url] else { continue }
            let t = fold(p.title)
            if has(notSport, t) { continue }
            func hit(_ name: String, _ full: String) -> Bool { (tokens(name) + tokens(full)).contains { t.contains($0) } }
            let teams = has(teamsSep, t), sporty = has(sportWords, t)
            let m = matches.first { hit($0.home, $0.homeFull) && hit($0.away, $0.awayFull) }
                ?? (teams ? matches.first { hit($0.home, $0.homeFull) || hit($0.away, $0.awayFull) } : nil)
            if let m, byMatch[m.id] == nil { byMatch[m.id] = c }
            guard m != nil || (isSport(c) && (teams || sporty)) || (teams && sporty) else { continue }
            if channels.count < 20 {
                let cap = m.map { "● \($0.home) \($0.homeScore)-\($0.awayScore) \($0.away)  \($0.clock)" } ?? "● \(p.title)"
                channels.append(SportChannel(channel: c, caption: cap))
            }
        }
        let result = Result(matches: matches.map { LiveMatchItem(match: $0, channel: byMatch[$0.id]) }, channels: channels)
        cache = (Date(), result)
        return result
    }

    /// Gol anları: the live match on channel [c], from its guide (or the one the user picked).
    static func matchOn(_ c: Channel, playlists: [Playlist], pinned: String?) async -> (match: LiveMatch?, all: [LiveMatch]) {
        let all = await liveMatches()
        if let pinned { return (pinned.isEmpty ? nil : all.first { $0.id == pinned }, all) }
        guard let p = await nowShowing(c, playlists: playlists) else { return (nil, all) }
        let t = fold(p.title)
        if has(notSport, t) { return (nil, all) }
        func hit(_ name: String, _ full: String) -> Bool { (tokens(name) + tokens(full)).contains { t.contains($0) } }
        let m = all.first { hit($0.home, $0.homeFull) && hit($0.away, $0.awayFull) }
            ?? (has(teamsSep, t) ? all.first { hit($0.home, $0.homeFull) || hit($0.away, $0.awayFull) } : nil)
        return (m, all)
    }

    /// The channel showing [m]: the guide first, otherwise the league's usual broadcaster.
    static func channelFor(_ m: LiveMatch, live: [Channel], favorites: [Channel], playlists: [Playlist]) async -> Channel? {
        let r = await find(live: live, favorites: favorites, playlists: playlists)
        if let c = r.matches.first(where: { $0.match.id == m.id })?.channel { return c }
        return guesses(m, live: live).first
    }

    static func sporty(_ c: Channel) -> Bool {
        fold(c.name).range(of: "spor|sport|bein|tabii|exxen|tivibu|trt ?1|tv ?8|\\batv\\b|\\ba2\\b", options: .regularExpression) != nil
    }

    /// Channels that probably show [m]: the league's usual broadcasters first, then every sports channel.
    static func guesses(_ m: LiveMatch, live: [Channel]) -> [Channel] {
        let names = broadcasters[m.slug] ?? []
        func score(_ c: Channel) -> Int { let n = fold(c.name); return names.firstIndex { n.contains($0) } ?? 100 }
        return Array(live.filter(isSport).sorted { score($0) != score($1) ? score($0) < score($1) : $0.name.count < $1.name.count }.prefix(30))
    }
}
