import Foundation

/// One key moment of the match with its real-world time (ESPN "wallclock", Unix seconds).
struct GoalMoment: Identifiable, Hashable {
    let wall: Double
    let minute: String
    let label: String
    let goal: Bool
    let score: String
    let who: String
    var id: String { "\(wall)_\(minute)_\(label)" }
}

struct MatchVideo: Identifiable, Hashable { let title: String; let url: String; var id: String { url } }
struct MatchCommentLine: Identifiable, Hashable { let n: Int; let minute: String; let text: String; var id: Int { n } }
struct MatchStatLine: Identifiable, Hashable { let label: String; let home: String; let away: String; var id: String { label } }
struct StandingLine: Identifiable, Hashable { let rank: Int; let team: String; let played: String; let gd: String; let points: String; let mark: Bool; var id: String { "\(rank)\(team)" } }
struct LineupSide: Hashable { let home: Bool; let formation: String; let players: [String] }

struct MatchCenterInfo {
    var moments: [GoalMoment] = []
    var videos: [MatchVideo] = []
    var commentary: [MatchCommentLine] = []
    var stats: [MatchStatLine] = []
    var standings: [StandingLine] = []
    var standingsTitle = ""
    var lineups: [LineupSide] = []
    var state = ""
    var detail = ""
    var score = "0-0"
    var venue = ""
}

/// Gol anları + Maç merkezi: same rules as Android (GoalMoments.kt, Commentary.kt, MatchDetail.kt)
/// and the desktop livesports.js — keep them in sync.
@MainActor
enum MatchCenter {
    /// Seconds the jump point is moved (Ayarlar; negative = earlier).
    static var shift: Double { Double(UserDefaults.standard.integer(forKey: "goalShiftSec")) }
    /// A moment counts as seen once the playback is this far past its jump point (no spoilers).
    static let seenAfter: Double = 25

    static func jumpPoint(_ m: GoalMoment) -> Double { m.wall + shift }
    static func seen(_ m: GoalMoment, playbackWall: Double) -> Bool { playbackWall >= jumpPoint(m) + seenAfter }
    static func seenScore(_ list: [GoalMoment], playbackWall: Double) -> String {
        list.last { $0.goal && seen($0, playbackWall: playbackWall) }?.score ?? "0-0"
    }

    private static func minuteOf(_ s: String) -> Int {
        var total = 0, cur = ""
        for ch in s { if ch.isNumber { cur.append(ch) } else if !cur.isEmpty { total += Int(cur) ?? 0; cur = "" } }
        return total + (Int(cur) ?? 0)
    }

    static func load(_ m: LiveMatch) async -> MatchCenterInfo? {
        guard let o = await LiveSports.json("https://site.api.espn.com/apis/site/v2/sports/soccer/all/summary?event=\(m.id)") else { return nil }
        var r = MatchCenterInfo()
        let comp = ((o["header"] as? [String: Any])?["competitions"] as? [[String: Any]])?.first ?? [:]
        let competitors = comp["competitors"] as? [[String: Any]] ?? []
        func teamId(_ side: String) -> String {
            LiveSports.idString(((competitors.first { ($0["homeAway"] as? String) == side })?["team"] as? [String: Any])?["id"])
        }
        let homeId = teamId("home"), awayId = teamId("away")
        let sc = { (side: String) -> String in (competitors.first { ($0["homeAway"] as? String) == side })?["score"] as? String ?? "0" }
        r.score = "\(sc("home"))-\(sc("away"))"
        let status = comp["status"] as? [String: Any] ?? [:]
        let st = status["type"] as? [String: Any] ?? [:]
        r.state = st["state"] as? String ?? ""
        r.detail = r.state == "in" ? (status["displayClock"] as? String ?? "") : (st["shortDetail"] as? String ?? "")
        r.venue = ((o["gameInfo"] as? [String: Any])?["venue"] as? [String: Any])?["fullName"] as? String ?? ""

        // ---- key moments
        let raw = o["keyEvents"] as? [[String: Any]] ?? []
        func typeOf(_ e: [String: Any]) -> (String, String) {
            let t = e["type"] as? [String: Any] ?? [:]
            return ((t["type"] as? String ?? "").lowercased(), (t["text"] as? String ?? "").lowercased())
        }
        var kick = 0.0, second = 0.0
        for e in raw {
            let (ty, _) = typeOf(e)
            if ty == "kickoff" && kick == 0 { kick = LiveSports.isoTime(e["wallclock"] as? String ?? "") }
            if ty == "start-2nd-half" && second == 0 { second = LiveSports.isoTime(e["wallclock"] as? String ?? "") }
        }
        if kick == 0 { kick = LiveSports.isoTime(comp["date"] as? String ?? "") }
        var out: [GoalMoment] = []
        if kick > 0 { out.append(GoalMoment(wall: kick, minute: "0'", label: "Başlama vuruşu", goal: false, score: "", who: "")) }
        if second > 0 { out.append(GoalMoment(wall: second, minute: "46'", label: "İkinci yarı başlıyor", goal: false, score: "", who: "")) }
        var h = 0, a = 0
        for e in raw {
            if e["shootout"] as? Bool == true { continue }
            let (ty, tx) = typeOf(e)
            let minute = (e["clock"] as? [String: Any])?["displayValue"] as? String ?? ""
            let tid = LiveSports.idString((e["team"] as? [String: Any])?["id"])
            let isHome = tid.isEmpty || tid == homeId
            let who = (((e["participants"] as? [[String: Any]])?.first)?["athlete"] as? [String: Any])?["displayName"] as? String ?? (isHome ? m.home : m.away)
            let both = ty + tx
            var kind = ""
            if ty.contains("own") || tx.contains("own goal") { kind = "own" }
            else if both.contains("penalty") && (both.contains("miss") || both.contains("saved")) { kind = "pmiss" }
            else if (ty.hasPrefix("goal") || ty.hasPrefix("penalty")) && both.contains("penalty") && (ty.contains("scored") || ty.hasPrefix("goal") || e["scoringPlay"] as? Bool == true) { kind = "pen" }
            else if ty.hasPrefix("goal") || e["scoringPlay"] as? Bool == true { kind = "goal" }
            else if ty.contains("red") { kind = "red" }
            else if ty.contains("var") { kind = "var" }
            if kind.isEmpty { continue }
            var wall = LiveSports.isoTime(e["wallclock"] as? String ?? "")
            if wall == 0 && kick > 0 {
                let n = minuteOf(minute)
                let stoppage1 = minute.trimmingCharacters(in: .whitespaces).hasPrefix("45'+") || minute.trimmingCharacters(in: .whitespaces).hasPrefix("45' +")
                wall = n > 45 && !stoppage1 ? (second > 0 ? second : kick + 62 * 60) + Double(n - 46) * 60 + 30 : kick + Double(max(0, n - 1)) * 60 + 30
            }
            var score = "", label = ""
            switch kind {
            case "goal", "pen", "own":
                let forHome = kind == "own" ? !isHome : isHome
                if forHome { h += 1 } else { a += 1 }
                score = "\(h)-\(a)"
                label = (kind == "pen" ? "⚽ PENALTI GOLÜ  " : kind == "own" ? "⚽ KENDİ KALESİNE  " : "⚽ GOL  ") + score + "  " + who
            case "red": label = "🟥 Kırmızı kart  " + who
            case "pmiss": label = "✖ Kaçan penaltı  " + who
            default: label = "📺 VAR  " + String((e["text"] as? String ?? "").prefix(60))
            }
            out.append(GoalMoment(wall: wall, minute: minute, label: label, goal: !score.isEmpty, score: score, who: who))
        }
        r.moments = out.filter { $0.wall > 0 }.sorted { $0.wall < $1.wall }

        // ---- videos
        for v in (o["videos"] as? [[String: Any]] ?? []) {
            let src = (v["links"] as? [String: Any])?["source"] as? [String: Any] ?? [:]
            let url = ((src["HLS"] as? [String: Any])?["href"] as? String) ?? (src["href"] as? String) ?? ""
            if url.hasPrefix("http") { r.videos.append(MatchVideo(title: v["headline"] as? String ?? "Video", url: url)) }
        }
        r.videos = Array(r.videos.sorted { $0.title.lowercased().contains("highlight") && !$1.title.lowercased().contains("highlight") }.prefix(6))

        // ---- commentary (newest first)
        let comm = o["commentary"] as? [[String: Any]] ?? []
        for (i, c) in comm.enumerated().reversed() {
            guard let text = c["text"] as? String, !text.isEmpty else { continue }
            r.commentary.append(MatchCommentLine(n: i, minute: (c["time"] as? [String: Any])?["displayValue"] as? String ?? "", text: tr(text)))
        }

        // ---- statistics
        let order: [(String, String)] = [("possessionPct", "Topla oynama"), ("totalShots", "Şut"), ("shotsOnTarget", "İsabetli şut"), ("wonCorners", "Korner"),
            ("foulsCommitted", "Faul"), ("offsides", "Ofsayt"), ("yellowCards", "Sarı kart"), ("redCards", "Kırmızı kart"), ("saves", "Kurtarış"), ("totalPasses", "Pas")]
        let teams = (o["boxscore"] as? [String: Any])?["teams"] as? [[String: Any]] ?? []
        func stats(_ side: String) -> [String: String] {
            var mp: [String: String] = [:]
            for s in ((teams.first { ($0["homeAway"] as? String) == side })?["statistics"] as? [[String: Any]] ?? []) {
                if let n = s["name"] as? String { mp[n] = s["displayValue"] as? String ?? "" }
            }
            return mp
        }
        let hs = stats("home"), as_ = stats("away")
        for (k, label) in order {
            guard let x = hs[k], let y = as_[k], !x.isEmpty, !y.isEmpty else { continue }
            if k == "possessionPct" {
                r.stats.append(MatchStatLine(label: label, home: "\(Int(Double(x) ?? 0))%", away: "\(Int(Double(y) ?? 0))%"))
            } else { r.stats.append(MatchStatLine(label: label, home: x, away: y)) }
        }

        // ---- line-ups
        for ro in (o["rosters"] as? [[String: Any]] ?? []) {
            let players = (ro["roster"] as? [[String: Any]] ?? []).filter { $0["starter"] as? Bool == true }.map { p -> String in
                "\(p["jersey"] as? String ?? "")  \((p["athlete"] as? [String: Any])?["displayName"] as? String ?? "")"
            }
            if !players.isEmpty { r.lineups.append(LineupSide(home: (ro["homeAway"] as? String) == "home", formation: ro["formation"] as? String ?? "", players: players)) }
        }

        // ---- league table (the group holding either team)
        let sObj = o["standings"] as? [String: Any] ?? [:]
        let groups = sObj["groups"] as? [[String: Any]] ?? []
        r.standingsTitle = (sObj["header"] as? String ?? "").replacingOccurrences(of: "Standings", with: "")
            .replacingOccurrences(of: "English Premier League", with: "Premier Lig").trimmingCharacters(in: .whitespaces)
        for g in groups {
            let entries = (g["standings"] as? [String: Any])?["entries"] as? [[String: Any]] ?? []
            var rows: [StandingLine] = []
            for (i, e) in entries.enumerated() {
                var s: [String: String] = [:]
                for x in (e["stats"] as? [[String: Any]] ?? []) { if let n = x["name"] as? String { s[n] = x["displayValue"] as? String ?? "" } }
                let id = LiveSports.idString(e["id"])
                rows.append(StandingLine(rank: Int(s["rank"] ?? "") ?? i + 1, team: e["team"] as? String ?? "", played: s["gamesPlayed"] ?? "",
                                         gd: s["pointDifferential"] ?? "", points: s["points"] ?? "", mark: !id.isEmpty && (id == homeId || id == awayId)))
            }
            if rows.contains(where: { $0.mark }) || groups.count == 1 { r.standings = rows; break }
        }
        return r
    }

    // ---- Canlı anlatım: Opta templates -> Turkish ---------------------------------------------------

    private static let P = "(.+?)"
    private static func scoreTr(_ s: String) -> String {
        guard let m = match("^(.+?) (\\d+), (.+?) (\\d+)$", s.trimmingCharacters(in: .whitespaces)) else { return s }
        return "\(m[1]) \(m[2])-\(m[4]) \(m[3])"
    }
    private static func assistTr(_ r: String) -> String {
        guard let m = match("Assisted by (.+?)(?: with| following|\\.|$)", r), !m[1].isEmpty else { return "." }
        return ". Asist: \(m[1])."
    }
    private static func whereTr(_ s: String) -> String {
        let w = s.contains("defensive half") ? "kendi yarı sahasında " : s.contains("attacking half") ? "rakip yarı sahada " :
            s.contains("left wing") ? "sol kanatta " : s.contains("right wing") ? "sağ kanatta " : ""
        return w + "kazandı"
    }
    /// Groups of the first match of [pattern] in [s] (index 0 = whole match), nil when no match.
    private static func match(_ pattern: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }

    private static let rules: [(String, ([String]) -> String)] = [
        ("^Lineups are announced.*", { _ in "Kadrolar açıklandı, oyuncular ısınıyor." }),
        ("^First Half begins.*", { _ in "İlk yarı başladı." }),
        ("^First Half ends, (.+)\\.$", { m in "İlk yarı sona erdi: \(scoreTr(m[1]))." }),
        ("^Second Half begins ?(.*)\\.$", { _ in "İkinci yarı başladı." }),
        ("^Second Half ends, (.+)\\.$", { m in "Normal süre bitti: \(scoreTr(m[1]))." }),
        ("^Match ends, (.+)\\.$", { m in "Maç sona erdi: \(scoreTr(m[1]))." }),
        ("^Goal! (.+?\\d+, .+?\\d+)\\. \(P) \\((.+?)\\) (.*)", { m in "⚽ GOL! \(scoreTr(m[1])). \(m[2]) (\(m[3]))\(assistTr(m[4]))" }),
        ("^Own Goal by \(P), (.+?)\\. (.+?\\d+, .+?\\d+)\\.", { m in "⚽ Kendi kalesine gol: \(m[1]) (\(m[2])). \(scoreTr(m[3]))." }),
        ("^Penalty saved! \(P) \\((.+?)\\).*", { m in "🧤 Penaltı kurtarıldı! \(m[1]) (\(m[2]))" }),
        ("^Penalty missed! .*?\(P) \\((.+?)\\).*", { m in "✖ Penaltı kaçtı! \(m[1]) (\(m[2]))" }),
        ("^Penalty (.+?)\\. \(P) draws a foul.*", { m in "Penaltı! \(m[1]) lehine; faulü \(m[2]) kazandı." }),
        ("^Penalty conceded by \(P) \\((.+?)\\).*", { m in "Penaltı! \(m[1]) (\(m[2])) penaltıya sebep oldu." }),
        ("^Attempt saved\\. \(P) \\((.+?)\\) (.*)", { m in "Şut kurtarıldı: \(m[1]) (\(m[2]))\(assistTr(m[3]))" }),
        ("^Attempt missed\\. \(P) \\((.+?)\\) (.*)", { m in "Şut auta gitti: \(m[1]) (\(m[2]))\(assistTr(m[3]))" }),
        ("^Attempt blocked\\. \(P) \\((.+?)\\) (.*)", { m in "Şut engellendi: \(m[1]) (\(m[2]))\(assistTr(m[3]))" }),
        ("^\(P) \\((.+?)\\) hits the (?:bar|left post|right post|post).*", { m in "Direk! \(m[1]) (\(m[2]))" }),
        ("^Corner, (.+?)\\. Conceded by (.+?)\\.$", { m in "Korner: \(m[1]) (veren: \(m[2]))." }),
        ("^Foul by \(P) \\((.+?)\\)\\.$", { m in "Faul: \(m[1]) (\(m[2]))." }),
        ("^\(P) \\((.+?)\\) wins a free kick (.*)\\.$", { m in "Serbest vuruş: \(m[1]) (\(m[2])) \(whereTr(m[3]))." }),
        ("^Offside, (.+?)\\. \(P) is caught offside\\.$", { m in "Ofsayt: \(m[2]) (\(m[1]))." }),
        ("^\(P) \\((.+?)\\) is shown the yellow card.*", { m in "🟨 Sarı kart: \(m[1]) (\(m[2]))." }),
        ("^Second yellow card to \(P) \\((.+?)\\).*", { m in "🟥 İkinci sarıdan kırmızı: \(m[1]) (\(m[2]))." }),
        ("^\(P) \\((.+?)\\) is shown the red card.*", { m in "🟥 Kırmızı kart: \(m[1]) (\(m[2]))." }),
        ("^Substitution, (.+?)\\. \(P) replaces (.+?)(?: because of an injury)?\\.?$", { m in "🔁 Oyuncu değişikliği (\(m[1])): \(m[2]) girdi, \(m[3]) çıktı." }),
        ("^Delay in match because of an injury \(P) \\((.+?)\\)\\.$", { m in "Sakatlık nedeniyle oyun durdu: \(m[1]) (\(m[2]))." }),
        ("^Delay in match.*", { _ in "Oyun durdu." }),
        ("^Delay over\\..*", { _ in "Oyun yeniden başladı." }),
        ("^Fourth official has announced (\\d+) minutes? of added time\\.$", { m in "Uzatma: +\(m[1]) dakika." }),
        ("^VAR Decision: (.+)", { m in "📺 VAR kararı: " + m[1].replacingOccurrences(of: "No Penalty", with: "Penaltı yok")
            .replacingOccurrences(of: "Goal Disallowed", with: "Gol iptal").replacingOccurrences(of: "Goal confirmed", with: "Gol geçerli")
            .replacingOccurrences(of: "Penalty", with: "Penaltı").replacingOccurrences(of: "Red card", with: "Kırmızı kart").replacingOccurrences(of: "Offside", with: "Ofsayt") }),
        ("^Hand ball by \(P) \\((.+?)\\)\\.$", { m in "Elle oynama: \(m[1]) (\(m[2]))." }),
        ("^Dangerous play by \(P) \\((.+?)\\)\\.$", { m in "Tehlikeli oyun: \(m[1]) (\(m[2]))." }),
    ]

    static func tr(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for (p, f) in rules { if let m = match(p, t) { return f(m) } }
        return t
    }

    // ---- Favori takımlar -------------------------------------------------------------------------

    struct FavTeam: Codable, Hashable { let id: String; let name: String }

    static var favTeams: [FavTeam] {
        get { (try? JSONDecoder().decode([FavTeam].self, from: UserDefaults.standard.data(forKey: "favTeams") ?? Data())) ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "favTeams") }
    }
    static func isFav(_ id: String) -> Bool { !id.isEmpty && favTeams.contains { $0.id == id } }
    @discardableResult static func toggleFav(_ id: String, _ name: String) -> Bool {
        var l = favTeams
        if l.contains(where: { $0.id == id }) { l.removeAll { $0.id == id }; favTeams = l; return false }
        l.append(FavTeam(id: id, name: name)); favTeams = l; return true
    }
    static func involvesFav(_ m: LiveMatch) -> Bool { isFav(m.homeId) || isFav(m.awayId) }
}
