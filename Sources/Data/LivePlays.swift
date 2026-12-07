import Foundation

/// 2.3 Canlı maç grafikleri: ESPN summary "commentary[].play" (Opta) as typed plays for the animated
/// on-screen cards. Same rules as Android data/LivePlays.kt and desktop src/liveplays.js — keep the
/// three in sync. Shots carry fieldPositionX/Y (0-100, X towards the attacked goal) and goalPositionY,
/// so the card can draw the shot and give its real distance. Shot speed is not in any free feed,
/// so it is never shown.
struct Play: Identifiable, Hashable {
    enum Kind: String { case goal, ownGoal, penaltyGoal, shotSaved, shotMissed, shotBlocked, woodwork, yellow, secondYellow, red, sub, varCheck, penaltyMissed, corner, offside, halfTime, fullTime }
    let seq: Int
    let kind: Kind
    /// True = the play belongs to the home side (for goals: the side that gets the goal).
    let home: Bool
    let minute: String
    /// Real time of the play, Unix seconds (0 = unknown).
    let wall: Double
    let player: String
    /// Assist (goals, shots) or the player going off (substitutions).
    let other: String
    var score = ""
    var body = ""
    var from = ""
    var result = ""
    var note = ""
    var x: Double = -1
    var y: Double = -1
    var goalY: Double = -1
    var distance = 0

    var id: String { "\(seq)/\(kind.rawValue)/\(minute)" }
    var isGoal: Bool { kind == .goal || kind == .ownGoal || kind == .penaltyGoal }
    var isShot: Bool { kind == .shotSaved || kind == .shotMissed || kind == .shotBlocked || kind == .woodwork }
}

@MainActor
enum LivePlays {
    private static let length = 105.0, width = 68.0

    /// Groups of the first match of [pattern] in [s] (index 0 = whole match), nil when no match.
    private static func rx(_ pattern: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }
    private static func fold(_ s: String) -> String { s.lowercased().trimmingCharacters(in: .whitespaces) }

    static func parse(_ o: [String: Any]) -> [Play] {
        let arr = o["commentary"] as? [[String: Any]] ?? []
        let comps = ((o["header"] as? [String: Any])?["competitions"] as? [[String: Any]])?.first?["competitors"] as? [[String: Any]] ?? []
        var homeName = "", awayName = ""
        for c in comps {
            let n = (c["team"] as? [String: Any])?["displayName"] as? String ?? ""
            if (c["homeAway"] as? String) == "home" { homeName = n } else { awayName = n }
        }
        var out: [Play] = []
        for (i, c) in arr.enumerated() {
            let p = c["play"] as? [String: Any]
            let text = (c["text"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (p?["text"] as? String ?? "")
            if text.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let type = ((p?["type"] as? [String: Any])?["type"] as? String ?? "").lowercased()
            let minute = (c["time"] as? [String: Any])?["displayValue"] as? String ?? ""
            let wall = LiveSports.isoTime(p?["wallclock"] as? String ?? "")
            let seq = (c["sequence"] as? NSNumber)?.intValue ?? Int(c["sequence"] as? String ?? "") ?? i
            let teamName = (p?["team"] as? [String: Any])?["displayName"] as? String ?? ""
            if let play = one(text, type, minute, wall, seq, teamName, homeName, awayName, p) { out.append(play) }
        }
        return out.sorted { $0.seq < $1.seq }
    }

    /// Score after the newest goal / half-time / full-time line: (home, away).
    static func lastScore(_ plays: [Play]) -> (String, String)? {
        guard let s = plays.last(where: { !$0.score.isEmpty })?.score else { return nil }
        let p = s.split(separator: "-").map(String.init)
        return p.count == 2 ? (p[0], p[1]) : nil
    }

    private static func isHome(_ team: String, _ home: String, _ away: String) -> Bool {
        let t = fold(team)
        if t.isEmpty { return true }
        if t == fold(away) { return false }
        if t == fold(home) { return true }
        let a = fold(away), h = fold(home)
        if !a.isEmpty && (a.hasPrefix(t) || t.hasPrefix(a)) { return false }
        if !h.isEmpty && (h.hasPrefix(t) || t.hasPrefix(h)) { return true }
        return true
    }

    /// "Chelsea 1, Liverpool 0." -> "1-0" in home-away order.
    static func scoreOf(_ text: String, _ home: String, _ away: String) -> String {
        guard let m = rx("(.+?) (\\d+), (.+?) (\\d+)\\.", text) else { return "" }
        var first = m[1].components(separatedBy: ". ").last ?? m[1]
        if let r = first.range(of: "Goal! ") { first = String(first[r.upperBound...]) }
        return fold(first) == fold(away) || (!fold(away).isEmpty && fold(m[3]) == fold(home)) ? "\(m[4])-\(m[2])" : "\(m[2])-\(m[4])"
    }

    static func body(_ t: String) -> String {
        if t.contains("right footed") { return "Sağ ayak" }
        if t.contains("left footed") { return "Sol ayak" }
        if t.contains("header") { return "Kafa vuruşu" }
        return ""
    }

    static func from(_ t: String) -> String {
        guard let m = rx(" from (.+?)(?: is | misses| to the | hits |\\.|$)", t) else { return "" }
        let s = m[1].lowercased()
        if s.contains("very close range") { return "Çok yakından" }
        if s.contains("six yard box") { return "Altıpastan" }
        if s.contains("outside the box") { return "Ceza sahası dışından" }
        if s.contains("more than 35 yards") || s.contains("more than 40 yards") { return "Çok uzaktan" }
        if s.contains("long range") { return "Uzaktan" }
        if s.contains("difficult angle") { return "Dar açıdan" }
        if s.contains("the box") { return "Ceza sahası içinden" }
        if s.contains("penalty") { return "Penaltı noktasından" }
        if s.contains("free kick") { return "Serbest vuruştan" }
        return ""
    }

    private static func corner(_ t: String) -> String {
        let l = t.lowercased()
        let v = l.contains("bottom") ? "alt" : (l.contains("top") || l.contains("high")) ? "üst" : ""
        let h = l.contains("left") ? "sol" : l.contains("right") ? "sağ" : (l.contains("centre") || l.contains("center")) ? "orta" : ""
        if h.isEmpty && v.isEmpty { return "" }
        if h == "orta" || h.isEmpty { return v.isEmpty ? "kalenin ortası" : "orta \(v)" }
        return v.isEmpty ? "\(h) köşe" : "\(h) \(v) köşe"
    }
    private static func join(_ a: String...) -> String { a.filter { !$0.isEmpty }.joined(separator: " · ") }

    static func result(_ kind: Play.Kind, _ t: String) -> String {
        let l = t.lowercased()
        switch kind {
        case .goal, .penaltyGoal, .ownGoal: return join("Gol", rx(" to the (.+?) of the goal", l).map { corner($0[1]) } ?? "")
        case .shotSaved: return join("Kaleci kurtardı", rx("saved in the (.+?)(?: by |\\.|$)", l).map { corner($0[1]) } ?? "")
        case .shotMissed:
            let base = l.contains("high and wide") ? "üstten ve yandan auta" : l.contains("too high") ? "üstten auta"
                : l.contains("misses to the right") ? "sağdan auta" : l.contains("misses to the left") ? "soldan auta" : "auta gitti"
            let s = l.contains("close") ? "Az farkla \(base)" : base
            return s.prefix(1).uppercased(with: Locale(identifier: "tr_TR")) + s.dropFirst()
        case .shotBlocked: return "Savunma bloke etti"
        case .woodwork: return l.contains("bar") ? "Üst direkten döndü" : "Direkten döndü"
        case .penaltyMissed: return l.contains("saved") ? "Penaltı kurtarıldı" : "Penaltı kaçtı"
        default: return ""
        }
    }

    private static func cardReason(_ t: String) -> String {
        let l = t.lowercased()
        if l.contains("bad foul") { return "Sert faul" }
        if l.contains("hand ball") || l.contains("handball") { return "Elle oynama" }
        if l.contains("dangerous play") { return "Tehlikeli oyun" }
        if l.contains("time wasting") { return "Zaman geçirme" }
        if l.contains("excessive celebration") { return "Aşırı sevinç" }
        if l.contains("simulation") { return "Rol yapma" }
        if l.contains("unsporting") { return "Sportmenliğe aykırı" }
        if l.contains("argument") || l.contains("dissent") { return "İtiraz" }
        if l.contains("violent") { return "Şiddet" }
        if l.contains("foul") { return "Faul" }
        return ""
    }

    /// Straight-line distance from the shot position to the centre of the goal, metres.
    static func distance(_ x: Double, _ y: Double) -> Int {
        if x < 0 || y < 0 { return 0 }
        let dx = (100 - x) / 100 * length, dy = (y - 50) / 100 * width
        return max(1, Int((dx * dx + dy * dy).squareRoot().rounded()))
    }

    private static func one(_ t: String, _ type: String, _ minute: String, _ wall: Double, _ seq: Int, _ teamName: String,
                            _ homeName: String, _ awayName: String, _ p: [String: Any]?) -> Play? {
        func num(_ k: String) -> Double { (p?[k] as? NSNumber)?.doubleValue ?? -1 }
        let x = num("fieldPositionX"), y = num("fieldPositionY"), gy = num("goalPositionY")
        let nt = rx("^(?:Attempt \\w+\\. |Goal! .+?\\d+, .+?\\d+\\. |Penalty saved! |Penalty missed! (?:Bad penalty by |Still )?)?(.+?) \\((.+?)\\)", t)
        let name = nt?[1].trimmingCharacters(in: .whitespaces) ?? ""
        let teamTxt = nt?[2].trimmingCharacters(in: .whitespaces) ?? ""
        let home = isHome(teamTxt.isEmpty ? teamName : teamTxt, homeName, awayName)
        let assist = rx("Assisted by (.+?)(?: with| following|\\.|$)", t)?[1] ?? ""
        func plain(_ k: Play.Kind, _ side: Bool, _ player: String, _ other: String = "", note: String = "", score: String = "") -> Play {
            var pl = Play(seq: seq, kind: k, home: side, minute: minute, wall: wall, player: player, other: other)
            pl.note = note; pl.score = score
            return pl
        }
        func shot(_ k: Play.Kind, _ scorer: String? = nil, _ side: Bool? = nil, _ score: String = "") -> Play {
            var pl = Play(seq: seq, kind: k, home: side ?? home, minute: minute, wall: wall, player: scorer ?? name, other: assist)
            pl.score = score; pl.body = body(t); pl.from = from(t); pl.result = result(k, t)
            pl.x = x; pl.y = y; pl.goalY = gy; pl.distance = distance(x, y)
            return pl
        }
        if t.hasPrefix("Own Goal by ") {
            let m = rx("^Own Goal by (.+?), (.+?)\\. ", t)
            return shot(.ownGoal, m?[1] ?? "", !isHome(m?[2] ?? "", homeName, awayName), scoreOf(t, homeName, awayName))
        }
        if t.hasPrefix("Goal!") { return shot(type.contains("penalty") || t.lowercased().contains("penalty") ? .penaltyGoal : .goal, name, home, scoreOf(t, homeName, awayName)) }
        if t.hasPrefix("Attempt saved") { return shot(.shotSaved) }
        if t.hasPrefix("Attempt missed") { return shot(.shotMissed) }
        if t.hasPrefix("Attempt blocked") { return shot(.shotBlocked) }
        if rx(" hits the (bar|left post|right post|post)", t) != nil { return shot(.woodwork) }
        if t.hasPrefix("Penalty saved!") || t.hasPrefix("Penalty missed!") { return shot(.penaltyMissed) }
        if t.hasPrefix("Second yellow card to ") {
            let m = rx("^Second yellow card to (.+?) \\((.+?)\\)", t)
            return plain(.secondYellow, isHome(m?[2] ?? teamName, homeName, awayName), m?[1] ?? "", note: cardReason(t))
        }
        if t.contains(" is shown the yellow card") { return plain(.yellow, home, name, note: cardReason(t)) }
        if t.contains(" is shown the red card") { return plain(.red, home, name, note: cardReason(t)) }
        if t.hasPrefix("Substitution, ") {
            guard let m = rx("^Substitution, (.+?)\\. (.+?) replaces (.+?)(?: because of an injury)?\\.?$", t) else { return nil }
            return plain(.sub, isHome(m[1], homeName, awayName), m[2], m[3], note: t.contains("injury") ? "Sakatlık" : "")
        }
        if t.hasPrefix("VAR Decision") {
            var n = MatchCenter.tr(t)
            if n.hasPrefix("📺 ") { n = String(n.dropFirst(2)) }
            return plain(.varCheck, isHome(teamName, homeName, awayName), "", note: n)
        }
        if t.hasPrefix("Corner, ") { return plain(.corner, isHome(rx("^Corner, (.+?)\\.", t)?[1] ?? teamName, homeName, awayName), "") }
        if t.hasPrefix("Offside, ") {
            let m = rx("^Offside, (.+?)\\. (.+?) is caught offside", t)
            return plain(.offside, isHome(m?[1] ?? teamName, homeName, awayName), m?[2] ?? "")
        }
        let after: String = { if let r = t.range(of: ", ") { return String(t[r.upperBound...]) + "." }; return t }()
        if t.hasPrefix("First Half ends") { return plain(.halfTime, true, "", score: scoreOf(after, homeName, awayName)) }
        if t.hasPrefix("Match ends") { return plain(.fullTime, true, "", score: scoreOf(after, homeName, awayName)) }
        return nil
    }
}
