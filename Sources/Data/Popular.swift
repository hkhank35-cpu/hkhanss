import Foundation

@MainActor private enum PopularCache { static var map: [String: [Channel]] = [:] }

extension Store {
    /// v1.9 Giriş: "Popüler Filmler" / "Popüler Diziler": watched here (recents) + provider rating + newness.
    func popular(_ items: [Channel], n: Int = 20) -> [Channel] {
        if items.isEmpty { return [] }
        let key = "\(items.count)|\(items.first?.url ?? "")|\(items.last?.url ?? "")|\(recents.first?.channel.url ?? "")|\(n)"
        if let hit = PopularCache.map[key] { return hit }
        let r = computePopular(items, n: n)
        if PopularCache.map.count > 8 { PopularCache.map.removeAll() }
        PopularCache.map[key] = r
        return r
    }

    private func computePopular(_ items: [Channel], n: Int) -> [Channel] {
        let newest: [Channel] = items.contains { $0.added > 0 } ? Array(items.sorted { $0.added > $1.added }.prefix(60)) : Array(items.suffix(60).reversed())
        var fresh: [String: Double] = [:]
        for (i, c) in newest.enumerated() { fresh[c.url] = Double(60 - i) / 30 }
        let watched = Set(recents.map { $0.channel.url })
        let scored = items.map { c in (c, (watched.contains(c.url) ? 3 : 0) + min(9.5, c.rating) + (fresh[c.url] ?? 0)) }
            .filter { $0.1 >= 6 }.sorted { $0.1 > $1.1 }.prefix(n * 3).map { $0.0 }
        var seen = Set<String>()
        return Array((scored + newest).filter { c in
            let k = Radio.norm(c.name).replacingOccurrences(of: #"\s*(4k|uhd|fhd|hd|\(\d{4}\))\s*"#, with: " ", options: .regularExpression).trimmed
            return seen.insert(k).inserted
        }.prefix(n))
    }
}
