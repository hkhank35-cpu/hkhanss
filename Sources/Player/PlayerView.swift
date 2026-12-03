import SwiftUI
import AVKit
import AVFoundation

/// What to play: one item plus the list it came from (for channel zapping / next episode).
struct PlayRequest: Identifiable {
    let id = UUID()
    let list: [Channel]
    var index: Int
    var channel: Channel { list[index] }
}

@MainActor
final class PlayerModel: NSObject, ObservableObject {
    let player = AVPlayer()
    @Published var playing = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var buffering = true
    @Published var error: String?
    @Published var videoSize: CGSize = .zero
    private var timeObserver: Any?
    private var itemObservers: [NSKeyValueObservation] = []
    private var current: Channel?
    private var saveTick = 0
    private var endObserver: NSObjectProtocol?
    /// Called when a film/episode reaches its end (auto next episode).
    var onEnded: (() -> Void)?

    override init() {
        super.init()
        player.automaticallyWaitsToMinimizeStalling = true
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] t in
            Task { @MainActor in self?.tick(t) }
        }
    }

    func cleanup() {
        save()
        Store.shared.flushProgress()
        player.pause()
        player.replaceCurrentItem(with: nil)
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        itemObservers = []
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        onEnded = nil
    }

    static func asset(for c: Channel) -> AVURLAsset? {
        guard let url = URL(string: c.url) else { return nil }
        var headers = ["User-Agent": c.userAgent.isEmpty ? Net.defaultUA : c.userAgent]
        if !c.referrer.isEmpty { headers["Referer"] = c.referrer }
        return AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
    }

    func play(_ c: Channel) {
        save()
        current = c
        error = nil
        buffering = true
        position = 0
        duration = 0
        guard let asset = PlayerModel.asset(for: c) else { error = "Geçersiz yayın adresi"; return }
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = c.kind == .live ? 4 : 0
        itemObservers = [
            item.observe(\.status) { [weak self] it, _ in
                let status = it.status
                let err = it.error
                Task { @MainActor in
                    guard let self else { return }
                    if status == .failed {
                        self.error = PlayerModel.describe(err, url: c.url)
                        self.buffering = false
                    } else if status == .readyToPlay, c.isVod, let saved = Store.shared.progress[c.url], saved > 5 {
                        self.player.seek(to: CMTime(seconds: saved, preferredTimescale: 600))
                    }
                }
            },
            item.observe(\.presentationSize) { [weak self] it, _ in
                let size = it.presentationSize
                Task { @MainActor in self?.videoSize = size }
            },
        ]
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            guard let self else { return }
            if c.isVod { Store.shared.clearProgress(c.url) }
            self.onEnded?()
        }
        player.replaceCurrentItem(with: item)
        player.play()
        Store.shared.played(c)
    }

    private static func describe(_ e: Error?, url: String) -> String {
        let path = url.lowercased().components(separatedBy: "?")[0]
        if path.hasSuffix(".mkv") || path.hasSuffix(".avi") || path.hasSuffix(".ts") || path.hasSuffix(".wmv") {
            return "Bu biçim (\(path.components(separatedBy: ".").last ?? "")) iPhone'un oynatıcısında açılmıyor. VLC ile açabilirsiniz."
        }
        return (e as NSError?)?.localizedDescription ?? "Yayın açılamadı"
    }

    private func tick(_ t: CMTime) {
        let item = player.currentItem
        playing = player.timeControlStatus == .playing
        buffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        position = t.seconds.isFinite ? t.seconds : 0
        if let d = item?.duration.seconds, d.isFinite { duration = d } else { duration = 0 }
        saveTick += 1
        if saveTick % 20 == 0 { save() }
    }

    private func save() {
        guard let c = current, c.isVod, duration > 0 else { return }
        Store.shared.setProgress(c.url, position, duration: duration)
    }

    func toggle() { playing ? player.pause() : player.play() }
    func seek(_ to: Double) { player.seek(to: CMTime(seconds: max(0, to), preferredTimescale: 600)) }
    func skip(_ by: Double) { seek(position + by) }
}

/// Plain AVPlayerLayer host (our own controls sit on top).
struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer
    let gravity: AVLayerVideoGravity

    final class Host: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        var pip: AVPictureInPictureController?
    }

    func makeUIView(context: Context) -> Host {
        let v = Host()
        v.backgroundColor = .black
        v.playerLayer.player = player
        if AVPictureInPictureController.isPictureInPictureSupported() {
            v.pip = AVPictureInPictureController(playerLayer: v.playerLayer)
            v.pip?.canStartPictureInPictureAutomaticallyFromInline = true
            PiP.shared.controller = v.pip
        }
        return v
    }

    func updateUIView(_ v: Host, context: Context) { v.playerLayer.videoGravity = gravity }
}

final class PiP {
    static let shared = PiP()
    weak var controller: AVPictureInPictureController?
    func start() { controller?.startPictureInPicture() }
}

struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = .white
        v.activeTintColor = .white
        return v
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct PlayerView: View {
    @State var request: PlayRequest
    @StateObject private var model = PlayerModel()
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hk) private var hk
    @AppStorage("rotation") private var rotation = 0
    @State private var controls = true
    @State private var hideTask: Task<Void, Never>?
    @State private var fill = false
    @State private var scrubbing: Double?
    @State private var episodesOpen = false
    @State private var banner: String?

    private var ch: Channel { request.channel }
    private var isLive: Bool { ch.kind == .live }

    /// The queue is one series' episodes (opened from the series screen or expanded below).
    private var seriesList: Bool {
        ch.kind == .series && request.list.count > 1 && request.list.allSatisfy { $0.kind == .series && $0.seriesKey == ch.seriesKey }
    }

    var body: some View {
        GeometryReader { geo in
            let portrait = geo.size.height > geo.size.width
            ZStack {
                Color.black.ignoresSafeArea()
                VideoSurface(player: model.player, gravity: fill ? .resizeAspectFill : .resizeAspect)
                    .ignoresSafeArea()
                    .onTapGesture { toggleControls() }
                    .gesture(DragGesture(minimumDistance: 40).onEnded(swipe))

                if model.buffering && model.error == nil {
                    ProgressView().scaleEffect(1.6).tint(.white)
                }
                if let err = model.error { errorBox(err) }
                if controls { overlay(portrait: portrait) }
                if episodesOpen { episodePanel(width: portrait ? geo.size.width * 0.88 : 400) }
                if let banner {
                    VStack { Text(banner).font(hk.f(14, .bold)).foregroundColor(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(Color.black.opacity(0.75)))
                        .padding(.top, 70); Spacer() }
                    .transition(.opacity)
                }
            }
        }
        .statusBarHidden(!controls)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            Orientation.apply(rotation)
            model.onEnded = { episodeEnded() }
            model.play(ch)
            scheduleHide()
            Task { await expandSeries() }
        }
        .onDisappear {
            model.cleanup()
            Orientation.apply(0)
        }
    }

    // MARK: overlay

    @ViewBuilder
    private func overlay(portrait: Bool) -> some View {
        let pad: CGFloat = portrait ? 16 : 40
        VStack(spacing: 0) {
            // Top bar
            HStack(spacing: 14) {
                circleButton("chevron.down") { dismiss() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(ch.name).font(hk.f(portrait ? 16 : 19, .bold)).foregroundColor(.white).lineLimit(1)
                    Text(subtitle).font(hk.f(12)).foregroundColor(.white.opacity(0.7)).lineLimit(1)
                }
                Spacer(minLength: 4)
                if seriesList {
                    circleButton("list.bullet.rectangle") { withAnimation(.easeInOut(duration: 0.2)) { episodesOpen.toggle() } }
                }
                circleButton(store.isFavorite(ch) ? "heart.fill" : "heart") { store.toggleFavorite(ch) }
                if !portrait { AirPlayButton().frame(width: 40, height: 40) }
                if AVPictureInPictureController.isPictureInPictureSupported() {
                    circleButton("pip.enter") { PiP.shared.start() }
                }
                if UIDevice.current.userInterfaceIdiom == .phone {
                    circleButton("arrow.triangle.2.circlepath") { Orientation.flip(); scheduleHide() }
                }
                circleButton(fill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") { fill.toggle(); scheduleHide() }
            }
            .padding(.horizontal, pad).padding(.top, 8)
            .background(LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea())

            Spacer()

            // Center buttons
            HStack(spacing: portrait ? 36 : 64) {
                if !ch.isVod {
                    bigButton("backward.end.fill", 28) { zap(-1) }
                } else {
                    bigButton("gobackward.10", 30) { model.skip(-10); scheduleHide() }
                }
                bigButton(model.playing ? "pause.fill" : "play.fill", 44) { model.toggle(); scheduleHide() }
                if !ch.isVod {
                    bigButton("forward.end.fill", 28) { zap(1) }
                } else {
                    bigButton("goforward.30", 30) { model.skip(30); scheduleHide() }
                }
            }

            Spacer()

            // Bottom: seek bar for VOD, "CANLI" for live
            VStack(spacing: 6) {
                if model.duration > 0 {
                    Slider(value: Binding(get: { scrubbing ?? model.position },
                                          set: { scrubbing = $0 }),
                           in: 0...max(model.duration, 1),
                           onEditingChanged: { editing in
                        if !editing, let s = scrubbing { model.seek(s); scrubbing = nil }
                        scheduleHide()
                    })
                    .tint(hk.accent)
                    HStack {
                        Text(fmt(scrubbing ?? model.position)); Spacer(); Text("-" + fmt(model.duration - (scrubbing ?? model.position)))
                    }
                    .font(hk.f(12).monospacedDigit()).foregroundColor(.white.opacity(0.8))
                } else {
                    HStack(spacing: 8) {
                        Circle().fill(Color.red).frame(width: 8, height: 8)
                        Text("CANLI").font(hk.f(13, .bold)).foregroundColor(.white)
                        if model.videoSize.height > 0 {
                            Text("\(Int(model.videoSize.height))p").font(hk.f(12, .bold)).foregroundColor(hk.accent)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 4).stroke(hk.accent))
                        }
                        Spacer()
                        if request.list.count > 1 {
                            Text("\(request.index + 1) / \(request.list.count)").font(hk.f(12)).foregroundColor(.white.opacity(0.7))
                        }
                    }
                }
                if ch.kind == .series, nextEpisode != nil {
                    HStack { Spacer(); Button { zap(1) } label: {
                        Label("Sonraki Bölüm", systemImage: "forward.fill").font(hk.f(14, .bold)).foregroundColor(.black)
                            .padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(Color.white))
                    } }
                }
            }
            .padding(.horizontal, pad).padding(.bottom, portrait ? 24 : 14)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        }
        .transition(.opacity)
    }

    private var subtitle: String {
        if ch.kind == .series && ch.season > 0 { return String(format: "S%02d · B%02d · %@", ch.season, ch.episode, ch.group) }
        return ch.group
    }

    private var nextEpisode: Channel? {
        guard request.index + 1 < request.list.count else { return nil }
        let n = request.list[request.index + 1]
        return n.kind == .series && n.seriesKey == ch.seriesKey ? n : nil
    }

    // MARK: series — episode list + auto next

    /// An episode opened from "İzlemeye devam" / favourites: load every episode of its series.
    private func expandSeries() async {
        let c = ch
        guard c.kind == .series, c.season > 0, !c.seriesKey.isEmpty, !seriesList else { return }
        var card = Channel(name: c.group.isEmpty ? c.seriesKey : c.group, url: "", logo: c.logo, group: c.group, kind: .series)
        card.seriesKey = c.seriesKey
        card.sourceId = c.sourceId
        card.url = c.seriesKey.hasPrefix("xt:") ? Channel.xtSeries + String(c.seriesKey.dropFirst(3)) : Channel.m3uSeries + c.sourceId + ":" + c.seriesKey
        guard let eps = try? await store.episodes(of: card), eps.count > 1,
              let i = eps.firstIndex(where: { $0.url == c.url }), ch.url == c.url else { return }
        request = PlayRequest(list: eps, index: i)
    }

    private func episodeEnded() {
        guard ch.isVod, let next = nextEpisode else { return }
        showBanner(String(format: "Sonraki bölüm: S%d B%d", next.season, next.episode))
        zap(1)
    }

    private func showBanner(_ text: String) {
        withAnimation { banner = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            withAnimation { if banner == text { banner = nil } }
        }
    }

    private func episodePanel(width: CGFloat) -> some View {
        let seasons = Array(Set(request.list.map(\.season))).sorted()
        return HStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Bölümler").font(hk.f(18, .bold)).foregroundColor(.white)
                    Spacer()
                    circleButton("xmark") { withAnimation { episodesOpen = false } }
                }
                .padding(16)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6, pinnedViews: [.sectionHeaders]) {
                            ForEach(seasons, id: \.self) { s in
                                Section {
                                    ForEach(Array(request.list.enumerated()).filter { $0.element.season == s }, id: \.element.url) { i, e in
                                        episodeRow(i, e)
                                    }
                                } header: {
                                    Text("\(s). Sezon").font(hk.f(13, .bold)).foregroundColor(hk.accent)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 16).padding(.vertical, 6)
                                        .background(Color.black.opacity(0.85))
                                }
                            }
                        }
                        .padding(.bottom, 24)
                    }
                    .onAppear { proxy.scrollTo(ch.url, anchor: .center) }
                }
            }
            .frame(width: width)
            .background(Color(white: 0.05).opacity(0.96).ignoresSafeArea())
        }
        .transition(.move(edge: .trailing))
    }

    private func episodeRow(_ i: Int, _ e: Channel) -> some View {
        let on = i == request.index
        let pos = store.progress[e.url]
        return Button {
            request.index = i
            model.play(request.channel)
            withAnimation { episodesOpen = false }
            scheduleHide()
        } label: {
            HStack(spacing: 12) {
                Text("\(e.episode)").font(hk.f(15, .bold)).foregroundColor(on ? .black : .white)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 10).fill(on ? hk.accent : Color.white.opacity(0.1)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(e.name).font(hk.f(14, .semibold)).foregroundColor(.white).lineLimit(2)
                    Text(on ? "▶ Şimdi oynatılıyor" : pos != nil ? "Kaldığın yer \(fmt(pos ?? 0))" : "\(e.season). Sezon \(e.episode). Bölüm")
                        .font(hk.f(11.5)).foregroundColor(.white.opacity(0.6))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(on ? hk.accent.opacity(0.18) : Color.clear))
        }
        .id(e.url)
        .padding(.horizontal, 6)
    }

    private func errorBox(_ err: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 34)).foregroundColor(hk.accent)
            Text(err).font(hk.f(15)).foregroundColor(.white).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button("Tekrar Dene") { model.play(ch) }.buttonStyle(.borderedProminent)
                if let vlc = URL(string: "vlc-x-callback://x-callback-url/stream?url=" + (ch.url.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")) {
                    Button("VLC ile Aç") { UIApplication.shared.open(vlc) }.buttonStyle(.bordered)
                }
            }
        }
        .padding(24).frame(maxWidth: 420)
        .background(RoundedRectangle(cornerRadius: 20).fill(hk.card.opacity(0.95)))
        .padding()
    }

    private func circleButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                .frame(width: 40, height: 40).background(Circle().fill(Color.white.opacity(0.12)))
        }
    }

    private func bigButton(_ icon: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .bold)).foregroundColor(.white)
                .frame(width: size * 2, height: size * 2)
                .background(Circle().fill(Color.black.opacity(0.35)))
        }
    }

    private func fmt(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "0:00" }
        let t = Int(s)
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }

    // MARK: actions

    private func zap(_ by: Int) {
        guard request.list.count > 1 else { return }
        var i = request.index + by
        if i < 0 { i = request.list.count - 1 }
        if i >= request.list.count { i = 0 }
        request.index = i
        model.play(request.channel)
        scheduleHide()
    }

    private func swipe(_ g: DragGesture.Value) {
        let dx = g.translation.width, dy = g.translation.height
        if abs(dy) > abs(dx) {
            if dy > 120 && abs(dx) < 80 { dismiss() }
            else if isLive { zap(dy < 0 ? 1 : -1) }
        } else if ch.isVod {
            model.skip(dx > 0 ? 10 : -10)
        }
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.2)) { controls.toggle() }
        if controls { scheduleHide() }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            if !Task.isCancelled && model.playing && model.error == nil && !episodesOpen {
                withAnimation(.easeInOut(duration: 0.3)) { controls = false }
            }
        }
    }
}
