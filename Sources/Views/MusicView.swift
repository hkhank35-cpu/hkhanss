import SwiftUI
import WebKit

/// Müzik.
/// 2.7 hızlı mod (YouTube API anahtarı varsa): arama sonuçları uygulamanın kendi listesinde, seçilen
/// şarkı resmi YouTube gömülü oynatıcısında çalar (tüm site yüklenmez), bitince sıradaki çalar.
/// Anahtar yoksa / "Site" ile: music.youtube.com uygulama içinde (2.6 gibi).
struct YtSong: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let channel: String
    let thumb: String
}

enum YtSearchError: Error { case quota, key(String), net }

enum YtMusicAPI {
    private static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
    }

    /// Sonuçlar 7 gün UserDefaults'ta: aynı arama günlük hakkı harcamaz.
    static func search(_ q: String, key: String) async throws -> [YtSong] {
        let ck = "yt_q_" + q.lowercased()
        if let d = UserDefaults.standard.data(forKey: ck),
           let c = try? JSONDecoder().decode(Cached.self, from: d), Date().timeIntervalSince1970 - c.t < 7 * 86400 { return c.items }
        var u = URLComponents(string: "https://www.googleapis.com/youtube/v3/search")!
        u.queryItems = [
            .init(name: "part", value: "snippet"), .init(name: "type", value: "video"),
            .init(name: "videoEmbeddable", value: "true"), .init(name: "videoSyndicated", value: "true"),
            .init(name: "videoCategoryId", value: "10"), .init(name: "maxResults", value: "30"),
            .init(name: "regionCode", value: "TR"), .init(name: "relevanceLanguage", value: "tr"),
            .init(name: "q", value: q), .init(name: "key", value: key),
        ]
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(from: u.url!) } catch { throw YtSearchError.net }
        let body = String(data: data, encoding: .utf8) ?? ""
        if let h = resp as? HTTPURLResponse, h.statusCode != 200 {
            if body.contains("quotaExceeded") || body.contains("dailyLimitExceeded") { throw YtSearchError.quota }
            let msg = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]).flatMap { ($0["error"] as? [String: Any])?["message"] as? String } ?? "HTTP \(h.statusCode)"
            throw YtSearchError.key(msg)
        }
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let items = (root?["items"] as? [[String: Any]] ?? []).compactMap { o -> YtSong? in
            guard let vid = (o["id"] as? [String: Any])?["videoId"] as? String, let sn = o["snippet"] as? [String: Any] else { return nil }
            let th = sn["thumbnails"] as? [String: Any]
            let thumb = ((th?["medium"] ?? th?["default"]) as? [String: Any])?["url"] as? String ?? ""
            return YtSong(id: vid, title: unescape(sn["title"] as? String ?? ""), channel: unescape(sn["channelTitle"] as? String ?? ""), thumb: thumb)
        }
        if let d = try? JSONEncoder().encode(Cached(t: Date().timeIntervalSince1970, items: items)) { UserDefaults.standard.set(d, forKey: ck) }
        return items
    }

    private struct Cached: Codable { let t: TimeInterval; let items: [YtSong] }
}

final class MusicWeb: NSObject, ObservableObject, WKScriptMessageHandler {
    let site: WKWebView
    let player: WKWebView
    @Published var songs: [YtSong] = []
    @Published var current = -1
    @Published var status = "⚡ Hızlı mod: arayın, şarkıya dokunun."
    private var playerReady = false

    override init() {
        let c1 = WKWebViewConfiguration()
        c1.allowsInlineMediaPlayback = true
        c1.mediaTypesRequiringUserActionForPlayback = []
        site = WKWebView(frame: .zero, configuration: c1)
        site.allowsBackForwardNavigationGestures = true
        site.isOpaque = false; site.backgroundColor = .black
        let c2 = WKWebViewConfiguration()
        c2.allowsInlineMediaPlayback = true
        c2.mediaTypesRequiringUserActionForPlayback = []
        let uc = WKUserContentController()
        c2.userContentController = uc
        player = WKWebView(frame: .zero, configuration: c2)
        player.isOpaque = false; player.backgroundColor = .black
        player.scrollView.isScrollEnabled = false
        super.init()
        uc.add(self, name: "hk")
    }

    func loadSite(_ q: String = "") {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        var c = URLComponents(string: t.isEmpty ? "https://music.youtube.com/" : "https://music.youtube.com/search")!
        if !t.isEmpty { c.queryItems = [URLQueryItem(name: "q", value: t)] }
        if let u = c.url { site.load(URLRequest(url: u)) }
    }

    @MainActor
    func search(_ q: String, key: String) async {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        status = "Aranıyor…"
        do {
            let r = try await YtMusicAPI.search(t, key: key)
            songs = r; current = -1
            status = r.isEmpty ? "Sonuç bulunamadı." : "\"\(t)\" · \(r.count) şarkı"
        } catch YtSearchError.quota {
            status = "Bugünkü arama hakkı doldu (anahtar başına günde ~100 arama). Yarın yenilenir; önceki aramalar yine açılır."
        } catch YtSearchError.key(let m) {
            status = "Anahtar çalışmadı: \(m)"
        } catch {
            status = "Bağlantı hatası, tekrar deneyin."
        }
    }

    func play(_ i: Int) {
        guard songs.indices.contains(i) else { return }
        current = i
        let id = songs[i].id
        if playerReady { player.evaluateJavaScript("load('\(id)')") }
        else { player.loadHTMLString(html(id), baseURL: URL(string: "https://com.hkhaanns.ios")) }
    }

    func stopPlayer() { playerReady = false; player.loadHTMLString("<html><body style='background:#000'></body></html>", baseURL: nil) }

    func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
        let m = message.body as? String ?? ""
        DispatchQueue.main.async {
            switch m {
            case "ready": self.playerReady = true
            case "ended", "failed": self.play(self.current + 1)
            default: break
            }
        }
    }

    /// Resmi YouTube IFrame oynatıcısı; uygulama kimliği (https://paket) referer olarak gider.
    private func html(_ id: String) -> String {
        """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}#p,iframe{width:100%;height:100%;border:0}</style></head>
        <body><div id="p"></div>
        <script src="https://www.youtube.com/iframe_api"></script>
        <script>
        var player; function post(m){window.webkit.messageHandlers.hk.postMessage(m);}
        function onYouTubeIframeAPIReady(){player=new YT.Player('p',{videoId:'\(id)',
          playerVars:{autoplay:1,playsinline:1,rel:0,modestbranding:1,origin:'https://com.hkhaanns.ios'},
          events:{onReady:function(e){e.target.playVideo();post('ready');},
                  onStateChange:function(e){if(e.data===0)post('ended');},
                  onError:function(e){post('failed');}}});}
        function load(v){player.loadVideoById(v);}
        </script></body></html>
        """
    }
}

private struct WebBox: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

struct MusicView: View {
    @StateObject private var music = MusicWeb()
    @AppStorage("ytKey") private var ytKey = "AIzaSyDeYbZj1quO8P4AwOWdLpFPe74ZKn9J_xI"
    @State private var query = ""
    @State private var siteMode = false
    @State private var askKey = false
    @State private var keyDraft = ""
    @Environment(\.hk) private var hk
    private let chips = ["Türkçe Pop", "Arabesk", "Türkçe Rock", "Türkçe Rap", "Slow", "Türk Halk Müziği", "Türk Sanat Müziği", "Yabancı Pop"]

    private var fast: Bool { !ytKey.isEmpty && !siteMode }

    private func go(_ q: String) {
        if fast { Task { await music.search(q, key: ytKey) } }
        else { music.loadSite(q) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(hk.dim)
                    TextField("Şarkı, sanatçı ya da albüm ara…", text: $query)
                        .submitLabel(.search).onSubmit { go(query) }
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                }
                .padding(10).background(RoundedRectangle(cornerRadius: 12).fill(hk.card))
                Button { go(query) } label: { Text("Ara").font(hk.f(15, .bold)) }.foregroundColor(hk.accent)
            }
            .padding(.horizontal, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(chips, id: \.self) { c in
                        Button { query = c; go(c) } label: {
                            Text(c).font(hk.f(13, .semibold)).foregroundColor(.white)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Capsule().fill(hk.accent.opacity(0.14)))
                                .overlay(Capsule().stroke(hk.accent.opacity(0.5), lineWidth: 1))
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
            if fast {
                WebBox(web: music.player).aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14)).padding(.horizontal, 12)
                    .opacity(music.current >= 0 ? 1 : 0.35)
                if music.songs.indices.contains(music.current) {
                    HStack {
                        Text("♪ " + music.songs[music.current].title).hkTitle(15, lines: 2).foregroundColor(.white)
                        Spacer()
                        Button { music.play(music.current - 1) } label: { Image(systemName: "backward.fill") }
                        Button { music.play(music.current + 1) } label: { Image(systemName: "forward.fill") }.padding(.leading, 12)
                    }
                    .foregroundColor(hk.accent).padding(.horizontal, 14)
                }
                Text(music.status).font(hk.f(13)).foregroundColor(hk.dim).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14)
                List {
                    ForEach(Array(music.songs.enumerated()), id: \.element.id) { i, s in
                        Button { music.play(i) } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: URL(string: s.thumb)) { img in img.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.06) }
                                    .frame(width: 96, height: 54).clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(s.title).font(hk.f(14, .bold)).foregroundColor(i == music.current ? hk.accent : .white).lineLimit(2)
                                    Text(s.channel).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(1)
                                }
                            }
                        }
                        .listRowBackground(i == music.current ? hk.accent.opacity(0.12) : Color.clear)
                    }
                }
                .listStyle(.plain).scrollContentBackground(.hidden)
            } else {
                WebBox(web: music.site).ignoresSafeArea(edges: .bottom)
            }
        }
        .padding(.top, 6)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Müzik")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { keyDraft = ytKey; askKey = true } label: { Image(systemName: "key.fill") }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    if ytKey.isEmpty { keyDraft = ""; askKey = true; return }
                    siteMode.toggle()
                    if siteMode { music.stopPlayer(); music.loadSite() }
                } label: { Image(systemName: siteMode ? "bolt.fill" : "globe") }
            }
        }
        .alert("YouTube API anahtarı (hızlı mod)", isPresented: $askKey) {
            TextField("AIza…", text: $keyDraft).autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("Kaydet") {
                ytKey = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                if !ytKey.isEmpty { siteMode = false; go(query.isEmpty ? "Türkçe Pop 2026" : query) }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Ücretsiz, bir kez yapılır: console.cloud.google.com › yeni proje › API'ler ve Hizmetler › Kitaplık › \"YouTube Data API v3\" Etkinleştir › Kimlik bilgileri › API anahtarı oluştur. AIza… ile başlayan anahtarı yapıştırın. Uygulama kısıtlaması koymayın.")
        }
        .task {
            if ytKey.isEmpty { music.loadSite() }
            else if music.songs.isEmpty { await music.search("Türkçe Pop 2026", key: ytKey) }
        }
    }
}
