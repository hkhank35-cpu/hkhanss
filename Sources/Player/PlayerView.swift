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
    /// Live: the rewindable window (seekable range of the stream).
    @Published var liveStart: Double = 0
    @Published var liveEnd: Double = 0
    /// The user paused (live or film); the watchdog leaves a paused player alone.
    @Published var paused = false
    @Published var audioOptions: [AVMediaSelectionOption] = []
    @Published var subtitleOptions: [AVMediaSelectionOption] = []
    @Published var speed: Float = 1
    @Published var sleepAt: Date?
    /// One-line message for the banner (reconnecting, …); the view shows it and clears it.
    @Published var notice: String?
    private var audioGroup: AVMediaSelectionGroup?
    private var subGroup: AVMediaSelectionGroup?
    private var timer: Timer?
    private var itemObservers: [NSKeyValueObservation] = []
    private var noteObservers: [NSObjectProtocol] = []
    private var current: Channel?
    private var saveTick = 0
    private var retries = 0
    // 2.16 hız raporu: ilk görüntüye kadar geçen süre.
    private var speedStart = Date()
    private var speedKind: SpeedKind?
    private var pictureShown = false
    private var playingTicks = 0
    private var waitingSince: Date?
    private var lastPos: Double = -1
    private var frozenSince: Date?
    private var lastSeek = Date.distantPast
    private var resumedURL: String?
    /// 2.9 Sessize alınca otomatik altyazı.
    private var lastMuted = false
    private var subsByMute = false
    /// Called when a film/episode reaches its end (auto next episode).
    var onEnded: (() -> Void)?
    /// Called when the sleep timer runs out.
    var onSleep: (() -> Void)?

    var behind: Double { liveEnd > 0 ? max(0, liveEnd - position) : 0 }
    var canRewind: Bool { liveEnd - liveStart > 15 }
    var atLive: Bool { !paused && !shifted }
    /// 2.16.1: the user rewound (or paused for more than 30 s): stay there. Any other delay returns to live silently.
    @Published var shifted = false
    /// The channel's own distance from the end of its window (HLS never plays at the very end); 0 = not measured yet.
    private var liveLag: Double = 0
    private var pausedAt = Date.distantPast

    override init() {
        super.init()
        player.automaticallyWaitsToMinimizeStalling = true
        // A timer, not a periodic time observer: that one stops firing while the stream stalls,
        // and the stall is exactly what the watchdog has to notice.
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func cleanup() {
        save()
        Store.shared.flushProgress()
        player.pause()
        player.replaceCurrentItem(with: nil)
        timer?.invalidate()
        timer = nil
        itemObservers = []
        noteObservers.forEach { NotificationCenter.default.removeObserver($0) }
        noteObservers = []
        onEnded = nil
        onSleep = nil
    }

    static func asset(for c: Channel) -> AVURLAsset? {
        guard let url = URL(string: c.url) else { return nil }
        var headers = ["User-Agent": c.userAgent.isEmpty ? Net.defaultUA : c.userAgent]
        if !c.referrer.isEmpty { headers["Referer"] = c.referrer }
        return AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
    }

    func play(_ c: Channel, resumeAt: Double? = nil, isRetry: Bool = false) {
        if !isRetry {
            save(); retries = 0
            speedStart = Date()
            switch c.kind {
            case .radio: speedKind = nil
            case .movie: speedKind = .movie
            case .series: speedKind = .episode
            case .live: speedKind = pictureShown ? .zap : .live
            }
        }
        current = c
        error = nil
        buffering = true
        position = 0
        duration = 0
        liveStart = 0
        liveEnd = 0
        paused = false
        shifted = false
        liveLag = 0
        pausedAt = .distantPast
        waitingSince = nil
        frozenSince = nil
        lastPos = -1
        playingTicks = 0
        lastSeek = Date()
        audioOptions = []
        subtitleOptions = []
        audioGroup = nil
        subGroup = nil
        subsByMute = false
        lastMuted = false
        guard let asset = PlayerModel.asset(for: c) else { error = "Geçersiz yayın adresi"; return }
        let item = AVPlayerItem(asset: asset)
        // 0 = AVPlayer decides; a fixed 4 s forward buffer made weak connections stutter.
        item.preferredForwardBufferDuration = 0
        let resume: Double? = isRetry ? resumeAt : (c.isVod ? Store.shared.progress[c.url] : nil)
        resumedURL = nil
        itemObservers = [
            item.observe(\.status) { [weak self] it, _ in
                let status = it.status
                let err = it.error
                Task { @MainActor in
                    guard let self, self.current?.url == c.url else { return }
                    if status == .failed {
                        self.failed(err, c)
                    } else if status == .readyToPlay {
                        if self.resumedURL != c.url, let r = resume, r > 5 {
                            self.resumedURL = c.url
                            self.seek(r)
                        }
                        await self.loadOptions(asset)
                    }
                }
            },
            item.observe(\.presentationSize) { [weak self] it, _ in
                let size = it.presentationSize
                Task { @MainActor in self?.videoSize = size }
            },
        ]
        noteObservers.forEach { NotificationCenter.default.removeObserver($0) }
        noteObservers = [
            NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if c.isVod {
                        Store.shared.clearProgress(c.url)
                        self.onEnded?()
                    } else {
                        // A live stream that "ends" has dropped: reconnect.
                        self.reconnect("Yayın kesildi, yeniden bağlanılıyor…")
                    }
                }
            },
            NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] note in
                let err = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
                Task { @MainActor in self?.failed(err, c) }
            },
        ]
        player.replaceCurrentItem(with: item)
        player.play()
        if c.isVod, speed != 1 { player.rate = speed }
        if !isRetry { Store.shared.played(c) }
    }

    private static func unsupported(_ url: String) -> String? {
        let path = url.lowercased().components(separatedBy: "?")[0]
        for ext in [".mkv", ".avi", ".wmv", ".flv"] where path.hasSuffix(ext) {
            return "Bu biçim (\(ext.dropFirst())) iPhone'un oynatıcısında açılmıyor. VLC ile açabilirsiniz."
        }
        return nil
    }

    private static func describe(_ e: Error?, url: String) -> String {
        if let u = unsupported(url) { return u }
        let path = url.lowercased().components(separatedBy: "?")[0]
        if path.hasSuffix(".ts") { return "Bu yayın biçimi (MPEG-TS) iPhone'da doğrudan açılmıyor. VLC ile açabilirsiniz." }
        return (e as NSError?)?.localizedDescription ?? "Yayın açılamadı"
    }

    /// Playback error: a few quiet reconnects first (films continue at the same second), then the error box.
    private func failed(_ e: Error?, _ c: Channel) {
        guard current?.url == c.url, error == nil else { return }
        if PlayerModel.unsupported(c.url) == nil, retries < 3 {
            reconnect("Bağlantı koptu, yeniden bağlanılıyor…")
            return
        }
        error = PlayerModel.describe(e, url: c.url)
        buffering = false
    }

    func reconnect(_ message: String) {
        guard let c = current else { return }
        if retries >= 5 {
            error = "Yayından veri gelmiyor. Tekrar deneyin ya da başka bir kanala geçin."
            buffering = false
            return
        }
        retries += 1
        notice = message
        let at: Double? = c.isVod && position > 5 ? position : nil
        let delay = UInt64(retries) * 700_000_000
        waitingSince = nil
        frozenSince = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: delay)
            guard self.current?.url == c.url else { return }
            self.play(c, resumeAt: at, isRetry: true)
        }
    }

    private func tick() {
        let item = player.currentItem
        let status = player.timeControlStatus
        playing = status == .playing
        if playing, let k = speedKind { SpeedLog.mark(k, Date().timeIntervalSince(speedStart)); speedKind = nil; pictureShown = true }
        buffering = status == .waitingToPlayAtSpecifiedRate && error == nil
        let t = player.currentTime().seconds
        position = t.isFinite ? t : 0
        if let d = item?.duration.seconds, d.isFinite { duration = d } else { duration = 0 }
        if duration == 0, let r = item?.seekableTimeRanges.last?.timeRangeValue {
            let s = r.start.seconds, e = r.end.seconds
            if s.isFinite, e.isFinite { liveStart = s; liveEnd = e }
        }
        saveTick += 1
        if saveTick % 20 == 0 { save() }
        muteSubs()
        if playing { playingTicks += 1; if playingTicks > 40 { retries = 0 } } else { playingTicks = 0 }
        if let s = sleepAt, Date() >= s {
            sleepAt = nil
            player.pause()
            paused = true
            onSleep?()
        }
        watchdog(status)
        keepLive()
    }

    /// 2.16.1: a live channel that fell behind (stall, slow connection) goes back to live by itself, without a message.
    private func keepLive() {
        guard current?.kind == .live, playing, !paused, !shifted, liveEnd > 0, playingTicks > 6 else { return }
        if liveLag == 0 || behind < liveLag { liveLag = max(1, behind) }
        if behind > liveLag + 15, Date().timeIntervalSince(lastSeek) > 30 { toLiveEdge() }
    }

    private func toLiveEdge() {
        lastSeek = Date()
        guard liveEnd > 0 else { return }
        player.seek(to: CMTime(seconds: max(liveStart, liveEnd - liveLag), preferredTimescale: 600))
    }

    /// Takılma bekçisi: a stream that stops sending data (or freezes) without an error is reopened.
    private func watchdog(_ status: AVPlayer.TimeControlStatus) {
        guard let c = current, error == nil, !paused, player.currentItem != nil else { waitingSince = nil; frozenSince = nil; return }
        let now = Date()
        if now.timeIntervalSince(lastSeek) < 8 { return }
        if status == .waitingToPlayAtSpecifiedRate {
            frozenSince = nil
            let since = waitingSince ?? now
            waitingSince = since
            if now.timeIntervalSince(since) > (c.isVod ? 12 : 8) { // 2.11: was 20 / 12 s
                waitingSince = nil
                reconnect("Yayın takıldı, yeniden bağlanılıyor…")
            }
            return
        }
        waitingSince = nil
        // 2.11: films and series too (a decoder or server hang mid-file froze them for good).
        guard status == .playing else { frozenSince = nil; return }
        if position != lastPos { lastPos = position; frozenSince = now; return }
        if let f = frozenSince, now.timeIntervalSince(f) > (c.isVod ? 12 : 8) {
            frozenSince = nil
            reconnect("Görüntü dondu, yeniden bağlanılıyor…")
        }
    }

    private func save() {
        guard let c = current, c.isVod, duration > 0 else { return }
        Store.shared.setProgress(c.url, position, duration: duration)
    }

    // MARK: controls

    func toggle() {
        if paused {
            paused = false
            if current?.kind == .live, !shifted {
                if Date().timeIntervalSince(pausedAt) > 30 { shifted = canRewind } else if behind > liveLag + 4 { toLiveEdge() }
            }
            player.play()
            if current?.isVod == true, speed != 1 { player.rate = speed }
        } else {
            paused = true
            pausedAt = Date()
            player.pause()
        }
    }

    /// 2.11: target of a seek still in flight, so quick repeated skips add up instead of restarting from the old spot.
    private var seekTarget: Double?

    func seek(_ to: Double) {
        lastSeek = Date()
        var t = max(0, to)
        if duration > 0 { t = min(t, max(0, duration - 2)) }
        seekTarget = t
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600)) { [weak self] done in
            Task { @MainActor in if done, self?.seekTarget == t { self?.seekTarget = nil } }
        }
    }

    func skip(_ by: Double) { seek((seekTarget ?? position) + by) }

    /// Canlı yayında geri / ileri sar (yayının kayıt penceresi içinde).
    func liveSeek(_ by: Double) {
        guard liveEnd - liveStart > 3 else { notice = "Bu yayında geri sarılacak kayıt yok"; return }
        liveScrub(min(liveEnd, max(liveStart + 1, position + by)))
        if paused { toggle() }
    }

    func liveScrub(_ to: Double) {
        shifted = liveEnd - to > liveLag + 4
        if shifted { seek(to) } else { toLiveEdge() }
    }

    func goLive() {
        shifted = false
        toLiveEdge()
        paused = false
        player.play()
    }

    func setSpeed(_ s: Float) {
        speed = s
        if !paused { player.rate = s }
    }

    // MARK: audio / subtitles

    private func muteSubs() {
        let muted = player.isMuted || AVAudioSession.sharedInstance().outputVolume <= 0.001
        guard muted != lastMuted else { return }
        lastMuted = muted
        guard let item = player.currentItem, let g = subGroup, current?.kind != .radio else { return }
        if muted {
            guard UserDefaults.standard.object(forKey: "muteSubs") as? Bool ?? true,
                  item.currentMediaSelection.selectedMediaOption(in: g) == nil, !subtitleOptions.isEmpty else { return }
            let tr = subtitleOptions.first { ($0.extendedLanguageTag ?? $0.locale?.identifier ?? "").lowercased().hasPrefix("tr") }
            item.select(tr ?? subtitleOptions[0], in: g)
            subsByMute = true
            notice = "Ses kapalı: altyazı açıldı"
            objectWillChange.send()
        } else if subsByMute {
            subsByMute = false
            item.select(nil, in: g)
            objectWillChange.send()
        }
    }

    private func loadOptions(_ asset: AVURLAsset) async {
        let a = (try? await asset.loadMediaSelectionGroup(for: .audible)) ?? nil
        let s = (try? await asset.loadMediaSelectionGroup(for: .legible)) ?? nil
        audioGroup = a
        subGroup = s
        audioOptions = a?.options ?? []
        subtitleOptions = s?.options.filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) } ?? []
    }

    func select(_ o: AVMediaSelectionOption?, audio: Bool) {
        guard let item = player.currentItem, let g = audio ? audioGroup : subGroup else { return }
        item.select(o, in: g)
        objectWillChange.send()
    }

    func isSelected(_ o: AVMediaSelectionOption?, audio: Bool) -> Bool {
        guard let item = player.currentItem, let g = audio ? audioGroup : subGroup else { return false }
        return item.currentMediaSelection.selectedMediaOption(in: g) == o
    }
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
    @State private var prevIndex: Int?
    @State private var recAsk = false
    @StateObject private var rec = Recorder.shared
    // 2.0: Gol anları, Maç merkezi, diğer maçlar, favori takım modu.
    @StateObject private var watch = MatchWatch()
    @State private var centerOpen = false
    @State private var pickOpen = false
    @State private var espnVideo: MatchVideo?
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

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
        .confirmationDialog("Bu kanalda hangi maç var?", isPresented: $pickOpen, titleVisibility: .visible) {
            ForEach(watch.all) { m in
                Button("\(m.home) - \(m.away) · \(m.clock) · \(m.league)") { watch.pin(m, channel: ch, playlists: store.playlists) }
            }
            if watch.linked { Button("Maç bağlantısını kaldır", role: .destructive) { watch.pin(nil, channel: ch, playlists: store.playlists) } }
            Button("Vazgeç", role: .cancel) {}
        }
        .sheet(isPresented: $centerOpen) {
            MatchCenterView(watch: watch, onVideo: { v in espnVideo = v },
                            onRelink: { pickOpen = true })
                .environment(\.hk, hk)
        }
        .sheet(item: $espnVideo, onDismiss: { if model.paused { model.toggle() } }) { v in
            ESPNVideoView(url: v.url).ignoresSafeArea()
                .onAppear { if !model.paused { model.toggle() } }
        }
        .onReceive(second) { _ in if isLive { watch.tick(playbackWall: playbackWall, controlsOpen: controls) } }
        .statusBarHidden(!controls)
        .persistentSystemOverlays(.hidden)
        .onChange(of: model.notice) { n in
            guard let n else { return }
            showBanner(n)
            model.notice = nil
        }
        .confirmationDialog("Kaydet · \(ch.name)", isPresented: $recAsk, titleVisibility: .visible) {
            Button("30 dakika") { startRec(30) }
            Button("60 dakika") { startRec(60) }
            Button("2 saat") { startRec(120) }
            Button("Ben durdurana kadar") { startRec(0) }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Kayıt, Dosyalar › Bu iPhone'da › GÖKTÜRKSS › Kayıtlar klasörüne yazılır. Uygulama açıkken kayıt sürer.")
        }
        .onAppear {
            // 2.6: oynatırken ekran kararmasın.
            UIApplication.shared.isIdleTimerDisabled = true
            Orientation.apply(rotation)
            model.onSleep = { dismiss() }
            model.onEnded = { episodeEnded() }
            model.play(ch)
            scheduleHide()
            Task { await expandSeries() }
            watch.onBanner = { showBanner($0) }
            watch.onSwitch = { m, quiet in Task { await switchToMatch(m, quiet: quiet) } }
            watch.start(ch, playlists: store.playlists)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            watch.stop()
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
                optionsMenu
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
                GoldPlayButton(paused: model.paused, size: portrait ? 78 : 88) { model.toggle(); scheduleHide() }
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
                } else if !ch.isVod {
                    liveBar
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

    // MARK: live control panel — ⏪ 30 · ⏯ · 30 ⏩ · ● CANLI · ⏺ Kayıt · ↩ Önceki kanal

    @ViewBuilder
    private var liveBar: some View {
        VStack(spacing: 10) {
            if model.canRewind {
                Slider(value: Binding(get: { scrubbing ?? model.position }, set: { scrubbing = $0 }),
                       in: model.liveStart...max(model.liveEnd, model.liveStart + 1),
                       onEditingChanged: { editing in
                    if !editing, let s = scrubbing { model.liveScrub(s); scrubbing = nil }
                    scheduleHide()
                })
                .tint(.red)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if model.canRewind {
                        pill("gobackward.30", "30 sn") { model.liveSeek(-30) }
                    }
                    pill(model.paused ? "play.fill" : "pause.fill", model.paused ? "Devam" : "Duraklat") { model.toggle() }
                    if model.canRewind && model.shifted {
                        pill("goforward.30", "30 sn") { model.liveSeek(30) }
                    }
                    if model.atLive {
                        pill("circle.fill", "CANLI", tint: .red) { model.goLive() }
                    } else {
                        pill("forward.end.fill", "Canlıya dön", tint: hk.accent) { model.goLive() }
                    }
                    if let job = rec.job(for: ch.url) {
                        pill("stop.fill", "Kaydı durdur \(fmt(Date().timeIntervalSince(job.startedAt)))", tint: .white, fill: .red) {
                            rec.stop(ch.url)
                            showBanner("Kayıt durduruldu · Dosyalar › GÖKTÜRKSS › Kayıtlar")
                        }
                    } else {
                        pill("record.circle", "Kayıt", tint: .red) { recAsk = true }
                    }
                    if let p = prevIndex, p != request.index, p < request.list.count {
                        pill("arrow.uturn.backward", "Önceki kanal") { go(p) }
                    }
                    if model.videoSize.height > 0 {
                        Text("\(Int(model.videoSize.height))p").font(hk.f(12, .bold)).foregroundColor(hk.accent)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 6).stroke(hk.accent))
                    }
                    if request.list.count > 1 {
                        Text("\(request.index + 1) / \(request.list.count)").font(hk.f(12)).foregroundColor(.white.opacity(0.7))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func pill(_ icon: String, _ label: String, tint: Color = .white, fill: Color = Color.white.opacity(0.12), action: @escaping () -> Void) -> some View {
        Button {
            action()
            scheduleHide()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .bold))
                Text(label).font(hk.f(13, .bold)).lineLimit(1)
            }
            .foregroundColor(tint)
            .padding(.horizontal, 14).frame(height: 36)
            .background(Capsule().fill(fill))
            .overlay(Capsule().stroke(Color.white.opacity(0.15)))
        }
    }

    private func startRec(_ minutes: Int) {
        rec.start(ch, minutes: minutes)
        showBanner("⏺ Kayıt başladı")
        scheduleHide()
    }

    /// ⋯ menu: audio track, subtitles, speed, sleep timer.
    private var optionsMenu: some View {
        Menu {
            if model.audioOptions.count > 1 {
                Section("Ses") {
                    ForEach(model.audioOptions, id: \.self) { o in
                        Button { model.select(o, audio: true) } label: { check(o.displayName, model.isSelected(o, audio: true)) }
                    }
                }
            }
            if !model.subtitleOptions.isEmpty {
                Section("Altyazı") {
                    Button { model.select(nil, audio: false) } label: { check("Kapalı", model.isSelected(nil, audio: false)) }
                    ForEach(model.subtitleOptions, id: \.self) { o in
                        Button { model.select(o, audio: false) } label: { check(o.displayName, model.isSelected(o, audio: false)) }
                    }
                }
            }
            if ch.isVod {
                Section("Oynatma hızı") {
                    ForEach([Float(0.75), 1, 1.25, 1.5, 2], id: \.self) { s in
                        Button { model.setSpeed(s) } label: { check(s == 1 ? "Normal" : "\(s.formatted())x", model.speed == s) }
                    }
                }
            }
            Section(model.sleepAt.map { "Uyku · \(max(1, Int($0.timeIntervalSinceNow / 60))) dk kaldı" } ?? "Uyku zamanlayıcı") {
                ForEach([0, 15, 30, 60, 90], id: \.self) { m in
                    Button {
                        model.sleepAt = m > 0 ? Date().addingTimeInterval(Double(m) * 60) : nil
                        showBanner(m > 0 ? "Uyku zamanlayıcı: \(m) dakika" : "Uyku zamanlayıcı kapalı")
                    } label: { check(m > 0 ? "\(m) dakika" : "Kapalı", m == 0 && model.sleepAt == nil) }
                }
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                .frame(width: 40, height: 40).background(Circle().fill(Color.white.opacity(0.12)))
        }
        .simultaneousGesture(TapGesture().onEnded { hideTask?.cancel() })
    }

    @ViewBuilder
    private func check(_ title: String, _ on: Bool) -> some View {
        if on { Label(title, systemImage: "checkmark") } else { Text(title) }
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
        go(i)
    }

    private func go(_ i: Int) {
        guard i >= 0, i < request.list.count, i != request.index else { return }
        if isLive { prevIndex = request.index }
        request.index = i
        model.play(request.channel)
        watch.start(request.channel, playlists: store.playlists)
        scheduleHide()
    }

    // MARK: Canlı maç / diğer maçlar

    /// Local time of the picture on screen (live = now, rewound = earlier), Unix seconds.
    private var playbackWall: Double { Date().timeIntervalSince1970 - model.behind }

    /// Opens the channel showing [m] (the guide first, then the league's usual broadcaster).
    private func switchToMatch(_ m: LiveMatch, quiet: Bool) async {
        guard let c = await LiveSports.channelFor(m, live: store.live, favorites: store.favoriteChannels, playlists: store.playlists) else {
            if quiet { watch.switchTo = m; watch.switchUntil = Date().addingTimeInterval(600) }
            else { showBanner("Bu maçı veren kanal bulunamadı") }
            return
        }
        watch.pinOnly(m.id, url: c.url)
        watch.switchTo = nil
        if quiet { showBanner("⭐ Takımının maçı başladı: \(m.home) - \(m.away)") }
        if c.url == ch.url { watch.start(ch, playlists: store.playlists); return }
        if let i = request.list.firstIndex(where: { $0.url == c.url }) { go(i); return }
        let live = store.live
        guard let i = live.firstIndex(where: { $0.url == c.url }) else { return }
        prevIndex = nil
        request = PlayRequest(list: live, index: i)
        model.play(request.channel)
        watch.start(request.channel, playlists: store.playlists)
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
            if !Task.isCancelled && !model.paused && model.error == nil && !episodesOpen && !recAsk && !centerOpen && !pickOpen {
                withAnimation(.easeInOut(duration: 0.3)) { controls = false }
            }
        }
    }
}
