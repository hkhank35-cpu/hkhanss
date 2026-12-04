import Foundation
import CommonCrypto

/// Canlı yayın kaydı. MPEG-TS yayınlar akış olarak dosyaya yazılır; HLS yayınlarda oynatma listesi izlenir
/// ve yeni parçalar sırayla eklenir (AES-128 şifreli parçalar çözülür). Dosyalar Belgeler/Kayıtlar klasörüne
/// gider: Dosyalar uygulaması › Bu iPhone'da › GÖKTÜRKSS › Kayıtlar. Uygulama açıkken kayıt sürer.
@MainActor
final class Recorder: ObservableObject {
    static let shared = Recorder()

    struct Job: Identifiable {
        let id = UUID()
        let url: String
        let name: String
        let file: URL
        let startedAt: Date
        let endAt: Date?
        var bytes: Int64 = 0
    }

    @Published private(set) var jobs: [Job] = []
    private var tasks: [UUID: Task<Void, Never>] = [:]

    static var folder: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Kayıtlar", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func job(for url: String) -> Job? { jobs.first { $0.url == url } }

    private static func safe(_ s: String) -> String {
        let f = s.filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" || $0 == "_" }
        let t = f.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "_")
        return t.isEmpty ? "kayit" : String(t.prefix(40))
    }

    func start(_ c: Channel, minutes: Int, title: String = "") {
        guard job(for: c.url) == nil, let src = URL(string: c.url) else { return }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd_HH-mm"
        var name = "\(Recorder.safe(c.name))_\(df.string(from: Date()))"
        if !title.isEmpty { name += "_" + Recorder.safe(title) }
        let file = Recorder.folder.appendingPathComponent(name + ".ts")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let job = Job(url: c.url, name: c.name, file: file, startedAt: Date(),
                      endAt: minutes > 0 ? Date().addingTimeInterval(Double(minutes) * 60) : nil)
        jobs.append(job)
        let id = job.id
        var headers = ["User-Agent": c.userAgent.isEmpty ? Net.defaultUA : c.userAgent]
        if !c.referrer.isEmpty { headers["Referer"] = c.referrer }
        let writer = RecWriter(file: file, headers: headers, endAt: job.endAt) { [weak self] bytes in
            Task { @MainActor in self?.update(id, bytes) }
        }
        tasks[id] = Task.detached(priority: .utility) { [weak self] in
            await writer.run(src)
            await self?.finished(id)
        }
    }

    func stop(_ url: String) {
        for j in jobs where j.url == url { tasks[j.id]?.cancel() }
    }

    private func update(_ id: UUID, _ bytes: Int64) {
        if let i = jobs.firstIndex(where: { $0.id == id }) { jobs[i].bytes = bytes }
    }

    private func finished(_ id: UUID) {
        tasks[id] = nil
        jobs.removeAll { $0.id == id }
    }
}

/// Does the downloading off the main thread.
final class RecWriter {
    private let file: URL
    private let headers: [String: String]
    private let endAt: Date?
    private let progress: @Sendable (Int64) -> Void
    private var handle: FileHandle?
    private var bytes: Int64 = 0
    private var lastReport = Date.distantPast
    private let lock = NSLock()

    init(file: URL, headers: [String: String], endAt: Date?, progress: @escaping @Sendable (Int64) -> Void) {
        self.file = file
        self.headers = headers
        self.endAt = endAt
        self.progress = progress
    }

    private var timeUp: Bool {
        if Task.isCancelled { return true }
        if let endAt, Date() >= endAt { return true }
        return false
    }

    func run(_ src: URL) async {
        handle = try? FileHandle(forWritingTo: file)
        var fails = 0
        var playlist = src.path.lowercased().hasSuffix(".m3u8") || src.path.lowercased().hasSuffix(".m3u")
        while !timeUp {
            do {
                if playlist { try await hls(src) } else { playlist = try await stream(src) }
                fails = 0
            } catch {
                fails += 1
                if fails > 30 { break }
            }
            if !timeUp { try? await Task.sleep(nanoseconds: 2_000_000_000) }
        }
        try? handle?.close()
        if bytes < 1024 { try? FileManager.default.removeItem(at: file) }
        progress(bytes)
    }

    private func request(_ u: URL) -> URLRequest {
        var r = URLRequest(url: u)
        r.timeoutInterval = 20
        r.cachePolicy = .reloadIgnoringLocalCacheData
        for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        return r
    }

    private func write(_ d: Data) {
        lock.lock()
        handle?.write(d)
        bytes += Int64(d.count)
        let report = Date().timeIntervalSince(lastReport) > 1
        if report { lastReport = Date() }
        let b = bytes
        lock.unlock()
        if report { progress(b) }
    }

    private func get(_ u: URL) async throws -> Data {
        let (data, resp) = try await URLSession.shared.data(for: request(u))
        if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) { throw URLError(.badServerResponse) }
        return data
    }

    // MARK: MPEG-TS / plain stream

    private final class StreamDelegate: NSObject, URLSessionDataDelegate {
        let onData: (Data) -> Void
        var playlist = false
        var cont: CheckedContinuation<Void, Error>?
        init(onData: @escaping (Data) -> Void) { self.onData = onData }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
            if let h = response as? HTTPURLResponse, !(200..<300).contains(h.statusCode) { completionHandler(.cancel); return }
            if (response.mimeType ?? "").lowercased().contains("mpegurl") { playlist = true; completionHandler(.cancel); return }
            completionHandler(.allow)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) { onData(data) }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error, !playlist { cont?.resume(throwing: error) } else { cont?.resume() }
            cont = nil
        }
    }

    /// Returns true when the address turned out to be an HLS playlist.
    private func stream(_ u: URL) async throws -> Bool {
        let d = StreamDelegate { [weak self] data in self?.write(data) }
        let session = URLSession(configuration: .default, delegate: d, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: request(u))
        if let endAt {
            DispatchQueue.global().asyncAfter(deadline: .now() + max(0, endAt.timeIntervalSinceNow)) { task.cancel() }
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                d.cont = c
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
        return d.playlist
    }

    // MARK: HLS

    private struct Segment { let url: URL; let seq: Int; let key: (uri: URL, iv: Data?)?; let map: URL? }
    private struct MediaList { var master: URL?; var segments: [Segment] = []; var target: Double = 6; var ended = false }

    private static func hex(_ s: String) -> Data? {
        var str = s
        if str.count % 2 == 1 { str = "0" + str }
        var out = Data()
        var i = str.startIndex
        while i < str.endIndex {
            let j = str.index(i, offsetBy: 2)
            guard let b = UInt8(str[i..<j], radix: 16) else { return nil }
            out.append(b)
            i = j
        }
        if out.count < 16 { out = Data(repeating: 0, count: 16 - out.count) + out }
        return out.suffix(16)
    }

    private static func attr(_ name: String, in line: String) -> String? {
        guard let r = line.range(of: name + "=") else { return nil }
        var rest = line[r.upperBound...]
        if rest.hasPrefix("\"") {
            rest = rest.dropFirst()
            return rest.firstIndex(of: "\"").map { String(rest[..<$0]) }
        }
        return String(rest.prefix { $0 != "," })
    }

    private static func parse(_ text: String, base: URL) -> MediaList {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var out = MediaList()
        if lines.contains(where: { $0.hasPrefix("#EXT-X-STREAM-INF") }) {
            var best = -1
            for (i, l) in lines.enumerated() where l.hasPrefix("#EXT-X-STREAM-INF") {
                let bw = Int(attr("BANDWIDTH", in: l) ?? "") ?? 0
                if let uri = lines[(i + 1)...].first(where: { !$0.hasPrefix("#") }), bw > best, let u = URL(string: uri, relativeTo: base) {
                    best = bw
                    out.master = u.absoluteURL
                }
            }
            return out
        }
        var seq = 0
        var key: (uri: URL, iv: Data?)?
        var map: URL?
        for l in lines {
            if l.hasPrefix("#EXT-X-MEDIA-SEQUENCE:") { seq = Int(l.dropFirst(22)) ?? 0 }
            else if l.hasPrefix("#EXT-X-TARGETDURATION:") { out.target = Double(l.dropFirst(22)) ?? 6 }
            else if l.hasPrefix("#EXT-X-ENDLIST") { out.ended = true }
            else if l.hasPrefix("#EXT-X-MAP:") { map = attr("URI", in: l).flatMap { URL(string: $0, relativeTo: base)?.absoluteURL } }
            else if l.hasPrefix("#EXT-X-KEY:") {
                if attr("METHOD", in: l) == "AES-128", let u = attr("URI", in: l).flatMap({ URL(string: $0, relativeTo: base)?.absoluteURL }) {
                    let iv = attr("IV", in: l).flatMap { hex(String($0.dropFirst(2))) }
                    key = (u, iv)
                } else { key = nil }
            } else if !l.hasPrefix("#"), let u = URL(string: l, relativeTo: base)?.absoluteURL {
                out.segments.append(Segment(url: u, seq: seq + out.segments.count, key: key, map: map))
            }
        }
        return out
    }

    private static func decrypt(_ data: Data, key: Data, iv: Data) -> Data? {
        var out = Data(count: data.count + kCCBlockSizeAES128)
        let outCount = out.count
        var moved = 0
        let status = out.withUnsafeMutableBytes { o in
            data.withUnsafeBytes { d in
                key.withUnsafeBytes { k in
                    iv.withUnsafeBytes { i in
                        CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                                k.baseAddress, key.count, i.baseAddress, d.baseAddress, data.count, o.baseAddress, outCount, &moved)
                    }
                }
            }
        }
        guard status == CCCryptorStatus(kCCSuccess) else { return nil }
        return out.prefix(moved)
    }

    private func hls(_ start: URL) async throws {
        var url = start
        var last = -1
        var wroteMap: URL?
        var keys: [URL: Data] = [:]
        while !timeUp {
            let (data, resp) = try await URLSession.shared.data(for: request(url))
            if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) { throw URLError(.badServerResponse) }
            let list = RecWriter.parse(String(decoding: data, as: UTF8.self), base: resp.url ?? url)
            if let m = list.master { url = m; continue }
            let fresh = list.segments.filter { $0.seq > last }
            // First round: only the newest segments, so the recording starts "now".
            let todo = last < 0 ? Array(fresh.suffix(3)) : fresh
            for s in todo {
                if timeUp { break }
                if let m = s.map, m != wroteMap { write(try await get(m)); wroteMap = m }
                var seg = try await get(s.url)
                if let k = s.key {
                    let kd: Data
                    if let cached = keys[k.uri] { kd = cached } else { kd = try await get(k.uri); keys[k.uri] = kd }
                    var iv = Data(repeating: 0, count: 16)
                    if let given = k.iv { iv = given } else {
                        let n = UInt32(truncatingIfNeeded: s.seq)
                        iv[12] = UInt8(n >> 24 & 0xff); iv[13] = UInt8(n >> 16 & 0xff); iv[14] = UInt8(n >> 8 & 0xff); iv[15] = UInt8(n & 0xff)
                    }
                    seg = RecWriter.decrypt(seg, key: kd, iv: iv) ?? seg
                }
                write(seg)
                last = s.seq
            }
            if list.ended { break }
            try await Task.sleep(nanoseconds: UInt64(max(1.0, list.target / 2) * 1_000_000_000))
        }
    }
}
