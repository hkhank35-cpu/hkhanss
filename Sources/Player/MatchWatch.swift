import SwiftUI

/// Follows the match on the channel being watched: key moments (Gol anları), the match centre data,
/// the other live matches (köşe skor bandı, "⏭ Geç") and favourite-team kick-offs.
@MainActor
final class MatchWatch: ObservableObject {
    @Published var match: LiveMatch?
    @Published var info: MatchCenterInfo?
    @Published var others: [LiveMatch] = []
    @Published var all: [LiveMatch] = []
    /// Another match had a goal: offered as "⏭ Geç" until [switchUntil].
    @Published var switchTo: LiveMatch?
    @Published var switchUntil = Date.distantPast
    @Published var reveal = false
    @Published var ticker: LiveMatch?

    /// A message for the player's banner.
    var onBanner: ((String) -> Void)?
    /// Asked to open the channel showing a match (favourite kick-off or "Geç").
    var onSwitch: ((LiveMatch, _ quiet: Bool) -> Void)?

    private var task: Task<Void, Never>?
    private var url = ""
    private var pinned: [String: String] = [:]
    private var bannered = Set<String>()
    private var scores: [String: String] = [:]
    private var tickerIdx = 0
    private var tickerAt = Date.distantPast
    private static var favDone = Set<String>()

    func start(_ c: Channel, playlists: [Playlist]) {
        task?.cancel()
        match = nil; info = nil; reveal = false; bannered = []
        url = c.url
        guard c.kind == .live else { return }
        let pin = pinned[c.url]
        task = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            var primed = false
            while !Task.isCancelled {
                guard let self, self.url == c.url else { return }
                let r: (match: LiveMatch?, all: [LiveMatch])
                if let cur = self.match {
                    let list = await LiveSports.liveMatches()
                    r = (list.first { $0.id == cur.id } ?? cur, list)
                } else {
                    r = await LiveSports.matchOn(c, playlists: playlists, pinned: self.pinned[c.url] ?? pin)
                }
                if Task.isCancelled || self.url != c.url { return }
                self.all = r.all
                self.otherGoals(r.all)
                self.favouriteKickOff(r.all)
                if let m = r.match {
                    if let i = await MatchCenter.load(m), !Task.isCancelled, self.url == c.url {
                        if !primed { i.moments.forEach { self.bannered.insert($0.id) }; primed = true }
                        if self.match == nil { self.onBanner?("⚽ Maç bağlandı: \(m.home) - \(m.away)") }
                        self.match = m
                        self.info = i
                    }
                }
                self.others = r.all.filter { $0.id != self.match?.id }
                let live = r.match == nil || self.info?.state != "post"
                try? await Task.sleep(nanoseconds: live ? 30_000_000_000 : 90_000_000_000)
            }
        }
    }

    func stop() { task?.cancel(); task = nil }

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
            onBanner?("\(MatchCenter.involvesFav(m) ? "⭐" : "")⚽ Diğer maçta gol! \(m.home) \(s) \(m.away) · \(m.clock) — ⏭ Geç")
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

    /// Called every second by the player: spoiler-free goal banner and the rotating corner ticker.
    func tick(playbackWall: Double) {
        if let i = info, let m = match, UserDefaults.standard.object(forKey: "goalBanner") as? Bool != false,
           let g = i.moments.first(where: { $0.goal && !bannered.contains($0.id) && MatchCenter.seen($0, playbackWall: playbackWall) }) {
            bannered.insert(g.id)
            onBanner?("⚽ GOL! \(g.who) \(g.minute) · \(m.home) \(g.score) \(m.away)")
        }
        if switchTo != nil && Date() > switchUntil { switchTo = nil }
        if others.isEmpty || UserDefaults.standard.object(forKey: "scoreTicker") as? Bool == false { if ticker != nil { ticker = nil }; return }
        if ticker == nil || Date().timeIntervalSince(tickerAt) >= 6 {
            tickerAt = Date()
            ticker = others[tickerIdx % others.count]
            tickerIdx += 1
        }
    }

    func seenScore(playbackWall: Double) -> String {
        guard let i = info else { return "0-0" }
        return reveal ? i.score : MatchCenter.seenScore(i.moments, playbackWall: playbackWall)
    }
}
