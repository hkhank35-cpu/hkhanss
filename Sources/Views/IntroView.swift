import SwiftUI
import AVFoundation

/// GÖKTÜRKSS opening v3 "Ay Işığı" (~4.9 s), the same scene as the Android and desktop apps: night sky, stars,
/// moon glow, mist and mountain + pine silhouettes; the logo's moon-and-howling-wolf window rises while a gold
/// double ring draws itself, gold / moon-blue rings pulse on `beats`; the name like the logo (Cinzel capitals,
/// chrome-silver fill, gold outline, blue glow) opens from the centre with a light sweep, then gold bars with
/// "IPTV PLAYER", a blue flare and a winged gold wolf head. Music: throat singing only (intro.m4a). Tap skips.
struct IntroView: View {
    let onFinish: () -> Void
    @AppStorage("introSound") private var introSound = true
    @State private var start = Date()
    @State private var finished = false

    init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

    static let duration: Double = 4.9
    static let beats: [(Double, Double)] = [
        (0, 1), (0.5, 0.6), (0.75, 0.8), (1.25, 0.6), (1.5, 0.85), (2.0, 0.6), (2.25, 0.8),
        (2.75, 0.6), (3.0, 0.85), (3.5, 0.6), (3.75, 0.8), (4.25, 0.55), (4.5, 1),
    ]

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                IntroScene.draw(ctx, size: size, t: tl.date.timeIntervalSince(start))
            }
        }
        .background(Color(red: 0.008, green: 0.02, blue: 0.047))
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { finish(skip: true) }
        .onAppear {
            start = Date()
            if introSound { IntroAudio.play() }
        }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(IntroView.duration * 1_000_000_000))
            finish(skip: false)
        }
    }

    private func finish(skip: Bool) {
        guard !finished else { return }
        finished = true
        if skip { IntroAudio.stop() }
        onFinish()
    }
}

/// Kept outside the view so the last notes are not cut when the intro fades out.
@MainActor
enum IntroAudio {
    private static var player: AVAudioPlayer?

    static func play() {
        guard let url = Bundle.main.url(forResource: "intro", withExtension: "m4a"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.volume = 0.9
        p.play()
        player = p
    }

    static func stop() {
        player?.stop()
        player = nil
    }
}

