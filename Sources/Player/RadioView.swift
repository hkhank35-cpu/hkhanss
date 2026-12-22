import SwiftUI
import AVFoundation
import MediaPlayer

/// Background-capable radio player: ICY "now playing" title, iTunes cover art, lock screen controls.
@MainActor
final class RadioModel: NSObject, ObservableObject, AVPlayerItemMetadataOutputPushDelegate {
    static let shared = RadioModel()

    let player = AVPlayer()
    @Published var list: [Channel] = []
    @Published var index = 0
    @Published var song = ""
    @Published var cover: URL?
    @Published var playing = false
    @Published var history: [String] = UserDefaults.standard.stringArray(forKey: "radio_history") ?? []
    private var statusObs: NSKeyValueObservation?
    private var coverTask: Task<Void, Never>?

    var current: Channel? { list.indices.contains(index) ? list[index] : nil }

    override init() {
        super.init()
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.player.play() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.player.pause() }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.step(1) }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.step(-1) }; return .success }
        statusObs = player.observe(\.timeControlStatus) { [weak self] p, _ in
            let on = p.timeControlStatus != .paused
            Task { @MainActor in self?.playing = on; self?.updateNowPlaying() }
        }
    }

    func start(_ list: [Channel], at i: Int) {
        self.list = list
        index = i
        play()
    }

    func play() {
        guard let c = current, let asset = PlayerModel.asset(for: c) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        song = ""
        cover = nil
        let item = AVPlayerItem(asset: asset)
        let out = AVPlayerItemMetadataOutput(identifiers: nil)
        out.setDelegate(self, queue: .main)
        item.add(out)
        player.replaceCurrentItem(with: item)
        player.play()
        Store.shared.played(c)
        updateNowPlaying()
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        list = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func toggle() { playing ? player.pause() : player.play() }

    func step(_ by: Int) {
        guard !list.isEmpty else { return }
        index = (index + by + list.count) % list.count
        play()
    }

    nonisolated func metadataOutput(_ output: AVPlayerItemMetadataOutput, didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup], from track: AVPlayerItemTrack?) {
        let title = groups.flatMap(\.items).compactMap { item -> String? in
            if let s = item.stringValue, !s.trimmed.isEmpty { return s.trimmed }
            return nil
        }.first
        guard let title else { return }
        Task { @MainActor in self.onSong(title) }
    }

    private func onSong(_ raw: String) {
        let t = raw.replacingOccurrences(of: "StreamTitle=", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "'\"; "))
        guard t.count > 2, t != song else { return }
        song = t
        history.removeAll { $0 == t }
        history.insert(t, at: 0)
        if history.count > 60 { history.removeLast(history.count - 60) }
        UserDefaults.standard.set(history, forKey: "radio_history")
        updateNowPlaying()
        coverTask?.cancel()
        coverTask = Task {
            let url = await RadioModel.itunesCover(t)
            if !Task.isCancelled { cover = url; updateNowPlaying() }
        }
    }

    /// iTunes search artwork, enlarged from 100x100 to 600x600.
    nonisolated static func itunesCover(_ title: String) async -> URL? {
        var q = URLComponents(string: "https://itunes.apple.com/search")!
        q.queryItems = [URLQueryItem(name: "term", value: title), URLQueryItem(name: "media", value: "music"),
                        URLQueryItem(name: "entity", value: "song"), URLQueryItem(name: "limit", value: "1")]
        guard let u = q.url, let res = try? await URLSession.shared.data(from: u),
              let root = try? JSONSerialization.jsonObject(with: res.0) as? [String: Any],
              let r = (root["results"] as? [[String: Any]])?.first,
              let art = r["artworkUrl100"] as? String else { return nil }
        return URL(string: art.replacingOccurrences(of: "100x100bb", with: "600x600bb"))
    }

    private func updateNowPlaying() {
        guard let c = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.isEmpty ? c.name : song,
            MPMediaItemPropertyArtist: c.name,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
        ]
        let art = cover ?? URL(string: c.logo)
        if let art {
            let existing = MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyArtwork]
            if let existing { info[MPMediaItemPropertyArtwork] = existing }
            Task.detached {
                guard let res = try? await URLSession.shared.data(from: art), let img = UIImage(data: res.0) else { return }
                let artwork = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
                await MainActor.run {
                    var i = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                    i[MPMediaItemPropertyArtwork] = artwork
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = i
                }
            }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

struct RadioView: View {
    @ObservedObject var radio = RadioModel.shared
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hk) private var hk
    @State private var showHistory = false

    var body: some View {
        ZStack {
            // 2.16 Aurora Premium: gece göğü, kuzey ışıkları, dönen spektrum.
            AuroraView(playing: radio.playing, ring: 118)
            LinearGradient(colors: [.clear, .clear, Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()

            if let c = radio.current {
                VStack(spacing: 22) {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "chevron.down").font(.system(size: 20, weight: .bold)) }
                        Spacer()
                        Text("RADYO").font(hk.f(13, .bold)).tracking(2).foregroundColor(hk.dim)
                        Spacer()
                        Button { showHistory = true } label: { Image(systemName: "clock.arrow.circlepath").font(.system(size: 20)) }
                    }
                    .foregroundColor(.white)

                    Spacer(minLength: 0)
                    ZStack {
                        Circle().fill(RadialGradient(colors: [Color(hex: 0x1B1F2E), Color(hex: 0x0B0D16)], center: .center, startRadius: 0, endRadius: 110))
                        if let cover = radio.cover {
                            AsyncImage(url: cover) { $0.resizable().scaledToFill() } placeholder: { ProgressView() }
                        } else {
                            RemoteImage(url: c.logo, fit: .fit, placeholder: "radio").padding(34)
                        }
                    }
                    .frame(width: 210, height: 210)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color(hex: 0xE9C063), lineWidth: 4))
                    .shadow(color: Color(red: 0.47, green: 0.55, blue: 1).opacity(0.5), radius: 34)
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)

                    VStack(spacing: 8) {
                        Text(radio.song.isEmpty ? c.name : radio.song)
                            .font(hk.f(22, .bold)).foregroundColor(.white).multilineTextAlignment(.center).lineLimit(3)
                        Text(radio.song.isEmpty ? c.group : c.name)
                            .font(hk.f(15)).foregroundColor(hk.dim)
                    }
                    .frame(maxWidth: .infinity)

                    HStack(spacing: 44) {
                        Button { radio.step(-1) } label: { Image(systemName: "backward.fill").font(.system(size: 28)) }
                        Button { radio.toggle() } label: {
                            Image(systemName: radio.playing ? "pause.fill" : "play.fill").font(.system(size: 34, weight: .bold))
                                .frame(width: 84, height: 84).background(Circle().fill(hk.gradient))
                        }
                        Button { radio.step(1) } label: { Image(systemName: "forward.fill").font(.system(size: 28)) }
                    }
                    .foregroundColor(.white)

                    HStack(spacing: 28) {
                        Button { store.toggleFavorite(c) } label: {
                            Label("Favori", systemImage: store.isFavorite(c) ? "heart.fill" : "heart")
                        }
                        AirPlayButton().frame(width: 36, height: 36)
                        Button { radio.stop(); dismiss() } label: { Label("Kapat", systemImage: "stop.fill") }
                    }
                    .font(hk.f(14, .bold)).foregroundColor(hk.dim)
                    Spacer(minLength: 0)
                }
                .padding(24)
            }
        }
        .sheet(isPresented: $showHistory) {
            NavigationStack {
                List {
                    if radio.history.isEmpty { Text("Henüz şarkı yok").foregroundColor(hk.dim) }
                    ForEach(radio.history, id: \.self) { Text($0) }
                }
                .navigationTitle("Çalan Şarkılar")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Kapat") { showHistory = false } }
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Temizle") { radio.history = []; UserDefaults.standard.removeObject(forKey: "radio_history") }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}
