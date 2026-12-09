import SwiftUI
import AVFoundation

/// GÖKTÜRKSS opening v4 "Gök Ağ" (logo v3, ~5 s), the same scene as the Android and desktop apps: navy blueprint
/// grid, network nodes drawing their links, the emblem (wolf + shaman staff) growing inside a cyan ring, a light
/// burst + shock ring + broadcast waves on the main hit, chrome "GÖKTÜRKSS" (Orbitron) and gold "IPTV PLAYER".
/// Music: cinematic startup score (intro.m4a, gokturkss-assets/premium.js). Tap skips.
struct IntroView: View {
    let onFinish: () -> Void
    @AppStorage("introSound") private var introSound = true
    @State private var start = Date()
    @State private var finished = false

    init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

    static let duration: Double = 5.0
    static let hit: Double = 2.3
    static let beats: [(Double, Double)] = [
        (0, 0.8), (0.55, 0.3), (0.82, 0.3), (1.09, 0.35), (1.36, 0.35), (1.63, 0.4), (1.9, 0.45), (2.3, 1), (3.35, 0.35),
    ]

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                IntroScene.draw(ctx, size: size, t: tl.date.timeIntervalSince(start))
            }
        }
        .background(Color(red: 0.027, green: 0.082, blue: 0.157))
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

