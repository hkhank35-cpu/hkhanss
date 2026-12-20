import SwiftUI

/// Opens players from anywhere.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var play: PlayRequest?
    @Published var radioOpen = false
    @Published var tab = 0

    /// Play `list[index]`: radios open the radio screen, everything else the video player.
    func open(_ list: [Channel], _ index: Int) {
        guard list.indices.contains(index) else { return }
        let c = list[index]
        if c.kind == .radio {
            RadioModel.shared.start(list.filter { $0.kind == .radio }, at: list.filter { $0.kind == .radio }.firstIndex(of: c) ?? 0)
            radioOpen = true
        } else {
            if RadioModel.shared.playing { RadioModel.shared.stop() }
            play = PlayRequest(list: list, index: index)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @StateObject private var router = Router.shared
    @ObservedObject private var radio = RadioModel.shared
    @Environment(\.hk) private var hk
    @Environment(\.openURL) private var openURL
    @State private var announcement: Announcement?
    @State private var gate: String?

    var body: some View {
        Group {
            if store.playlists.isEmpty {
                NavigationStack { WelcomeView() }
            } else {
                tabs
            }
        }
        .environmentObject(router)
        .fullScreenCover(item: $router.play) { req in
            PlayerView(request: req)
                .environmentObject(store)
                .environment(\.hk, hk)
        }
        .fullScreenCover(isPresented: $router.radioOpen) {
            RadioView().environmentObject(store).environment(\.hk, hk)
        }
        .task {
            if store.channels.isEmpty && !store.playlists.isEmpty { await store.refresh() }
        }
        .task { await checkRemote() }
        .alert(announcementTitle, isPresented: Binding(get: { announcement != nil }, set: { if !$0 { announcement = nil } }), presenting: announcement) { a in
            if !a.url.isEmpty, let u = URL(string: a.url) { Button("Aç") { openURL(u) } }
            Button("Tamam", role: .cancel) {}
        } message: { a in
            Text(a.text)
        }
        .overlay { if let gate { gateView(gate) } }
    }

    // MARK: Yönetim paneli: engelli cihaz, zorunlu güncelleme, duyurular

    private var announcementTitle: String {
        guard let a = announcement else { return "" }
        let ic = a.level == "warn" ? "⚠️ " : a.level == "promo" ? "🎁 " : "📣 "
        return ic + a.title
    }

    @MainActor
    private func checkRemote() async {
        let rc = RemoteConfig.shared
        await rc.refresh()
        if rc.blocked {
            gate = "Bu cihaz yönetici tarafından devre dışı bırakıldı.\nCihaz kimliği: \(RemoteConfig.deviceId)"
            return
        }
        if let min = rc.needsUpdate {
            gate = "Bu sürüm artık desteklenmiyor. Lütfen en az \(min) sürümünü kurun."
            return
        }
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        announcement = rc.nextAnnouncement()
    }

    private func gateView(_ text: String) -> some View {
        ZStack {
            hk.bg.ignoresSafeArea()
            VStack(spacing: 20) {
                Image("Emblem").resizable().scaledToFit().frame(width: 120, height: 120)
                Text(text).font(hk.f(17, .semibold)).foregroundColor(.white).multilineTextAlignment(.center)
                if RemoteConfig.shared.needsUpdate != nil, let u = URL(string: "https://github.com/hkhank35-cpu/hkhanss/releases") {
                    GradientButton(title: "Yeni sürümü indir", icon: "arrow.down.circle.fill") { openURL(u) }
                }
            }
            .padding(30)
        }
    }

    private var tabs: some View {
        TabView(selection: $router.tab) {
            NavigationStack { HomeView() }
                .tabItem { Label("Giriş", systemImage: "house.fill") }.tag(0)
            NavigationStack { LiveView(kind: .live) }
                .tabItem { Label("TV", systemImage: "tv.fill") }.tag(1)
            NavigationStack { PosterGridView(kind: .movie) }
                .tabItem { Label("Film", systemImage: "film.fill") }.tag(2)
            NavigationStack { PosterGridView(kind: .series) }
                .tabItem { Label("Dizi", systemImage: "play.rectangle.on.rectangle.fill") }.tag(3)
            // v1.9: Katalog (IMDb + Eklentiler) sekmesi kaldırıldı; yerine Radyo.
            NavigationStack { LiveView(kind: .radio) }
                .tabItem { Label("Radyo", systemImage: "radio.fill") }.tag(4)
            // 2.6: Müzik (YouTube Music, uygulama içinde).
            NavigationStack { MusicView() }
                .tabItem { Label("Müzik", systemImage: "music.note") }.tag(5)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if radio.current != nil && !router.radioOpen { miniRadio.padding(.bottom, 54) }
        }
        .onAppear {
            let a = UITabBarAppearance()
            a.configureWithOpaqueBackground()
            a.backgroundColor = UIColor(hk.bg)
            UITabBar.appearance().standardAppearance = a
            UITabBar.appearance().scrollEdgeAppearance = a
        }
    }

    /// Small "now playing" bar while the radio plays in the background.
    private var miniRadio: some View {
        HStack(spacing: 12) {
            RemoteImage(url: radio.current?.logo ?? "", fit: .fit, placeholder: "radio")
                .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(radio.current?.name ?? "").font(hk.f(14, .bold)).foregroundColor(.white).lineLimit(1)
                if !radio.song.isEmpty { Text(radio.song).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(1) }
            }
            Spacer()
            Button { radio.toggle() } label: { Image(systemName: radio.playing ? "pause.fill" : "play.fill").font(.system(size: 20)) }
            Button { radio.stop() } label: { Image(systemName: "xmark").font(.system(size: 16, weight: .bold)) }
        }
        .foregroundColor(.white)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16).fill(hk.card).shadow(radius: 10))
        .padding(.horizontal, 12)
        .onTapGesture { router.radioOpen = true }
    }
}

/// Shown until the first list is added.
struct WelcomeView: View {
    @Environment(\.hk) private var hk
    @State private var adding = false
    var body: some View {
        ZStack {
            hk.bg.ignoresSafeArea()
            RadialGradient(colors: [hk.accent.opacity(0.25), .clear], center: .top, startRadius: 10, endRadius: 420).ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Image("Emblem").resizable().scaledToFit().frame(width: 170, height: 170)
                    .shadow(color: Color(red: 0.91, green: 0.78, blue: 0.43).opacity(0.35), radius: 24)
                Text("GÖKTÜRKSS").font(.system(size: 36, weight: .bold, design: .serif))
                    .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.95, blue: 0.75), Color(red: 0.89, green: 0.73, blue: 0.35), Color(red: 0.61, green: 0.42, blue: 0.1)], startPoint: .top, endPoint: .bottom))
                Text("IPTV PLAYER").font(hk.f(14, .semibold)).tracking(6).foregroundColor(hk.dim)
                Text("Başlamak için M3U listenizi veya Xtream hesabınızı ekleyin.")
                    .font(hk.f(16)).foregroundColor(hk.dim).multilineTextAlignment(.center)
                Spacer()
                GradientButton(title: "Liste Ekle", icon: "plus") { adding = true }
                NavigationLink { LiveView(kind: .radio) } label: {
                    Label("341 Türk Radyosunu Dinle", systemImage: "radio.fill").font(hk.f(16, .semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.25)))
                }
            }
            .padding(28)
        }
        .sheet(isPresented: $adding) { AddPlaylistView() }
    }
}
