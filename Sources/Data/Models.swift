import Foundation

enum Kind: String, Codable, CaseIterable {
    case live, movie, series, radio
}

/// One playable item (or a whole series card). Mirrors the Android `Channel`.
struct Channel: Codable, Hashable, Identifiable {
    var name: String
    var url: String
    var logo: String = ""
    var group: String = ""
    var kind: Kind = .live
    var userAgent: String = ""
    var referrer: String = ""
    var rating: Double = 0
    var plot: String = ""
    var genre: String = ""
    /// Unix seconds the provider added it (0 = unknown).
    var added: Int64 = 0
    /// Series this entry belongs to: M3U title or "xt:<id>" for Xtream.
    var seriesKey: String = ""
    var season: Int = 0
    var episode: Int = 0
    var sourceId: String = ""

    var id: String { url }

    static let xtSeries = "xtseries:"
    static let m3uSeries = "m3useries:"

    /// A whole series (opens the episode screen) rather than something directly playable.
    var isSeriesCard: Bool { url.hasPrefix(Channel.xtSeries) || url.hasPrefix(Channel.m3uSeries) }
    var isVod: Bool { kind == .movie || kind == .series }
}

struct Playlist: Codable, Hashable, Identifiable {
    enum PType: String, Codable { case m3u, xtream }
    var id: String = UUID().uuidString
    var name: String
    var type: PType
    var url: String = ""
    var server: String = ""
    var user: String = ""
    var pass: String = ""
}

/// Remembered "last watched" entry.
struct Recent: Codable, Hashable {
    var channel: Channel
    var at: Date
}

enum Radio {
    private static let fm = try! NSRegularExpression(pattern: "(^|[^a-z0-9])fm([^a-z0-9]|$)")

    static func norm(_ s: String) -> String {
        s.lowercased(with: Locale(identifier: "tr_TR")).replacingOccurrences(of: "ı", with: "i")
    }

    /// Providers file radios under live TV ("TR RADYO", "RADİOLAR", "TR | FM").
    static func looksLikeRadio(_ group: String) -> Bool {
        if group.isEmpty { return false }
        let g = norm(group)
        if g.contains("radyo") || g.contains("radio") { return true }
        return fm.firstMatch(in: g, range: NSRange(g.startIndex..., in: g)) != nil
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func nonEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
