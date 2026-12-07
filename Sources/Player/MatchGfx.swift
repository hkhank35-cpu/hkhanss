import SwiftUI

/// 2.3 Canlı maç grafikleri (same design as Android player/MatchOverlay.kt and desktop matchgfx.js):
///  - logo scoreboard (top right): crests, short names, gold score box, minute; pulses on a goal;
///  - animated event cards (bottom left): goal, shot (shot map + real distance), yellow / red card,
///    substitution, VAR, missed penalty, half / full time;
///  - animated statistics panel (bottom right): every 15 minutes, at half / full time and on request.
/// A play is shown only once the picture has reached it (no spoilers when watching behind live).
@MainActor
final class MatchGfx: ObservableObject {
    static let gold = Color(hex: "E3B55B"), moon = Color(hex: "8EC5FF"), silver = Color(hex: "D8DEE9")
    static let yellow = Color(hex: "FFD21F"), red = Color(hex: "E5262B"), green = Color(hex: "6EE7A8"), navy = Color(hex: "071228")
    /// The play is on screen a little after its real time.
    static let lead: Double = 4
    private static let shown: Set<Play.Kind> = [.goal, .ownGoal, .penaltyGoal, .shotSaved, .shotMissed, .woodwork, .yellow, .secondYellow, .red, .sub, .varCheck, .penaltyMissed, .halfTime, .fullTime]
    static let statLabels = ["Topla oynama", "Şut", "İsabetli şut", "Korner", "Faul", "Sarı kart", "Kırmızı kart", "Kurtarış", "Ofsayt"]

    @Published private(set) var match: LiveMatch?
    @Published private(set) var info: MatchCenterInfo?
    @Published private(set) var shownScore = ""
    @Published private(set) var homeHex = "E3B55B"
    @Published private(set) var awayHex = "8EC5FF"
    @Published private(set) var visible = false
    @Published private(set) var controlsOpen = false
    @Published private(set) var card: Play?
    @Published private(set) var cardShown = Date()
    @Published private(set) var statsShown: Date?
    @Published private(set) var pulse = 0

    private var seen = Set<String>()
    private var primed = false
    private var pending: [Play] = []
    private var cardUntil = Date.distantPast
    private var statsUntil = Date.distantPast
    private var lastStatsSlot = -1
    private var cardTask: Task<Void, Never>?
    private var statsTask: Task<Void, Never>?

    var homeColor: Color { Color(hex: homeHex) }
    var awayColor: Color { Color(hex: awayHex) }

    /// The match tied to the channel changed (nil = none).
    func bind(_ m: LiveMatch?) {
        if m?.id == match?.id && m != nil { return }
        match = m; info = nil
        seen = []; primed = false; pending = []; lastStatsSlot = -1
        shownScore = m.map { "\($0.homeScore)-\($0.awayScore)" } ?? ""
        cardTask?.cancel(); statsTask?.cancel()
        card = nil; statsShown = nil
        homeHex = "E3B55B"; awayHex = "8EC5FF"
        if m == nil { visible = false }
    }

    /// New data from the feed (every poll).
    func update(_ m: LiveMatch, _ i: MatchCenterInfo) {
        if m.id != match?.id { bind(m) }
        match = m
        info = i
        (homeHex, awayHex) = Self.teamColors(i.homeColor, i.awayColor)
        let fresh = i.plays.filter { !seen.contains($0.id) }
        fresh.forEach { seen.insert($0.id) }
        // Plays from before the link are history, not news.
        if primed { pending += fresh.filter { Self.shown.contains($0.kind) } }
        primed = true
        // A backlog after a pause / reconnect: keep goals, red cards and the latest few.
        if pending.count > 6 {
            var keep = pending.filter { $0.isGoal || $0.kind == .red || $0.kind == .secondYellow } + pending.suffix(3)
            var ks = Set<String>()
            keep = keep.filter { ks.insert($0.id).inserted }.sorted { $0.seq < $1.seq }
            pending = keep
        }
        if !pending.contains(where: { $0.isGoal }) { setScore("\(m.homeScore)-\(m.awayScore)", pulse: !shownScore.isEmpty) }
    }

    /// Every second from the player. playbackWall = real time of the picture on screen (Unix seconds).
    func tick(enabled: Bool, playbackWall: Double, controlsOpen: Bool) {
        let show = enabled && match != nil
        if visible != show { visible = show }
        if self.controlsOpen != controlsOpen { self.controlsOpen = controlsOpen }
        guard show, let m = match else { return }
        if controlsOpen { return }
        let now = Date()
        if now >= cardUntil, let idx = pending.firstIndex(where: { $0.wall <= 0 || playbackWall >= $0.wall + Self.lead }) {
            let p = pending.remove(at: idx)
            showPlay(p)
            return
        }
        // Statistics every 15 minutes of play (not over a card).
        let slot = Self.minuteOf(m.clock) / 15
        if lastStatsSlot < 0 { lastStatsSlot = slot }
        if slot > lastStatsSlot && now >= cardUntil && now >= statsUntil {
            lastStatsSlot = slot
            showStats()
        }
    }

    private func setScore(_ s: String, pulse p: Bool) {
        if s.isEmpty || s == shownScore { return }
        shownScore = s
        if p { pulse += 1 }
    }

    private func showPlay(_ p: Play) {
        let hold: Double
        switch p.kind {
        case .goal, .ownGoal, .penaltyGoal: hold = 9
        case .shotSaved, .shotMissed, .shotBlocked, .woodwork, .penaltyMissed, .varCheck: hold = 7
        case .yellow, .secondYellow, .red: hold = 6.5
        default: hold = 6
        }
        cardTask?.cancel()
        withAnimation(.easeOut(duration: 0.45)) { card = p; cardShown = Date() }
        cardUntil = Date().addingTimeInterval(hold + 0.9)
        let sc = p.score.isEmpty ? match.map { "\($0.homeScore)-\($0.awayScore)" } ?? "" : p.score
        cardTask = Task { [weak self] in
            if p.isGoal {
                try? await Task.sleep(nanoseconds: 900_000_000)
                guard let self, !Task.isCancelled else { return }
                self.setScore(sc, pulse: true)
                try? await Task.sleep(nanoseconds: UInt64((hold - 0.9) * 1_000_000_000))
            } else {
                try? await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000))
            }
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.38)) { self.card = nil }
            if p.kind == .halfTime || p.kind == .fullTime {
                try? await Task.sleep(nanoseconds: 600_000_000)
                if !Task.isCancelled { self.showStats() }
            }
        }
    }

    var statList: [MatchStatLine] {
        (info?.stats ?? []).filter { Self.statLabels.contains($0.label) }
            .sorted { (Self.statLabels.firstIndex(of: $0.label) ?? 0) < (Self.statLabels.firstIndex(of: $1.label) ?? 0) }
            .prefix(7).map { $0 }
    }

    /// The animated statistics panel (also from the player's "İstatistik" button).
    @discardableResult
    func showStats() -> Bool {
        guard match != nil, !statList.isEmpty else { return false }
        statsTask?.cancel()
        withAnimation(.easeOut(duration: 0.45)) { statsShown = Date() }
        statsUntil = Date().addingTimeInterval(12)
        statsTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 11_000_000_000)
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.38)) { self.statsShown = nil }
        }
        return true
    }

    static func minuteOf(_ s: String) -> Int {
        var total = 0, cur = ""
        for ch in s { if ch.isNumber { cur.append(ch) } else if !cur.isEmpty { total += Int(cur) ?? 0; cur = "" } }
        return total + (Int(cur) ?? 0)
    }

    // ---- colours -------------------------------------------------------------------------------

    nonisolated static func rgb(_ hex: String) -> (Double, Double, Double)? {
        let h = hex.replacingOccurrences(of: "#", with: "")
        guard h.count == 6, let n = Int(h, radix: 16) else { return nil }
        return (Double((n >> 16) & 255), Double((n >> 8) & 255), Double(n & 255))
    }
    static func lum(_ c: (Double, Double, Double)) -> Double { (0.2126 * c.0 + 0.7152 * c.1 + 0.0722 * c.2) / 255 }
    static func blendHex(_ a: String, _ b: String, _ f: Double) -> String {
        guard let x = rgb(a), let y = rgb(b) else { return a }
        func ch(_ p: Double, _ q: Double) -> Int { Int((p * (1 - f) + q * f).rounded()) }
        return String(format: "%02X%02X%02X", ch(x.0, y.0), ch(x.1, y.1), ch(x.2, y.2))
    }
    static func lighten(_ hex: String) -> String { (rgb(hex).map(lum) ?? 1) < 0.35 ? blendHex(hex, "FFFFFF", 0.45) : hex }
    /// Usable team colours: visible on dark navy and not the same for both sides.
    static func teamColors(_ h: String, _ a: String) -> (String, String) {
        var x = rgb(h) != nil ? h.replacingOccurrences(of: "#", with: "") : "E3B55B"
        var y = rgb(a) != nil ? a.replacingOccurrences(of: "#", with: "") : "8EC5FF"
        if lum(rgb(x)!) < 0.12 { x = "D8DEE9" }
        if lum(rgb(y)!) < 0.12 { y = "D8DEE9" }
        let p = rgb(x)!, q = rgb(y)!
        if abs(p.0 - q.0) + abs(p.1 - q.1) + abs(p.2 - q.2) < 90 { y = x.uppercased() == "8EC5FF" ? "E3B55B" : "8EC5FF" }
        return (x, y)
    }
}

extension Color {
    init(hex: String) {
        let c = MatchGfx.rgb(hex) ?? (227, 181, 91)
        self.init(red: c.0 / 255, green: c.1 / 255, blue: c.2 / 255)
    }
}

// MARK: - Overlay view

struct MatchGfxView: View {
    @ObservedObject var gfx: MatchGfx
    let compact: Bool
    @Environment(\.hk) private var hk

    var body: some View {
        if gfx.visible, let m = gfx.match {
            ZStack {
                VStack { HStack { Spacer(); ScoreBoard(gfx: gfx, m: m, compact: compact) }; Spacer() }
                    .padding(.top, gfx.controlsOpen ? 64 : 12).padding(.trailing, 14)
                    .animation(.easeInOut(duration: 0.25), value: gfx.controlsOpen)
                VStack {
                    Spacer()
                    HStack(alignment: .bottom) {
                        if let p = gfx.card {
                            EventCard(gfx: gfx, p: p, m: m)
                                .frame(width: compact ? 300 : 360)
                                .id(p.id)
                                .transition(.move(edge: .leading).combined(with: .opacity))
                        }
                        Spacer(minLength: 12)
                        if let at = gfx.statsShown, !(compact && gfx.card != nil) {
                            StatsPanel(gfx: gfx, m: m, start: at)
                                .frame(width: compact ? 290 : 360)
                                .id(at)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, gfx.controlsOpen ? 120 : 24)
                .opacity(gfx.controlsOpen ? 0 : 1)
            }
            .allowsHitTesting(false)
        }
    }
}

private struct Logo: View {
    let url: String
    let size: CGFloat
    var body: some View {
        AsyncImage(url: URL(string: url)) { img in img.resizable().scaledToFit() } placeholder: { Color.clear }
            .frame(width: size, height: size)
    }
}

private struct ScoreBoard: View {
    @ObservedObject var gfx: MatchGfx
    let m: LiveMatch
    let compact: Bool
    @State private var flash = false
    @State private var pop = false
    @State private var dot = false

    private func abbr(_ a: String?, _ name: String) -> String {
        let s = (a?.isEmpty == false ? a! : String(name.prefix(3)))
        return s.uppercased(with: Locale(identifier: "tr_TR"))
    }

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2).fill(gfx.homeColor).frame(width: 4, height: 24)
                Logo(url: m.homeLogo, size: compact ? 22 : 26)
                Text(abbr(gfx.info?.homeAbbr, m.home)).font(.custom("Cinzel-Bold", size: compact ? 14 : 16)).foregroundColor(.white).shadow(color: .black.opacity(0.7), radius: 2)
                Text(gfx.shownScore.replacingOccurrences(of: "-", with: " – "))
                    .font(.system(size: compact ? 17 : 19, weight: .heavy)).foregroundColor(Color(hex: "0A0F1E"))
                    .padding(.horizontal, 9).padding(.vertical, 2).frame(minWidth: 58)
                    .background(RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: [Color(hex: "F6D88C"), MatchGfx.gold, Color(hex: "B98A33")], startPoint: .top, endPoint: .bottom)))
                    .scaleEffect(pop ? 1.45 : 1)
                Text(abbr(gfx.info?.awayAbbr, m.away)).font(.custom("Cinzel-Bold", size: compact ? 14 : 16)).foregroundColor(.white).shadow(color: .black.opacity(0.7), radius: 2)
                Logo(url: m.awayLogo, size: compact ? 22 : 26)
                RoundedRectangle(cornerRadius: 2).fill(gfx.awayColor).frame(width: 4, height: 24)
            }
            HStack(spacing: 5) {
                Circle().fill(Color(hex: "FF3B30")).frame(width: 6, height: 6).opacity(dot ? 0.25 : 1)
                Text([m.clock.isEmpty ? "CANLI" : m.clock, m.league].filter { !$0.isEmpty }.joined(separator: "  ·  "))
                    .font(.system(size: 10, weight: .bold)).tracking(0.6).foregroundColor(MatchGfx.silver).lineLimit(1)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 12).fill(MatchGfx.navy.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(flash ? Color(hex: "FFE08A") : MatchGfx.gold.opacity(0.5), lineWidth: flash ? 2.5 : 1))
        .shadow(color: flash ? Color(hex: "FFE08A").opacity(0.6) : .black.opacity(0.4), radius: flash ? 14 : 8)
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dot = true } }
        .onChange(of: gfx.pulse) { _ in
            withAnimation(.easeOut(duration: 0.26)) { pop = true; flash = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { withAnimation(.spring(response: 0.45, dampingFraction: 0.45)) { pop = false } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { withAnimation(.easeInOut(duration: 0.3)) { flash = false } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) { withAnimation(.easeInOut(duration: 0.3)) { flash = true } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation(.easeInOut(duration: 0.3)) { flash = false } }
        }
    }
}

/// Children come in one after another.
private struct Stagger: ViewModifier {
    let index: Int
    @State private var on = false
    func body(content: Content) -> some View {
        content.opacity(on ? 1 : 0).offset(y: on ? 0 : 10)
            .onAppear { withAnimation(.easeOut(duration: 0.38).delay(0.22 + Double(index) * 0.11)) { on = true } }
    }
}
private extension View { func stagger(_ i: Int) -> some View { modifier(Stagger(index: i)) } }

private struct EventCard: View {
    @ObservedObject var gfx: MatchGfx
    let p: Play
    let m: LiveMatch

    private var teamHex: String { p.home ? gfx.homeHex : gfx.awayHex }
    private var team: String { p.home ? m.home : m.away }
    private var logo: String { p.home ? m.homeLogo : m.awayLogo }
    private var shotTitle: String {
        switch p.kind {
        case .shotSaved: return "ŞUT · KURTARIŞ"
        case .shotMissed: return "ŞUT · AUT"
        case .shotBlocked: return "ŞUT · BLOK"
        case .woodwork: return "DİREK!"
        default: return "PENALTI"
        }
    }
    private var shotColor: Color {
        switch p.kind {
        case .shotSaved: return MatchGfx.moon
        case .shotMissed, .shotBlocked: return MatchGfx.silver
        case .woodwork: return Color(hex: "FFD54F")
        default: return Color(hex: "FF6B6B")
        }
    }
    private var goalDetails: String {
        [p.other.isEmpty || p.kind == .ownGoal ? "" : "Asist: \(p.other)", p.body, p.distance > 0 ? "\(p.distance) m" : ""].filter { !$0.isEmpty }.joined(separator: "  ·  ")
    }
    private var shotFacts: String {
        [p.distance > 0 ? "📏 \(p.distance) m" : "", p.body, p.from].filter { !$0.isEmpty }.joined(separator: "  ·  ")
    }
    private var goalScore: String {
        let sc = p.score.isEmpty ? "\(m.homeScore)-\(m.awayScore)" : p.score
        return "\(m.home)  \(sc.replacingOccurrences(of: "-", with: " – "))  \(m.away)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) { content }
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
            .background(RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [
                Color(hex: MatchGfx.blendHex(teamHex, "071228", 0.55)).opacity(0.94), MatchGfx.navy.opacity(0.94), Color(hex: "040A18").opacity(0.94)],
                startPoint: .leading, endPoint: .trailing)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.isGoal ? MatchGfx.gold : Color.white.opacity(0.4), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: 14, y: 6)
    }

    private func pill(_ s: String, _ c: Color, dark: Bool = true) -> some View {
        Text(s).font(.system(size: 12, weight: .heavy)).foregroundColor(dark ? Color(hex: "0A0F1E") : .white)
            .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(c))
    }
    private func header(_ icon: AnyView, _ title: String, _ color: Color) -> some View {
        HStack(spacing: 8) {
            icon
            Text(title).font(.system(size: 13, weight: .heavy)).tracking(1.5).foregroundColor(color).lineLimit(1)
            Spacer()
            if !p.minute.isEmpty { pill(p.minute, color) }
        }.padding(.bottom, 2)
    }
    private func icon(_ s: String, _ c: Color) -> AnyView { AnyView(Text(s).font(.system(size: 14, weight: .heavy)).foregroundColor(c)) }
    private func line(_ s: String, _ size: CGFloat = 13, _ c: Color = MatchGfx.silver, bold: Bool = false) -> some View {
        Text(s).font(.system(size: size, weight: bold ? .heavy : .regular)).foregroundColor(c).lineLimit(2)
    }
    private func who(_ name: String, big: Bool = false) -> some View {
        HStack(spacing: 9) {
            Logo(url: logo, size: big ? 30 : 24)
            Text(name).font(.system(size: big ? 20 : 18, weight: .bold)).foregroundColor(.white).lineLimit(1)
            Spacer()
            if big { pill(p.minute.isEmpty ? "⚽" : p.minute, MatchGfx.gold) }
        }
    }

    @ViewBuilder private var content: some View {
        switch p.kind {
        case .goal, .ownGoal, .penaltyGoal:
            ZStack {
                RaysView(color: MatchGfx.gold)
                GoalWord(text: p.kind == .ownGoal ? "KENDİ KALESİNE" : p.kind == .penaltyGoal ? "PENALTI GOLÜ" : "GOOOL!", big: p.kind == .goal)
            }.frame(height: 74).stagger(0)
            who(p.player.isEmpty ? team : p.player, big: true).stagger(1)
            if !goalDetails.isEmpty { line(goalDetails).stagger(2) }
            if p.x >= 0 && p.y >= 0 { ShotMap(p: p, color: MatchGfx.gold).frame(height: 100).padding(.top, 6).stagger(3) }
            line(goalScore, 16, Color(hex: "FFE08A"), bold: true)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center).stagger(4)
        case .shotSaved, .shotMissed, .shotBlocked, .woodwork, .penaltyMissed:
            header(icon("⚽", .white), shotTitle, shotColor).stagger(0)
            who(p.player.isEmpty ? team : p.player).stagger(1)
            if !shotFacts.isEmpty { line(shotFacts).stagger(2) }
            if p.x >= 0 && p.y >= 0 { ShotMap(p: p, color: Color(hex: MatchGfx.lighten(teamHex))).frame(height: 100).padding(.top, 6).stagger(3) }
            if !p.result.isEmpty { line(p.result + (p.other.isEmpty ? "" : "  ·  pas: \(p.other)"), 14, shotColor, bold: true).stagger(4) }
        case .yellow, .secondYellow, .red:
            CardRow(p: p, team: team, logo: logo).stagger(0)
        case .sub:
            header(logo.isEmpty ? icon("⇄", MatchGfx.green) : AnyView(Logo(url: logo, size: 22)), "OYUNCU DEĞİŞİKLİĞİ", MatchGfx.green).stagger(0)
            HStack { Text("▲").font(.system(size: 18, weight: .heavy)).foregroundColor(MatchGfx.green).frame(width: 24, alignment: .leading)
                Text(p.player).font(.system(size: 17, weight: .bold)).foregroundColor(.white).lineLimit(1) }.stagger(1)
            HStack { Text("▼").font(.system(size: 18, weight: .heavy)).foregroundColor(Color(hex: "FF6B6B")).frame(width: 24, alignment: .leading)
                Text(p.other).font(.system(size: 17, weight: .bold)).foregroundColor(.white).lineLimit(1) }.stagger(2)
            line([team, p.note].filter { !$0.isEmpty }.joined(separator: "  ·  ")).stagger(3)
        case .varCheck:
            header(icon("VAR", MatchGfx.moon), "VAR İNCELEMESİ", MatchGfx.moon).stagger(0)
            line(p.note.isEmpty ? team : p.note, 15, .white, bold: true).stagger(1)
        default:
            header(icon("⏱", .white), p.kind == .halfTime ? "İLK YARI SONUCU" : "MAÇ SONUCU", MatchGfx.gold).stagger(0)
            line("\(m.home)  \((p.score.isEmpty ? gfx.shownScore : p.score).replacingOccurrences(of: "-", with: " – "))  \(m.away)", 18, .white, bold: true).stagger(1)
        }
    }
}

private struct GoalWord: View {
    let text: String
    let big: Bool
    @State private var on = false
    var body: some View {
        Text(text).font(.custom("Cinzel-Black", size: big ? 38 : 26)).tracking(2).foregroundColor(Color(hex: "FFE08A"))
            .shadow(color: MatchGfx.gold, radius: 10).lineLimit(1).minimumScaleFactor(0.6)
            .scaleEffect(on ? 1 : 0.2).opacity(on ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.55, dampingFraction: 0.45).delay(0.3)) { on = true } }
    }
}

private struct CardRow: View {
    let p: Play
    let team: String
    let logo: String
    @State private var flip = false
    var body: some View {
        let red = p.kind != .yellow
        HStack(spacing: 14) {
            ZStack {
                if p.kind == .secondYellow {
                    chip(MatchGfx.yellow).rotationEffect(.degrees(-14)).offset(x: -6)
                }
                chip(red ? MatchGfx.red : MatchGfx.yellow)
                    .rotation3DEffect(.degrees(flip ? 0 : 90), axis: (x: 0, y: 1, z: 0))
                    .rotationEffect(.degrees(flip ? 8 : -20))
            }.frame(width: 46, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.kind == .yellow ? "SARI KART" : p.kind == .secondYellow ? "İKİNCİ SARIDAN KIRMIZI" : "KIRMIZI KART")
                    .font(.system(size: 13, weight: .heavy)).tracking(1.3).foregroundColor(red ? Color(hex: "FF6B6B") : Color(hex: "FFD54F")).lineLimit(1)
                Text(p.player.isEmpty ? team : p.player).font(.system(size: 19, weight: .bold)).foregroundColor(.white).lineLimit(1)
                Text([team, p.note].filter { !$0.isEmpty }.joined(separator: "  ·  ")).font(.system(size: 13)).foregroundColor(MatchGfx.silver).lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                Text(p.minute).font(.system(size: 12, weight: .heavy)).foregroundColor(red ? .white : Color(hex: "0A0F1E"))
                    .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(red ? MatchGfx.red : MatchGfx.yellow))
                Logo(url: logo, size: 26)
            }
        }
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.55).delay(0.35)) { flip = true } }
    }
    private func chip(_ c: Color) -> some View {
        RoundedRectangle(cornerRadius: 4).fill(LinearGradient(colors: [c.opacity(0.75), c], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.35)))
            .frame(width: 34, height: 48).shadow(color: .black.opacity(0.5), radius: 5, y: 3)
    }
}

/// Rotating golden rays behind "GOOOL!".
private struct RaysView: View {
    let color: Color
    @State private var start = Date()
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            Canvas { g, size in
                let cx = size.width / 2, cy = size.height / 2, rad = size.width * 0.6
                let ang = t / 9 * 0.12 * 9 * 2 * .pi, glow = min(1, t / 0.6)
                let shading = GraphicsContext.Shading.radialGradient(Gradient(colors: [color.opacity(0.56 * glow), color.opacity(0)]),
                                                                     center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: rad)
                for i in 0..<14 {
                    let a0 = ang + Double(i) * 2 * .pi / 14, a1 = a0 + 9 * .pi / 180
                    var path = Path()
                    path.move(to: CGPoint(x: cx, y: cy))
                    path.addLine(to: CGPoint(x: cx + rad * cos(a0), y: cy + rad * sin(a0)))
                    path.addLine(to: CGPoint(x: cx + rad * cos(a1), y: cy + rad * sin(a1)))
                    path.closeSubpath()
                    g.fill(path, with: shading)
                }
            }
        }
    }
}

/// Shot map: the attacking half (goal on the right), the ball flying from where the shot was taken
/// to where it ended (saved at the line, wide of the post, blocked on the way, in the net).
private struct ShotMap: View {
    let p: Play
    let color: Color
    @State private var start = Date()
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            Canvas { g, size in draw(&g, size, t) }
        }
    }
    private func draw(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = Double(size.width), h = Double(size.height)
        let raw = max(0, min(1, (t - 0.7) / 1.3)), prog = 1 - pow(1 - raw, 2.8)
        let pulse = t.truncatingRemainder(dividingBy: 1.1) / 1.1
        let gl: Double = w - 14
        func vx(_ x: Double) -> Double { (x - 50) / 50 * gl }
        func vy(_ y: Double) -> Double { y / 100 * h }
        g.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8),
               with: .linearGradient(Gradient(colors: [Color(hex: "14532D"), Color(hex: "0B3B20")]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        for k in stride(from: 0, to: 10, by: 2) { g.fill(Path(CGRect(x: Double(k) * gl / 10, y: 0, width: gl / 10, height: h)), with: .color(.white.opacity(0.08))) }
        let lineC = GraphicsContext.Shading.color(.white.opacity(0.6))
        var l = Path(); l.move(to: CGPoint(x: 1, y: 0)); l.addLine(to: CGPoint(x: 1, y: h)); l.move(to: CGPoint(x: gl, y: 0)); l.addLine(to: CGPoint(x: gl, y: h))
        g.stroke(l, with: lineC, lineWidth: 1.3)
        func box(_ len: Double, _ half: Double) {
            let x0 = vx(100 - len / 105 * 100), y0 = vy(50 - half / 68 * 100), y1 = vy(50 + half / 68 * 100)
            g.stroke(Path(CGRect(x: x0, y: y0, width: gl - x0, height: y1 - y0)), with: lineC, lineWidth: 1.3)
        }
        box(16.5, 20.16); box(5.5, 9.16)
        g.fill(Path(ellipseIn: CGRect(x: vx(100 - 11 / 105 * 100) - 1.8, y: vy(50) - 1.8, width: 3.6, height: 3.6)), with: lineC)
        let gTop = vy(50 - 3.66 / 68 * 100), gBot = vy(50 + 3.66 / 68 * 100), gMid = (gTop + gBot) / 2
        g.fill(Path(CGRect(x: gl, y: gTop, width: w - 4 - gl, height: gBot - gTop)), with: .color(.white.opacity(0.33)))
        var gp = Path(); gp.move(to: CGPoint(x: gl, y: gTop)); gp.addLine(to: CGPoint(x: w - 4, y: gTop)); gp.addLine(to: CGPoint(x: w - 4, y: gBot)); gp.addLine(to: CGPoint(x: gl, y: gBot))
        g.stroke(gp, with: .color(.white), lineWidth: 2)
        let x0 = vx(max(50, min(100, p.x))), y0 = vy(max(0, min(100, p.y)))
        let endY: Double = p.kind == .shotMissed && p.result.contains("sağdan") ? gBot + 10 : p.kind == .shotMissed && p.result.contains("soldan") ? gTop - 10
            : p.goalY >= 0 ? gTop + (gBot - gTop) * p.goalY / 100 : gMid
        var x1: Double = p.isGoal ? w - 6 : gl
        var y1: Double = endY
        if p.kind == .shotBlocked { x1 = x0 + (gl - x0) * 0.35; y1 = y0 + (endY - y0) * 0.35 }
        var dash = Path(); dash.move(to: CGPoint(x: x0, y: y0)); dash.addLine(to: CGPoint(x: gl, y: gMid))
        g.stroke(dash, with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        let r1 = 5 + 9 * pulse
        g.fill(Path(ellipseIn: CGRect(x: x0 - r1, y: y0 - r1, width: r1 * 2, height: r1 * 2)), with: .color(color.opacity(0.5 * (1 - pulse))))
        g.fill(Path(ellipseIn: CGRect(x: x0 - 5, y: y0 - 5, width: 10, height: 10)), with: .color(color))
        let bx = x0 + (x1 - x0) * prog, by = y0 + (y1 - y0) * prog
        var trail = Path(); trail.move(to: CGPoint(x: x0, y: y0)); trail.addLine(to: CGPoint(x: bx, y: by))
        g.stroke(trail, with: .linearGradient(Gradient(colors: [color.opacity(0.06), color]), startPoint: CGPoint(x: x0, y: y0), endPoint: CGPoint(x: bx + 0.1, y: by + 0.1)),
                 style: StrokeStyle(lineWidth: 3, lineCap: .round))
        g.fill(Path(ellipseIn: CGRect(x: bx - 4.2, y: by - 4.2, width: 8.4, height: 8.4)), with: .color(.white))
        g.fill(Path(ellipseIn: CGRect(x: bx - 1.6, y: by - 1.6, width: 3.2, height: 3.2)), with: .color(Color(hex: "111111")))
        if prog >= 0.99 {
            let mc = p.isGoal ? Color(hex: "FFE08A") : p.kind == .shotSaved ? MatchGfx.moon : p.kind == .woodwork ? Color(hex: "FFD54F") : Color(hex: "FF6B6B")
            let r2 = 6 + 12 * pulse
            g.fill(Path(ellipseIn: CGRect(x: bx - r2, y: by - r2, width: r2 * 2, height: r2 * 2)), with: .color(mc.opacity(0.7 * (1 - pulse))))
        }
        if p.distance > 0 {
            let top = min(y0, gMid)
            g.draw(Text("\(p.distance) m").font(.system(size: 11, weight: .bold)).foregroundColor(.white),
                   at: CGPoint(x: (x0 + gl) / 2, y: top - 10 + (top < 18 ? 30 : 0)))
        }
    }
}

private struct StatsPanel: View {
    @ObservedObject var gfx: MatchGfx
    let m: LiveMatch
    let start: Date

    var body: some View {
        let list = gfx.statList
        TimelineView(.animation(minimumInterval: 1.0 / 40, paused: Date().timeIntervalSince(start) > 2.5)) { tl in
            let t = tl.date.timeIntervalSince(start)
            VStack(spacing: 4) {
                HStack {
                    Logo(url: m.homeLogo, size: 24)
                    Text("İSTATİSTİK  ·  \(m.clock.isEmpty ? gfx.shownScore : m.clock)").font(.system(size: 12, weight: .heavy)).tracking(1.4)
                        .foregroundColor(Color(hex: "FFE08A")).frame(maxWidth: .infinity)
                    Logo(url: m.awayLogo, size: 24)
                }.padding(.bottom, 4)
                ForEach(Array(list.enumerated()), id: \.element.id) { k, s in
                    row(s, f: 1 - pow(1 - max(0, min(1, (t - 0.3 - Double(k) * 0.12) / 0.95)), 2))
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 14).fill(MatchGfx.navy.opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(MatchGfx.gold.opacity(0.5)))
        .shadow(color: .black.opacity(0.5), radius: 14, y: 6)
    }

    private func row(_ s: MatchStatLine, f: Double) -> some View {
        let pct = s.home.hasSuffix("%")
        let hn = Double(s.home.replacingOccurrences(of: "%", with: "")), an = Double(s.away.replacingOccurrences(of: "%", with: ""))
        let share = (hn ?? 0) + (an ?? 0) > 0 ? (hn ?? 0) / ((hn ?? 0) + (an ?? 0)) : 0.5
        func fmt(_ v: Double?, _ raw: String) -> String { v.map { "\(Int(($0 * f).rounded()))" + (pct ? "%" : "") } ?? raw }
        return VStack(spacing: 3) {
            HStack {
                Text(fmt(hn, s.home)).font(.system(size: 14, weight: .heavy)).foregroundColor(.white).frame(width: 50, alignment: .leading)
                Text(s.label.uppercased(with: Locale(identifier: "tr_TR"))).font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundColor(MatchGfx.silver).frame(maxWidth: .infinity)
                Text(fmt(an, s.away)).font(.system(size: 14, weight: .heavy)).foregroundColor(.white).frame(width: 50, alignment: .trailing)
            }
            GeometryReader { geo in
                let w = geo.size.width, mid = w * share
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.2))
                    Rectangle().fill(gfx.homeColor).frame(width: mid * f).offset(x: mid - mid * f)
                    Rectangle().fill(gfx.awayColor).frame(width: (w - mid) * f).offset(x: mid)
                    Rectangle().fill(Color(hex: "040A18")).frame(width: 3).offset(x: mid - 1.5)
                }
                .clipShape(Capsule())
            }.frame(height: 6)
        }
        .padding(.vertical, 2)
    }
}
