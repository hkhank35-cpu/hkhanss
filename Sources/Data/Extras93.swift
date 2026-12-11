import Foundation
import SwiftUI
import UIKit

// v2.13 (port of Android 9.3 "Netflix paketi"): Bugün İlk 10, YENİ BÖLÜM, haptics.

/// "Bugün İlk 10": IMDb popularity (Cinemeta top lists) matched against the user's own lists, in chart order.
@MainActor
final class Top10: ObservableObject {
    static let shared = Top10()
    @Published private(set) var movies: [Channel] = []
    @Published private(set) var series: [Channel] = []

    private struct Entry: Codable { var id: String; var title: String; var year: String }
    private struct Chart: Codable { var at: Date; var m: [Entry]; var s: [Entry] }
    private let ttl: TimeInterval = 12 * 3600
    private var matchedFor = -1
    private var busy = false

    private func chart() async -> Chart {
        let d = UserDefaults.standard
        let old = d.data(forKey: "top10Chart").flatMap { try? JSONDecoder().decode(Chart.self, from: $0) }
        if let old, Date().timeIntervalSince(old.at) < ttl, !(old.m.isEmpty && old.s.isEmpty) { return old }
        func list(_ series: Bool) async -> [Entry] {
            var out: [Entry] = []
            for extra in ["", "skip=50", "skip=100"] {
                for it in await Imdb.catalog(series: series, id: "top", extra: extra) where !out.contains(where: { $0.id == it.imdbId }) {
                    out.append(Entry(id: it.imdbId, title: it.title, year: it.year))
                }
            }
            return out
        }
        async let m = list(false)
        async let s = list(true)
        let fresh = Chart(at: Date(), m: await m, s: await s)
        if fresh.m.isEmpty && fresh.s.isEmpty { return old ?? fresh }
        if let data = try? JSONEncoder().encode(fresh) { d.set(data, forKey: "top10Chart") }
        return fresh
    }

    private func match(_ chart: [Entry], _ pool: [Channel]) -> [Channel] {
        guard !chart.isEmpty, !pool.isEmpty else { return [] }
        var byTitle: [String: [(Channel, Int)]] = [:]
        for c in pool {
            let (t, y) = Imdb.cleanTitle(c.name)
            let f = t.folded
            if f.count < 2 { continue }
            byTitle[f, default: []].append((c, Int(y) ?? 0))
        }
        var out: [Channel] = []
        var used = Set<String>()
        for e in chart {
            let y = Int(e.year.prefix(4)) ?? 0
            let cands = byTitle[Imdb.cleanTitle(e.title).0.folded] ?? []
            guard let hit = cands.first(where: { y == 0 || $0.1 == 0 || abs($0.1 - y) <= 1 })?.0, !used.contains(hit.url) else { continue }
            used.insert(hit.url)
            out.append(hit)
            if out.count == 10 { break }
        }
        return out.count >= 3 ? out : []
    }

    func refresh(_ store: Store) async {
        guard !busy, !store.channels.isEmpty else { return }
        let stamp = store.channels.count
        if stamp == matchedFor, !(movies.isEmpty && series.isEmpty) { return }
        busy = true
        defer { busy = false }
        let c = await chart()
        let m = match(c.m, store.movies), s = match(c.s, store.seriesCards)
        matchedFor = stamp
        if m.map(\.url) != movies.map(\.url) { movies = m }
        if s.map(\.url) != series.map(\.url) { series = s }
    }
}

/// "YENİ BÖLÜM": followed series whose provider now has more episodes than the user saw.
@MainActor
final class NewEpisodes: ObservableObject {
    static let shared = NewEpisodes()
    @Published private(set) var followed: [String: Int]
    @Published private(set) var seen: [String: Int]
    private var lastCheck = Date.distantPast

    private init() {
        let d = UserDefaults.standard
        followed = d.dictionary(forKey: "epFollow") as? [String: Int] ?? [:]
        seen = d.dictionary(forKey: "epSeen") as? [String: Int] ?? [:]
    }
    private func save() {
        UserDefaults.standard.set(followed, forKey: "epFollow")
        UserDefaults.standard.set(seen, forKey: "epSeen")
    }

    func has(_ c: Channel) -> Bool {
        guard c.isSeriesCard, let s = seen[c.url], s > 0, let f = followed[c.url] else { return false }
        return s < f
    }
    func cards(_ store: Store) -> [Channel] {
        let urls = Set(followed.keys.filter { has(Channel(name: "", url: $0)) })
        return urls.isEmpty ? [] : store.seriesCards.filter { urls.contains($0.url) }
    }

    private func follow(_ card: Channel, _ n: Int) {
        guard card.isSeriesCard, n > 0 else { return }
        let prev = followed[card.url] ?? 0
        followed[card.url] = max(prev, n)
        if seen[card.url] == nil { seen[card.url] = prev > 0 ? prev : n }
        if followed.count > 60, let k = followed.keys.first(where: { $0 != card.url }) { followed[k] = nil; seen[k] = nil }
        save()
    }

    /// Episode urls newer than what the user had seen (shown as "YENİ" on the series page).
    func fresh(_ card: Channel, _ eps: [Channel]) -> Set<String> {
        guard let s = seen[card.url], s > 0, s < eps.count else { return [] }
        return Set(eps.sorted { ($0.season, $0.episode) < ($1.season, $1.episode) }.dropFirst(s).map(\.url))
    }

    /// Series page opened: follow it when it is a favourite or was watched; everything is now seen.
    func opened(_ card: Channel, _ eps: [Channel], store: Store) {
        guard card.isSeriesCard, !eps.isEmpty else { return }
        let urls = Set(eps.map(\.url))
        let watched = store.recents.contains { urls.contains($0.channel.url) }
        if store.isFavorite(card) || watched || followed[card.url] != nil { follow(card, eps.count) }
        if (seen[card.url] ?? 0) < eps.count, followed[card.url] != nil { seen[card.url] = eps.count; save() }
    }

    /// Asks the provider for the episode count of followed + favourite series (at most every 3 hours).
    func refresh(_ store: Store) async {
        guard Date().timeIntervalSince(lastCheck) > 3 * 3600, !store.channels.isEmpty else { return }
        lastCheck = Date()
        let cards = store.seriesCards
        let cand = (cards.filter { followed[$0.url] != nil } + cards.filter { followed[$0.url] == nil && store.isFavorite($0) }).prefix(25)
        for card in cand {
            guard let eps = try? await store.episodes(of: card), !eps.isEmpty else { continue }
            if eps.count != followed[card.url] { follow(card, eps.count) }
        }
    }
}

/// Light taps when something opens (Ayarlar › Görünüm › Dokunsal geri bildirim).
enum Haptics {
    static func tap() {
        guard UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true else { return }
        let g = UIImpactFeedbackGenerator(style: .light)
        g.impactOccurred(intensity: 0.7)
    }
}

/// Netflix-style outlined rank number: black enamel fill, silver (Top 10) or gold edge.
struct RankNumber: View {
    let n: Int
    var gold = false
    private var edge: LinearGradient {
        gold ? LinearGradient(colors: [Color(hex: 0xFFF3C4), Color(hex: 0xF2C45A), Color(hex: 0xB07A1E), Color(hex: 0xF7D27A)], startPoint: .top, endPoint: .bottom)
             : LinearGradient(colors: [Color(hex: 0xF4F4F7), Color(hex: 0xA3A3AD), Color(hex: 0x6E6E78), Color(hex: 0xD8D8DE)], startPoint: .top, endPoint: .bottom)
    }
    var body: some View {
        let t = Text("\(n)").font(.system(size: 92, weight: .black, design: .rounded)).tracking(-6)
        ZStack {
            // Outline: the edge colour drawn 8 times around, then the dark fill on top.
            ForEach(0..<8, id: \.self) { k in
                let a = Double(k) * .pi / 4
                t.foregroundStyle(edge).offset(x: cos(a) * 2.6, y: sin(a) * 2.6)
            }
            t.foregroundStyle(LinearGradient(colors: [Color(hex: 0x24242A), Color(hex: 0x050507)], startPoint: .top, endPoint: .bottom))
        }
        .shadow(color: .black.opacity(0.7), radius: 10, y: 4)
        .fixedSize()
    }
}

/// Red "YENİ BÖLÜM" ribbon on posters.
struct NewEpisodeBadge: View {
    var body: some View {
        Text("YENİ BÖLÜM").font(.system(size: 9.5, weight: .heavy)).tracking(0.6).foregroundColor(.white)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [Color(hex: 0xE50914), Color(hex: 0xB20710)], startPoint: .leading, endPoint: .trailing)))
            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
    }
}

/// "🔟 Bugün İlk 10" row: big silver numbers peeking out from behind each poster.
struct Top10Row: View {
    let title: String
    let items: [Channel]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: title).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(Array(items.prefix(10).enumerated()), id: \.element.id) { i, c in
                        NavigationLink { DetailView(channel: c) } label: {
                            HStack(alignment: .bottom, spacing: -22) {
                                RankNumber(n: i + 1).padding(.bottom, 34).zIndex(0)
                                PosterCard(channel: c).frame(width: 112).zIndex(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}
