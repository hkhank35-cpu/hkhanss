import SwiftUI

/// Follows the match on the channel being watched: the match centre data, the on-screen graphics
/// (MatchGfx), the other live matches (top-left score ticker, "⏭ Geç") and favourite-team kick-offs.
/// 2.3: "Gol anları" removed; the linked match's summary is polled every 10 s, the scoreboard of
/// every live match every 20 s (was 30 s / 45 s cache), so goals show up much sooner.
@MainActor
final class MatchWatch: ObservableObject {
    @Published var match: LiveMatch?
    @Published var info: MatchCenterInfo?
    @Published var others: [LiveMatch] = []
    @Published var all: [LiveMatch] = []
    /// Another match had a goal: offered as "⏭ Geç" until [switchUntil].
    @Published var switchTo: LiveMatch?
    @Published var switchUntil = Date.distantPast
    @Published var ticker: LiveMatch?
    /// True while [ticker] shows a goal in another match (gold, 12 s).
    @Published var tickerGoal = false

    let gfx = MatchGfx()

    /// A message for the player's banner.
    var onBanner: ((String) -> Void)?
    /// Asked to open the channel showing a match (favourite kick-off or "Geç").
    var onSwitch: ((LiveMatch, _ quiet: Bool) -> Void)?

    private var task: Task<Void, Never>?
    private var url = ""
    private var pinned: [String: String] = [:]
    private var scores: [String: String] = [:]
    private var tickerIdx = 0
    private var tickerAt = Date.distantPast
    private var goalMatch: LiveMatch?
    private var goalUntil = Date.distantPast
    private static var favDone = Set<String>()

    /// Score of the linked match ("1-0").
    var score: String { match.map { "\($0.homeScore)-\($0.awayScore)" } ?? "0-0" }

    /// 2026-12-09: maç skorbordu, skor bandı, maç geçişleri ve bildirimleri kaldırıldı (kullanıcı isteği): nothing polls.
    func start(_ c: Channel, playlists: [Playlist]) {
        task?.cancel(); task = nil
        match = nil; info = nil; gfx.bind(nil); url = c.url
    }

    func stop() { task?.cancel(); task = nil; gfx.bind(nil) }

    func pin(_ m: LiveMatch?, channel c: Channel, playlists: [Playlist]) {
        pinned[c.url] = m?.id ?? ""
        match = nil; info = nil
        start(c, playlists: playlists)
    }

    var linked: Bool { match != nil }

    /// The next [start] for [url] links that match directly.
    func pinOnly(_ id: String, url: String) { pinned[url] = id }

    private func otherGoals(_ list: [LiveMatch]) {
        let first = scores.isEmpty
        for m in list {
            let s = "\(m.homeScore)-\(m.awayScore)"
            let before = scores.updateValue(s, forKey: m.id)
            if first || before == nil || before == s || m.id == match?.id { continue }
            if UserDefaults.standard.object(forKey: "otherGoals") as? Bool == false { continue }
            switchTo = m
            switchUntil = Date().addingTimeInterval(75)
            // Shown in the small top-left ticker (gold) instead of a banner over the picture.
            goalMatch = m
            goalUntil = Date().addingTimeInterval(12)
            tickerAt = .distantPast
        }
    }

    /// Favori takım modu: a favourite's match has just kicked off: open it (once per match).
    @discardableResult
    private func favouriteKickOff(_ list: [LiveMatch]) -> Bool {
        if UserDefaults.standard.object(forKey: "favAutoSwitch") as? Bool == false { return false }
        let now = Date().timeIntervalSince1970
        guard let m = list.first(where: { $0.id != match?.id && !Self.favDone.contains($0.id) && MatchCenter.involvesFav($0) && $0.time > 0 && now - $0.time > -300 && now - $0.time < 900 }) else { return false }
        Self.favDone.insert(m.id)
        onSwitch?(m, true)
        return true
    }

    /// Called every second by the player: on-screen graphics and the rotating top-left ticker.
    func tick(playbackWall: Double, controlsOpen: Bool) {
        let on = UserDefaults.standard.object(forKey: "matchGfx") as? Bool != false
        gfx.tick(enabled: on, playbackWall: playbackWall, controlsOpen: controlsOpen)
        if switchTo != nil && Date() > switchUntil { switchTo = nil }
        if others.isEmpty || UserDefaults.standard.object(forKey: "scoreTicker") as? Bool == false { if ticker != nil { ticker = nil }; return }
        if let g = goalMatch, Date() < goalUntil {
            if ticker != g || !tickerGoal { ticker = g; tickerGoal = true }
            return
        }
        if tickerGoal { tickerGoal = false; goalMatch = nil; tickerAt = .distantPast }
        if ticker == nil || Date().timeIntervalSince(tickerAt) >= 6 {
            tickerAt = Date()
            ticker = others[tickerIdx % others.count]
            tickerIdx += 1
        }
    }
}
