import Foundation
import SwiftUI

/// v1.9 Canlı TV Kataloğu: Ulusal, Haber, Spor, Diziler, Filmler, Belgesel, Çocuk, Müzik, Radyo,
/// Maç Özetleri. Same rules as Android data/LiveCatalog.kt and desktop src/livecatalog.js.
enum LiveCatalog {
    struct Cat: Identifiable, Hashable {
        let id: String
        let title: String
        let accent: UInt32
        var color: Color { Color(hex: accent) }
        var image: String { "Cat_" + id }
    }

    static let cats: [Cat] = [
        Cat(id: "ulusal", title: "Ulusal Kanallar", accent: 0xC8102E),
        Cat(id: "haber", title: "Haber", accent: 0x1E6BD6),
        Cat(id: "spor", title: "Spor", accent: 0x1F9D55),
        Cat(id: "diziler", title: "Diziler", accent: 0x8E44AD),
        Cat(id: "filmler", title: "Filmler", accent: 0xD35400),
        Cat(id: "belgesel", title: "Belgesel", accent: 0x16A085),
        Cat(id: "cocuk", title: "Çocuk", accent: 0xF39C12),
        Cat(id: "muzik", title: "Müzik", accent: 0xE84393),
        Cat(id: "radyo", title: "Radyo", accent: 0x2980B9),
        Cat(id: "ozet", title: "Maç Özetleri", accent: 0x27AE60),
    ]

    static func fold(_ s: String) -> String {
        var t = s.lowercased(with: Locale(identifier: "tr_TR")).replacingOccurrences(of: "\u{0307}", with: "")
        for (a, b) in [("ş", "s"), ("ğ", "g"), ("ü", "u"), ("ö", "o"), ("ç", "c"), ("ı", "i"), ("â", "a"), ("î", "i")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t
    }

    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static func has(_ r: NSRegularExpression, _ s: String) -> Bool {
        r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    private static let ozet = rx(#"ozet|highlight|mac ozet|goller|gol ozet"#)
    private static let radyo = rx(#"\b(radyo|radio|fm)\b"#)
    private static let ulusalGroup = rx(#"ulusal|national|turk ulusal|tr ulusal|yerel ve ulusal"#)
    private static let ulusalNames: Set<String> = [
        "trt 1", "trt1", "atv", "show tv", "show", "star tv", "star", "kanal d", "now", "now tv", "fox", "fox tv", "tv8", "tv 8",
        "kanal 7", "beyaz tv", "360", "tv 360", "tv360", "teve2", "teve 2", "a2", "a 2", "trt 2", "trt2", "tv8 5", "tv8.5", "tv 8.5",
        "tv8,5", "dmax", "tlc", "trt haber", "trt spor", "trt spor yildiz", "trt belgesel", "trt cocuk", "trt muzik", "trt avaz",
        "trt kurdi", "trt arabi", "trt turk", "trt world", "trt 3", "trt3", "trt 4k", "a haber", "a spor", "a news", "ntv", "cnn turk",
        "haberturk", "halk tv", "sozcu tv", "tgrt haber", "tv100", "tv 100", "ulke tv", "24 tv", "24", "tele1", "ekol tv", "flash haber",
        "kanal 24", "bloomberg ht", "cnbc-e", "cnbc e", "minika cocuk", "minika go", "cartoon network", "dizi tv", "tgrt belgesel",
        "tgrt eu", "kanal d drama", "show max", "showmax", "power turk", "kral pop", "number1", "number 1", "dream turk", "beyaz",
    ]
    private static let belgesel = rx(#"belgesel|documentary|docu|discovery|nat ?geo|national geographic|animal planet|\bhistory\b|da ?vinci|\btlc\b|viasat (explore|history|nature)|love nature|bbc earth|yaban|\bnature\b|explore|\bdmax\b|investigation|science|av tv"#)
    private static let cocuk = rx(#"cocuk|\bkids?\b|cartoon|disney (junior|channel|jr)|nickelodeon|\bnick\b|nick jr|minika|baby|boomerang|cizgi|\bduck\b|cartoonito|trt avaz|jojo|pepee|smart cocuk"#)
    private static let spor = rx(#"spor|sport|eurosport|\bnba\b|\bdazn\b|\bespn\b|arena|fight|\bufc\b|golf|motor|\bf1\b|formula|tjk|at yarisi|ganyan|\bnfl\b|\bnhl\b|tennis|tenis"#)
    private static let notSpor = rx(#"bein (movies|series|iz|gurme|home)|movies|series"#)
    private static let haber = rx(#"haber|news|\bcnn\b|\bntv\b|halk tv|sozcu|tele ?1|bloomberg|cnbc|euronews|bbc world|al ?jazeera|ulke tv|\btv ?100\b|\bkrt\b|ekol|benguturk|\b24 tv\b|\bhaberturk\b|flash haber|szc"#)
    private static let muzik = rx(#"muzik|\bmusic\b|\bmtv\b|\bkral (tv|pop|fm|world|turk)\b|\bpower ?(turk|tv|tk|dance|love|fm)\b|number ?1|dream turk|\bvh1\b|trace|tatlises|\bclip\b|\bhits?\b|\bslow\b|\bpop\b|\brock\b|\bjazz\b"#)
    private static let dizi = rx(#"dizi|series|serie|\bshow max\b|crime|comedy|drama|\be2\b|sitcom|yerli dizi|yabanci dizi|7/24 dizi|24/7 dizi"#)
    private static let film = rx(#"film|movie|sinema|cinema|\bcine|box ?office|filmbox|yesilcam|aksiyon|action|thriller|korku|horror|\bfx\b|moviesmart|bein movies|7/24 film|24/7 film|vod"#)

    private static func replace(_ s: String, _ p: String, _ with: String) -> String {
        rx(p).stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with)
    }

    /// "TR: TRT 1 HD", "TRT 1 FHD | RAW" → "trt 1".
    static func cleanName(_ name: String) -> String {
        var s = fold(name)
        s = replace(s, #"^\s*(\[[^\]]*\]|\|[^|]*\||[a-z]{2,3}\s*[:|])\s*"#, "")
        s = replace(s, #"\s*[|\[(].*$"#, "")
        s = replace(s, #"\b(uhd|fhd|hd|sd|4k|8k|hevc|h265|raw|1080p?|720p?|backup|yedek|\+1|tr)\b"#, " ")
        s = replace(s, #"\s+"#, " ")
        return s.trimmed
    }

    static func classify(_ c: Channel) -> [String] {
        let g = fold(c.group), n = fold(c.name), both = g + " | " + n
        if has(ozet, both) { return ["ozet"] }
        if c.isVod { return [] }
        if c.kind == .radio || has(radyo, g) { return ["radyo"] }
        var out: [String] = []
        if has(ulusalGroup, g) || ulusalNames.contains(cleanName(c.name)) { out.append("ulusal") }
        if has(haber, both) { out.append("haber") }
        if has(spor, both) && !has(notSpor, n) { out.append("spor") }
        let genre = out.count
        if has(belgesel, both) { out.append("belgesel") }
        if has(cocuk, both) { out.append("cocuk") }
        if has(muzik, g) || (has(muzik, n) && !has(haber, n)) { out.append("muzik") }
        if out.count == genre && !out.contains("spor") && !out.contains("haber") {
            if has(dizi, both) { out.append("diziler") } else if has(film, both) { out.append("filmler") }
        }
        return out
    }

    // ---- kanal sırası (2.2; same rules as Android LiveCatalog.kt and desktop src/livecatalog.js) ----------
    /// Same channel under other names / qualities shares one key, so "TRT 1 HD" and "TRT1 FHD" move together.
    private static let alias: [String: String] = ["trt1": "trt 1", "show": "show tv", "star": "star tv", "now tv": "now", "fox": "now", "fox tv": "now",
        "tv 8": "tv8", "tv360": "360", "tv 360": "360", "teve 2": "teve2", "a 2": "a2", "trt2": "trt 2", "trt3": "trt 3", "tv8.5": "tv8 5",
        "tv 8.5": "tv8 5", "tv8,5": "tv8 5", "beyaz": "beyaz tv", "tv 100": "tv100", "24": "24 tv", "showmax": "show max", "cnbc e": "cnbc-e", "number 1": "number1"]
    static func title(_ id: String) -> String { cats.first { $0.id == id }?.title ?? id }
    static func key(_ c: Channel) -> String { let k = cleanName(c.name); return alias[k] ?? k }
    /// Built-in order: the classic Turkish channel numbers first, then news; the user can change it.
    static let defaultOrder: [String: [String]] = [
        "ulusal": ["trt 1", "atv", "kanal d", "show tv", "star tv", "now", "tv8", "kanal 7", "beyaz tv", "360", "teve2", "a2", "trt 2", "tv8 5",
                   "dmax", "tlc", "trt haber", "a haber", "ntv", "cnn turk", "haberturk", "halk tv", "sozcu tv", "tgrt haber", "tv100", "ulke tv",
                   "24 tv", "tele1", "trt spor", "trt spor yildiz", "a spor", "trt belgesel", "trt cocuk", "minika cocuk", "trt muzik", "trt avaz", "trt turk", "trt world"],
        "haber": ["trt haber", "a haber", "ntv", "cnn turk", "haberturk", "halk tv", "sozcu tv", "tgrt haber", "tv100", "ulke tv", "24 tv", "tele1", "bloomberg ht", "cnbc-e"],
    ]
    static func userOrder(_ id: String) -> [String] { UserDefaults.standard.stringArray(forKey: "catord_" + id) ?? [] }
    @MainActor static func setOrder(_ id: String, _ keys: [String]) {
        if keys.isEmpty { UserDefaults.standard.removeObject(forKey: "catord_" + id) } else { UserDefaults.standard.set(keys, forKey: "catord_" + id) }
        cache = [:]
    }
    /// Items of a section in the user's order; channels not in it keep the list order after the ordered ones.
    static func applyOrder(_ id: String, _ items: [Channel]) -> [Channel] {
        let order = userOrder(id).isEmpty ? (defaultOrder[id] ?? []) : userOrder(id)
        if order.isEmpty { return items }
        var pos: [String: Int] = [:]
        for (i, k) in order.enumerated() where pos[k] == nil { pos[k] = i }
        return items.enumerated().sorted { a, b in
            let pa = pos[key(a.element)] ?? Int.max, pb = pos[key(b.element)] ?? Int.max
            return pa != pb ? pa < pb : a.offset < b.offset
        }.map { $0.element }
    }
    struct Entry: Identifiable { let key: String; let name: String; let sample: Channel; var count: Int; var id: String { key } }
    /// Unique channels of a section, in the current order.
    @MainActor static func channels(_ id: String, _ store: Store) -> [Entry] {
        var out: [Entry] = [], at: [String: Int] = [:]
        for c in build(store)[id] ?? [] {
            let k = key(c)
            if let i = at[k] { out[i].count += 1 } else { at[k] = out.count; out.append(Entry(key: k, name: c.name, sample: c, count: 1)) }
        }
        return out
    }

    @MainActor private static var cacheKey = ""
    @MainActor private static var cache: [String: [Channel]] = [:]

    /// id -> items for the current library (cached until the lists change).
    @MainActor static func build(_ store: Store) -> [String: [Channel]] {
        let live = store.live
        let key = "\(store.channels.count)|\(live.first?.url ?? "")|\(live.last?.url ?? "")"
        if key == cacheKey, !cache.isEmpty { return cache }
        var m: [String: [Channel]] = [:]
        for c in cats { m[c.id] = [] }
        for c in live { for id in classify(c) { m[id, default: []].append(c) } }
        m["radyo", default: []].append(contentsOf: store.radios)
        for c in store.movies where has(ozet, fold(c.group)) { m["ozet", default: []].append(c) }
        for c in cats { m[c.id] = applyOrder(c.id, m[c.id] ?? []) }
        cache = m
        cacheKey = key
        return m
    }
}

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
