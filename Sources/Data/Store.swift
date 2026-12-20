import Foundation
import SwiftUI

/// App state: playlists, loaded channels, favourites, recents and resume positions (persisted as JSON).
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var playlists: [Playlist] = [] { didSet { save() } }
    @Published private(set) var channels: [Channel] = []
    @Published var favorites: Set<String> = [] { didSet { save() } }
    @Published private(set) var recents: [Recent] = []
    /// url → seconds watched, for films and episodes.
    @Published private(set) var progress: [String: Double] = [:]
    /// 2.15 İzleme Listem: film and series cards, newest first.
    @Published private(set) var watchlist: [Recent] = []
    @Published var loading = false
    @Published var lastError: String?

    private var savingEnabled = false

    private var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("HKHAANNS", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private struct State: Codable {
        var playlists: [Playlist]
        var favorites: [String]
        var recents: [Recent]
        var progress: [String: Double]
        var watchlist: [Recent]?
    }

    init() {
        if let d = try? Data(contentsOf: dir.appendingPathComponent("state.json")),
           let s = try? JSONDecoder().decode(State.self, from: d) {
            playlists = s.playlists
            favorites = Set(s.favorites)
            recents = s.recents.filter { $0.channel.isVod }  // kanal geçmişi tutulmaz
            progress = s.progress
            watchlist = s.watchlist ?? []
        }
        if let d = try? Data(contentsOf: dir.appendingPathComponent("channels.json")),
           let c = try? JSONDecoder().decode([Channel].self, from: d) {
            channels = c
        }
        savingEnabled = true
    }

    func save() {
        guard savingEnabled else { return }
        let s = State(playlists: playlists, favorites: Array(favorites), recents: recents, progress: progress, watchlist: watchlist)
        if let d = try? JSONEncoder().encode(s) { try? d.write(to: dir.appendingPathComponent("state.json"), options: .atomic) }
    }

    private func saveChannels() {
        let list = channels
        let url = dir.appendingPathComponent("channels.json")
        Task.detached(priority: .utility) {
            if let d = try? JSONEncoder().encode(list) { try? d.write(to: url, options: .atomic) }
        }
    }

    // MARK: - Lists

    var live: [Channel] { channels.filter { $0.kind == .live } }
    /// 341 built-in Turkish radios (Resources/radyo_tr.m3u, from github.com/abdullahoguk/radio-tr), after the user's own.
    nonisolated static let builtinRadios: [Channel] = {
        guard let u = Bundle.main.url(forResource: "radyo_tr", withExtension: "m3u"),
              let t = try? String(contentsOf: u, encoding: .utf8) else { return [] }
        return M3UParser.parse(t, sourceId: "builtin_radio_tr").map { var c = $0; c.kind = .radio; return c }
    }()

    var radios: [Channel] {
        let own = channels.filter { $0.kind == .radio }
        let urls = Set(own.map { $0.url })
        return own + Store.builtinRadios.filter { !urls.contains($0.url) }
    }
    var movies: [Channel] { channels.filter { $0.kind == .movie } }

    func groups(_ list: [Channel]) -> [String] {
        var seen = Set<String>(), out: [String] = []
        for c in list where !seen.contains(c.group) { seen.insert(c.group); out.append(c.group) }
        return out
    }

    func refresh() async {
        if playlists.isEmpty { channels = []; saveChannels(); return }
        loading = true
        lastError = nil
        var all: [Channel] = []
        var errors: [String] = []
        for p in playlists {
            do { all += try await Store.load(p) }
            catch { errors.append("\(p.name): \(error.localizedDescription)") }
        }
        loading = false
        if !all.isEmpty || errors.isEmpty {
            channels = all
            saveChannels()
        }
        if !errors.isEmpty { lastError = errors.joined(separator: "\n") }
    }

    nonisolated static func load(_ p: Playlist) async throws -> [Channel] {
        switch p.type {
        case .xtream:
            return try await XtreamClient(server: p.server, user: p.user, pass: p.pass).fetchAll(sourceId: p.id)
        case .m3u:
            let text = try await Net.text(p.url)
            let parsed = M3UParser.parse(text, sourceId: p.id)
            if parsed.isEmpty { throw HKError.message("Listede yayın bulunamadı") }
            return groupM3USeries(parsed)
        }
    }

    /// M3U lists contain every episode as its own line: keep one card per series, episodes stay reachable.
    nonisolated static func groupM3USeries(_ list: [Channel]) -> [Channel] {
        var out: [Channel] = []
        var cards = Set<String>()
        for c in list {
            guard c.kind == .series, c.season > 0, !c.seriesKey.isEmpty else { out.append(c); continue }
            out.append(c) // the episode stays (hidden from grids, used by episodes(of:))
            if !cards.contains(c.seriesKey) {
                var card = c
                card.name = c.seriesKey
                card.url = Channel.m3uSeries + c.sourceId + ":" + c.seriesKey
                card.season = 0
                card.episode = 0
                cards.insert(c.seriesKey)
                out.append(card)
            }
        }
        return out
    }

    /// Series cards only (no individual M3U episodes).
    var seriesCards: [Channel] {
        channels.filter { $0.kind == .series && ($0.isSeriesCard || $0.season == 0) }
    }

    func episodes(of card: Channel) async throws -> [Channel] {
        if card.url.hasPrefix(Channel.xtSeries) {
            guard let p = playlists.first(where: { $0.id == card.sourceId }) else { throw HKError.message("Liste bulunamadı") }
            return try await XtreamClient(server: p.server, user: p.user, pass: p.pass).episodes(of: card)
        }
        return channels.filter { $0.kind == .series && $0.season > 0 && $0.seriesKey == card.seriesKey && $0.sourceId == card.sourceId }
            .sorted { ($0.season, $0.episode) < ($1.season, $1.episode) }
    }

    func search(_ q: String) -> [Channel] {
        let n = Radio.norm(q.trimmed)
        if n.count < 2 { return [] }
        let urls = Set(channels.map { $0.url })
        let pool = channels + Store.builtinRadios.filter { !urls.contains($0.url) }
        return pool.filter { !($0.kind == .series && $0.season > 0) && Radio.norm($0.name).contains(n) }.prefix(200).map { $0 }
    }

    // MARK: - Favourites / history

    func isFavorite(_ c: Channel) -> Bool { favorites.contains(c.url) }
    func toggleFavorite(_ c: Channel) {
        if favorites.contains(c.url) { favorites.remove(c.url) } else { favorites.insert(c.url) }
    }
    var favoriteChannels: [Channel] {
        let own = channels.filter { favorites.contains($0.url) }
        let urls = Set(own.map { $0.url })
        return own + Store.builtinRadios.filter { favorites.contains($0.url) && !urls.contains($0.url) }
    }

    // MARK: İzleme Listem

    /// The film itself, or the series an episode belongs to; nil when there is no such card.
    func card(for c: Channel) -> Channel? {
        if c.kind == .movie || c.isSeriesCard { return c }
        guard c.kind == .series else { return nil }
        if c.season == 0 { return c }
        guard !c.seriesKey.isEmpty else { return nil }
        return channels.first { $0.isSeriesCard && $0.seriesKey == c.seriesKey && $0.sourceId == c.sourceId }
    }
    func inWatchlist(_ c: Channel) -> Bool { watchlist.contains { $0.channel.url == c.url } }
    func toggleWatch(_ c: Channel) {
        if inWatchlist(c) { watchlist.removeAll { $0.channel.url == c.url } } else { watchlist.insert(Recent(channel: c, at: Date()), at: 0) }
        save()
    }
    /// Entries of a removed list stay saved but are not shown.
    var watchChannels: [Channel] {
        let ids = Set(playlists.map(\.id))
        return watchlist.map(\.channel).filter { ids.contains($0.sourceId) }
    }

    func played(_ c: Channel) {
        guard c.isVod else { return }  // yalnızca film/dizide kalınan yer saklanır
        recents.removeAll { $0.channel.url == c.url }
        recents.insert(Recent(channel: c, at: Date()), at: 0)
        if recents.count > 40 { recents.removeLast(recents.count - 40) }
        save()
    }

    func setProgress(_ url: String, _ seconds: Double, duration: Double) {
        if duration > 0 && seconds > duration * 0.95 { progress[url] = nil } else if seconds > 10 { progress[url] = seconds }
    }
    func clearProgress(_ url: String) { progress[url] = nil }
    func flushProgress() { save() }

    /// Films/episodes with a saved position, newest first.
    var continueWatching: [Channel] {
        recents.map(\.channel).filter { $0.isVod && progress[$0.url] != nil }
    }

    var recentlyAdded: [Channel] {
        Array((movies + seriesCards).filter { $0.added > 0 }.sorted { $0.added > $1.added }.prefix(30))
    }

    func addPlaylist(_ p: Playlist, channels loaded: [Channel]) {
        playlists.append(p)
        channels += loaded
        saveChannels()
    }

    func removePlaylist(_ p: Playlist) {
        playlists.removeAll { $0.id == p.id }
        channels.removeAll { $0.sourceId == p.id }
        saveChannels()
    }

    func clearHistory() { recents = []; progress = [:]; save() }

    /// "Sil" on İzlemeye Devam Et: forget where this film/episode was left.
    func forget(_ url: String) { recents.removeAll { $0.channel.url == url }; progress[url] = nil; save() }
    func forgetAllProgress() { let urls = Set(continueWatching.map { $0.url }); recents.removeAll { urls.contains($0.channel.url) }; progress = [:]; save() }
}
