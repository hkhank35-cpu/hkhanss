import Foundation

enum HKError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
}

enum Net {
    static let defaultUA = "Mozilla/5.0 (Linux; Android 10; Android TV) AppleWebKit/537.36 (KHTML, like Gecko) HKHAANNS/3.0"

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 25
        c.timeoutIntervalForResource = 180
        c.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: c)
    }()

    static func get(_ url: String, ua: String = defaultUA) async throws -> Data {
        guard let u = URL(string: url) else { throw HKError.message("Geçersiz adres") }
        var r = URLRequest(url: u)
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await session.data(for: r)
        if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
            throw HKError.message("Sunucu hatası (HTTP \(h.statusCode))")
        }
        return data
    }

    static func text(_ url: String) async throws -> String {
        let d = try await get(url)
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? ""
    }
}

/// Xtream Codes `player_api.php`. Port of XtreamClient.kt (live channels use HLS on iOS).
struct XtreamClient {
    let base: String
    let user: String
    let pass: String

    init(server: String, user: String, pass: String) {
        base = XtreamClient.normalize(server)
        self.user = user
        self.pass = pass
    }

    static func normalize(_ server: String) -> String {
        var b = server.trimmed
        if !b.lowercased().hasPrefix("http://") && !b.lowercased().hasPrefix("https://") { b = "http://" + b }
        while b.hasSuffix("/") { b.removeLast() }
        for suffix in ["/player_api.php", "/get.php"] where b.lowercased().hasSuffix(suffix) {
            b.removeLast(suffix.count)
        }
        while b.hasSuffix("/") { b.removeLast() }
        return b
    }

    private func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s
    }

    private func api(_ action: String?, _ extra: String = "") -> String {
        var s = "\(base)/player_api.php?username=\(enc(user))&password=\(enc(pass))"
        if let action { s += "&action=\(action)" }
        return s + extra
    }

    private func json(_ action: String?, _ extra: String = "") async throws -> Any {
        let d = try await Net.get(api(action, extra))
        return (try? JSONSerialization.jsonObject(with: d)) ?? NSNull()
    }

    private static func str(_ o: [String: Any], _ k: String) -> String {
        switch o[k] {
        case let s as String: return s.trimmed
        case let n as NSNumber: return n.stringValue
        default: return ""
        }
    }

    private static func rating(_ o: [String: Any]) -> Double {
        if let r = Double(str(o, "rating").replacingOccurrences(of: ",", with: ".")), r > 0 { return min(r, 10) }
        return (Double(str(o, "rating_5based").replacingOccurrences(of: ",", with: ".")) ?? 0) * 2
    }

    private func categories(_ action: String) async -> [String: String] {
        guard let arr = try? await json(action) as? [[String: Any]] else { return [:] }
        var m: [String: String] = [:]
        for o in arr { m[XtreamClient.str(o, "category_id")] = XtreamClient.str(o, "category_name") }
        return m
    }

    func fetchAll(sourceId: String) async throws -> [Channel] {
        guard let root = try await json(nil) as? [String: Any], let info = root["user_info"] as? [String: Any] else {
            throw HKError.message("Giriş başarısız")
        }
        if XtreamClient.str(info, "auth") != "1" { throw HKError.message("Kullanıcı adı veya şifre hatalı") }
        if XtreamClient.str(info, "status").lowercased() == "expired" { throw HKError.message("Abonelik süresi dolmuş") }

        var out: [Channel] = []
        let liveCats = await categories("get_live_categories")
        if let arr = try? await json("get_live_streams") as? [[String: Any]] {
            for o in arr {
                let id = XtreamClient.str(o, "stream_id")
                if id.isEmpty { continue }
                let group = liveCats[XtreamClient.str(o, "category_id")].flatMap { $0.isEmpty ? nil : $0 } ?? "Genel"
                let radio = XtreamClient.str(o, "stream_type").lowercased().contains("radio") || Radio.looksLikeRadio(group)
                var c = Channel(name: XtreamClient.str(o, "name").nonEmpty("Kanal \(id)"), url: "\(base)/live/\(user)/\(pass)/\(id).m3u8")
                c.logo = XtreamClient.str(o, "stream_icon")
                c.group = group
                c.kind = radio ? .radio : .live
                c.sourceId = sourceId
                c.added = Int64(XtreamClient.str(o, "added")) ?? 0
                out.append(c)
            }
        }
        let vodCats = await categories("get_vod_categories")
        if let arr = try? await json("get_vod_streams") as? [[String: Any]] {
            for o in arr {
                let id = XtreamClient.str(o, "stream_id")
                if id.isEmpty { continue }
                let ext = XtreamClient.str(o, "container_extension").nonEmpty("mp4")
                var c = Channel(name: XtreamClient.str(o, "name").nonEmpty("Film \(id)"), url: "\(base)/movie/\(user)/\(pass)/\(id).\(ext)")
                c.logo = XtreamClient.str(o, "stream_icon")
                c.group = vodCats[XtreamClient.str(o, "category_id")].flatMap { $0.isEmpty ? nil : $0 } ?? "Diğer"
                c.kind = .movie
                c.sourceId = sourceId
                c.added = Int64(XtreamClient.str(o, "added")) ?? 0
                c.rating = XtreamClient.rating(o)
                c.genre = XtreamClient.str(o, "genre")
                c.plot = XtreamClient.str(o, "plot")
                out.append(c)
            }
        }
        let seriesCats = await categories("get_series_categories")
        if let arr = try? await json("get_series") as? [[String: Any]] {
            for o in arr {
                let id = XtreamClient.str(o, "series_id")
                if id.isEmpty { continue }
                var c = Channel(name: XtreamClient.str(o, "name").nonEmpty("Dizi \(id)"), url: Channel.xtSeries + id)
                c.logo = XtreamClient.str(o, "cover")
                c.group = seriesCats[XtreamClient.str(o, "category_id")].flatMap { $0.isEmpty ? nil : $0 } ?? "Diğer"
                c.kind = .series
                c.sourceId = sourceId
                c.added = Int64(XtreamClient.str(o, "last_modified")) ?? 0
                c.rating = XtreamClient.rating(o)
                c.genre = XtreamClient.str(o, "genre")
                c.plot = XtreamClient.str(o, "plot")
                c.seriesKey = "xt:\(id)"
                out.append(c)
            }
        }
        if out.isEmpty { throw HKError.message("Sunucuda yayın bulunamadı") }
        return out
    }

    func episodes(of card: Channel) async throws -> [Channel] {
        let id = String(card.url.dropFirst(Channel.xtSeries.count))
        guard let root = try await json("get_series_info", "&series_id=\(enc(id))") as? [String: Any] else {
            throw HKError.message("Geçersiz sunucu yanıtı")
        }
        var list: [Channel] = []
        // "episodes" is usually {"1": [...], "2": [...]}, sometimes an array of arrays.
        var seasons: [(String, [[String: Any]])] = []
        if let dict = root["episodes"] as? [String: Any] {
            for (k, v) in dict { if let a = v as? [[String: Any]] { seasons.append((k, a)) } }
        } else if let arr = root["episodes"] as? [[[String: Any]]] {
            for (i, a) in arr.enumerated() { seasons.append(("\(i + 1)", a)) }
        }
        for (key, arr) in seasons {
            for (i, e) in arr.enumerated() {
                let eid = XtreamClient.str(e, "id")
                if eid.isEmpty { continue }
                let season = Int(XtreamClient.str(e, "season")) ?? Int(key) ?? 1
                let number = Int(XtreamClient.str(e, "episode_num")) ?? (i + 1)
                let info = e["info"] as? [String: Any] ?? [:]
                let ext = XtreamClient.str(e, "container_extension").nonEmpty("mp4")
                var c = Channel(name: XtreamClient.str(e, "title").nonEmpty(String(format: "%@ S%02dE%02d", card.name, season, number)),
                                url: "\(base)/series/\(user)/\(pass)/\(eid).\(ext)")
                c.logo = XtreamClient.str(info, "movie_image").nonEmpty(card.logo)
                c.group = card.name
                c.kind = .series
                c.sourceId = card.sourceId
                c.seriesKey = card.seriesKey
                c.season = season
                c.episode = number
                c.plot = XtreamClient.str(info, "plot")
                c.rating = card.rating
                list.append(c)
            }
        }
        return list.sorted { ($0.season, $0.episode) < ($1.season, $1.episode) }
    }
}
