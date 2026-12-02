import Foundation

/// Extended M3U playlists (#EXTINF, #EXTGRP, #EXTVLCOPT, Kodi-style `url|Header=value`). Port of M3uParser.kt.
enum M3UParser {
    private static let attr = try! NSRegularExpression(pattern: "([A-Za-z0-9_-]+)\\s*=\\s*\"([^\"]*)\"")
    private static let vodExt = try! NSRegularExpression(pattern: ".*\\.(mp4|mkv|avi|mov|wmv|m4v)$", options: .caseInsensitive)
    private static let audioExt = try! NSRegularExpression(pattern: ".*\\.(mp3|aac|ogg|opus|flac)$", options: .caseInsensitive)
    private static let sxxeyy = try! NSRegularExpression(pattern: "^(.*?)[\\s._\\-:|]*S(\\d{1,2})\\s*[._\\-]?\\s*E(\\d{1,3})\\b.*$", options: .caseInsensitive)
    private static let sezonBolum = try! NSRegularExpression(pattern: "^(.*?)[\\s._\\-:|]*(\\d{1,2})\\s*\\.?\\s*Sezon\\s*(\\d{1,3})\\s*\\.?\\s*B[öo]l[üu]m.*$", options: .caseInsensitive)

    struct EpisodeInfo { let series: String; let season: Int; let episode: Int }

    private static func matches(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    static func episodeInfo(_ name: String) -> EpisodeInfo? {
        let n = name.trimmed
        let range = NSRange(n.startIndex..., in: n)
        guard let m = sxxeyy.firstMatch(in: n, range: range) ?? sezonBolum.firstMatch(in: n, range: range),
              let r1 = Range(m.range(at: 1), in: n), let r2 = Range(m.range(at: 2), in: n), let r3 = Range(m.range(at: 3), in: n)
        else { return nil }
        let title = String(n[r1]).trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "-_.:|")).trimmed
        if title.isEmpty { return nil }
        return EpisodeInfo(series: title, season: Int(n[r2]) ?? 1, episode: Int(n[r3]) ?? 1)
    }

    static func isRadio(url: String, group: String, attrs: [String: String]) -> Bool {
        if attrs["radio"]?.lowercased() == "true" { return true }
        if Radio.looksLikeRadio(group) { return true }
        return matches(audioExt, url.components(separatedBy: "?")[0])
    }

    static func guessKind(_ url: String) -> Kind {
        let path = url.components(separatedBy: "?")[0]
        if path.contains("/series/") { return .series }
        if path.contains("/movie/") || matches(vodExt, path) { return .movie }
        return .live
    }

    /// The title is whatever follows the first comma that is not inside a quoted attribute.
    static func extractTitle(_ line: String) -> String {
        var inQuotes = false
        for (i, c) in line.enumerated() {
            if c == "\"" { inQuotes.toggle() }
            else if c == "," && !inQuotes {
                return String(line.dropFirst(i + 1)).trimmed
            }
        }
        return ""
    }

    static func parse(_ text: String, sourceId: String) -> [Channel] {
        var out: [Channel] = []
        out.reserveCapacity(4096)
        var title: String?
        var attrs: [String: String] = [:]
        var extGroup: String?
        var ua = "", ref = ""

        text.enumerateLines { raw, _ in
            var line = raw.trimmed
            if line.hasPrefix("\u{FEFF}") { line.removeFirst() }
            if line.isEmpty { return }
            let upper = line.prefix(12).uppercased()
            if upper.hasPrefix("#EXTINF") {
                attrs = [:]
                let ns = line as NSString
                for m in M3UParser.attr.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                    attrs[ns.substring(with: m.range(at: 1)).lowercased()] = ns.substring(with: m.range(at: 2)).trimmed
                }
                title = M3UParser.extractTitle(line)
            } else if upper.hasPrefix("#EXTGRP:") {
                extGroup = String(line.dropFirst(8)).trimmed
            } else if upper.hasPrefix("#EXTVLCOPT:") {
                let opt = String(line.dropFirst(11)).trimmed
                let parts = opt.split(separator: "=", maxSplits: 1).map(String.init)
                let key = parts.first?.trimmed.lowercased() ?? ""
                let value = parts.count > 1 ? parts[1].trimmed : ""
                if key == "http-user-agent" { ua = value }
                if key == "http-referrer" || key == "http-referer" { ref = value }
            } else if line.hasPrefix("#") {
                return
            } else {
                var url = line
                var lineUa = attrs["http-user-agent"].flatMap { $0.isEmpty ? nil : $0 } ?? ua
                var lineRef = attrs["http-referrer"].flatMap { $0.isEmpty ? nil : $0 } ?? ref
                if let pipe = url.firstIndex(of: "|"), pipe > url.startIndex {
                    for part in url[url.index(after: pipe)...].split(separator: "&") {
                        let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
                        let v = (kv.count > 1 ? kv[1] : "").trimmed.removingPercentEncoding ?? ""
                        switch kv.first?.trimmed.lowercased() ?? "" {
                        case "user-agent": lineUa = v
                        case "referer", "referrer": lineRef = v
                        default: break
                        }
                    }
                    url = String(url[..<pipe]).trimmed
                }
                if !url.isEmpty {
                    let name = (title?.isEmpty == false ? title! : nil)
                        ?? (attrs["tvg-name"]?.isEmpty == false ? attrs["tvg-name"]! : nil)
                        ?? (url.components(separatedBy: "?")[0].components(separatedBy: "/").last ?? url)
                    let group = (attrs["group-title"]?.isEmpty == false ? attrs["group-title"]! : nil)
                        ?? (extGroup?.isEmpty == false ? extGroup! : nil) ?? "Genel"
                    let radio = M3UParser.isRadio(url: url, group: group, attrs: attrs)
                    let ep = radio ? nil : M3UParser.episodeInfo(name)
                    let kind: Kind
                    if ep == nil && radio { kind = .radio }
                    else if ep != nil || url.contains("/series/") { kind = .series }
                    else { kind = M3UParser.guessKind(url) }
                    var c = Channel(name: name, url: url)
                    c.logo = attrs["tvg-logo"] ?? ""
                    c.group = group
                    c.userAgent = lineUa
                    c.referrer = lineRef
                    c.kind = kind
                    c.sourceId = sourceId
                    c.seriesKey = ep?.series ?? (kind == .series ? group : "")
                    c.season = ep?.season ?? 0
                    c.episode = ep?.episode ?? 0
                    out.append(c)
                }
                title = nil; attrs = [:]; extGroup = nil; ua = ""; ref = ""
            }
        }
        return out
    }
}
