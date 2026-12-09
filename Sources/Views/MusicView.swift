import SwiftUI
import WebKit

/// 2.6 Müzik: YouTube Music'in resmi sayfası uygulamanın içinde. Kendi arama kutumuz ve tür düğmeleri
/// music.youtube.com aramasını açar; şarkılar sayfada çalar (reklamlarıyla), uygulamadan çıkılmaz.
final class MusicWeb: ObservableObject {
    let web: WKWebView
    init() {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        web = WKWebView(frame: .zero, configuration: cfg)
        web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false
        web.backgroundColor = .black
        web.load(URLRequest(url: URL(string: "https://music.youtube.com/")!))
    }
    func search(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        var c = URLComponents(string: t.isEmpty ? "https://music.youtube.com/" : "https://music.youtube.com/search")!
        if !t.isEmpty { c.queryItems = [URLQueryItem(name: "q", value: t)] }
        if let u = c.url { web.load(URLRequest(url: u)) }
    }
}

private struct WebBox: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

struct MusicView: View {
    @StateObject private var music = MusicWeb()
    @State private var query = ""
    @Environment(\.hk) private var hk
    private let chips = ["Türkçe Pop", "Arabesk", "Türkçe Rock", "Türkçe Rap", "Slow", "Türk Halk Müziği", "Türk Sanat Müziği", "Yabancı Pop"]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(hk.dim)
                    TextField("Şarkı, sanatçı ya da albüm ara…", text: $query)
                        .submitLabel(.search).onSubmit { music.search(query) }
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                }
                .padding(10).background(RoundedRectangle(cornerRadius: 12).fill(hk.card))
                Button { music.search(query) } label: { Text("Ara").font(hk.f(15, .bold)) }.foregroundColor(hk.accent)
            }
            .padding(.horizontal, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(chips, id: \.self) { c in
                        Button { query = c; music.search(c) } label: {
                            Text(c).font(hk.f(13, .semibold)).foregroundColor(.white)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Capsule().fill(hk.accent.opacity(0.14)))
                                .overlay(Capsule().stroke(hk.accent.opacity(0.5), lineWidth: 1))
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
            WebBox(web: music.web).ignoresSafeArea(edges: .bottom)
        }
        .padding(.top, 6)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Müzik")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { if music.web.canGoBack { music.web.goBack() } } label: { Image(systemName: "chevron.left") }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { query = ""; music.search("") } label: { Image(systemName: "house") }
            }
        }
    }
}
