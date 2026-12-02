import SwiftUI
import AVFoundation

/// GÖKTÜRKSS opening (~4.9 s), the same scene as the Android and desktop apps: a black-and-gold stage lit by a
/// campfire from below with rising sparks and gold dust; the bozkurt-and-kam emblem rises out of the dark,
/// throbs and sends out a gold ring on every kam-drum beat, a light sweep crosses it, then the name in gold.
/// Music: Central-Asian throat singing over a kam drum (intro.m4a, same beat times as `beats`). Tap skips.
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
        .background(Color.black)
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

enum IntroScene {
    static func ease(_ x: Double) -> Double {
        let c = min(1, max(0, x))
        return 1 - pow(1 - c, 3)
    }

    static func phase(_ t: Double, _ from: Double, _ len: Double) -> Double { ease((t - from) / len) }

    /// Deterministic 0..<1 noise, so every frame sees the same particles.
    static func rnd(_ i: Int, _ k: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 7919 &+ k &* 104_729 &+ 12_345)
        x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        x ^= x >> 29
        return Double(x % 10_000) / 10_000
    }

    static func beat(_ t: Double) -> Double {
        var age = 9.0
        var amp = 0.0
        for (bt, a) in IntroView.beats where bt <= t { age = t - bt; amp = a }
        return age < 0.5 ? amp * exp(-age * 7) : 0
    }

    static func color(_ hex: UInt32, _ a: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: a)
    }

    static func tongue(_ cx: CGFloat, _ base: CGFloat, _ wid: CGFloat, _ hgt: CGFloat, _ bend: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: cx - wid, y: base))
        p.addCurve(to: CGPoint(x: cx + bend, y: base - hgt),
                   control1: CGPoint(x: cx - wid * 1.1, y: base - hgt * 0.45),
                   control2: CGPoint(x: cx - wid * 0.3 + bend * 0.5, y: base - hgt * 0.7))
        p.addCurve(to: CGPoint(x: cx + wid, y: base),
                   control1: CGPoint(x: cx + wid * 0.3 + bend * 0.5, y: base - hgt * 0.7),
                   control2: CGPoint(x: cx + wid * 1.1, y: base - hgt * 0.45))
        p.closeSubpath()
        return p
    }

    static func draw(_ context: GraphicsContext, size: CGSize, t: Double) {
        var ctx = context
        let w = size.width
        let h = size.height
        let m = min(w, h)
        let fade = 1 - phase(t, IntroView.duration - 0.45, 0.45)
        let b = beat(t)

        // stage
        let stage = Gradient(colors: [color(0x1E1A12), color(0x0B0A08), color(0x030303)])
        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .radialGradient(stage, center: CGPoint(x: w / 2, y: h * 0.4), startRadius: 0, endRadius: max(w, h) * 0.75))

        // gold dust drifting up
        let dustOn = phase(t, 0, 1.4)
        for i in 0..<60 {
            let speed = 0.01 + rnd(i, 5) * 0.03
            var y = (rnd(i, 2) - t * speed).truncatingRemainder(dividingBy: 1)
            if y < 0 { y += 1 }
            let r = CGFloat(0.5 + rnd(i, 3) * 1.4)
            let x = CGFloat(rnd(i, 1)) * w
            let cy = CGFloat(y) * h
            ctx.opacity = max(0, dustOn * fade * (0.25 + 0.35 * sin(t * 2.2 + rnd(i, 4) * 6.28)))
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(color(0xF3D88A)))
        }

        // fire light from below
        let fx = w / 2
        let base = h * 1.03
        let flick = 0.85 + 0.15 * sin(t * 17) * sin(t * 7.3 + 1) + b * 0.12
        let fireOn = phase(t, 0, 0.8) * fade
        ctx.opacity = fireOn
        let glow = Gradient(colors: [color(0xF59E0B, 0.5), color(0xC2410C, 0.16), color(0xC2410C, 0)])
        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .radialGradient(glow, center: CGPoint(x: fx, y: base), startRadius: 0, endRadius: m * 0.7 * CGFloat(flick)))
        let fh = m * 0.2 * CGFloat(0.4 + 0.6 * phase(t, 0, 1))
        let outer = Gradient(stops: [.init(color: color(0x9A2A08), location: 0), .init(color: color(0xE8730C), location: 0.45), .init(color: color(0xFFC85A, 0), location: 1)])
        for i in -3...3 {
            let k = CGFloat(i) / 3
            let wave = CGFloat(0.8 + 0.2 * sin(t * (9 + Double(i)) + Double(i) * 1.7))
            let hgt = fh * (1 - k * k * 0.55) * wave
            let bend = CGFloat(sin(t * 5 + Double(i))) * m * 0.02
            ctx.fill(tongue(fx + k * m * 0.18, base, m * 0.055, hgt, bend),
                     with: .linearGradient(outer, startPoint: CGPoint(x: 0, y: h), endPoint: CGPoint(x: 0, y: h - m * 0.26)))
        }
        let inner = Gradient(stops: [.init(color: color(0xF59E0B), location: 0), .init(color: color(0xFFD978), location: 0.6), .init(color: color(0xFFF0BE, 0), location: 1)])
        for i in -2...2 {
            let k = CGFloat(i) / 2
            let wave = CGFloat(0.8 + 0.2 * sin(t * (11 + Double(i)) + Double(i)))
            let hgt = fh * 0.62 * (1 - k * k * 0.5) * wave
            let bend = CGFloat(sin(t * 6 + Double(i) * 2)) * m * 0.016
            ctx.fill(tongue(fx + k * m * 0.09, base, m * 0.036, hgt, bend),
                     with: .linearGradient(inner, startPoint: CGPoint(x: 0, y: h), endPoint: CGPoint(x: 0, y: h - m * 0.18)))
        }

        // sparks
        let spawned = Int(min(t, IntroView.duration - 0.3) / 0.035)
        if spawned > 0 {
            for i in 0..<spawned {
                let born = Double(i) * 0.035
                let life = 1.4 + rnd(i, 11) * 1.6
                let a = (t - born) / life
                if a < 0 || a >= 1 { continue }
                let age = t - born
                let x = fx + CGFloat(rnd(i, 12) - 0.5) * m * 0.36 + CGFloat(sin(age * 3 + rnd(i, 13) * 6.28)) * m * 0.03
                let y = base - m * 0.04 - m * CGFloat(0.22 + rnd(i, 14) * 0.32) * CGFloat(age)
                let r = CGFloat((1 + rnd(i, 15) * 2) * (1 - a * 0.5))
                ctx.opacity = (1 - a) * fade
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(a < 0.35 ? color(0xFFE3A0) : color(0xF59E0B)))
            }
        }

        // emblem: rises from the dark, throbs on the drum, a light sweep crosses it
        let ep = phase(t, 0.15, 1.3)
        let sz = m * 0.46 * CGFloat(0.88 + 0.12 * ep) * CGFloat(1 + b * 0.018)
        let cx = w / 2
        let cy = h * 0.38 + CGFloat(1 - ep) * m * 0.08
        ctx.opacity = min(1, ep * fade * (0.6 + b * 0.8))
        let halo = Gradient(colors: [color(0xE9C66E, 0.18), color(0xE9C66E, 0)])
        ctx.fill(Path(ellipseIn: CGRect(x: cx - sz * 0.85, y: cy - sz * 0.85, width: sz * 1.7, height: sz * 1.7)),
                 with: .radialGradient(halo, center: CGPoint(x: cx, y: cy), startRadius: sz * 0.3, endRadius: sz * 0.85))
        let rect = CGRect(x: cx - sz / 2, y: cy - sz / 2, width: sz, height: sz)
        let img = ctx.resolve(Image("Emblem"))
        ctx.opacity = ep * fade
        let sp = (t - 1.7) / 0.9
        if sp > 0 && sp < 1 {
            let sx = rect.minX - sz * 0.6 + CGFloat(sp) * sz * 2.2
            let shine = Gradient(colors: [color(0xFFF8DC, 0), color(0xFFF8DC, 0.55), color(0xFFF8DC, 0)])
            ctx.drawLayer { layer in
                layer.draw(img, in: rect)
                layer.blendMode = .sourceAtop
                layer.fill(Path(rect), with: .linearGradient(shine, startPoint: CGPoint(x: sx - sz * 0.25, y: rect.minY),
                                                             endPoint: CGPoint(x: sx + sz * 0.25, y: rect.minY + sz * 0.5)))
            }
        } else {
            ctx.draw(img, in: rect)
        }
        if t > 0.2 {
            for (bt, amp) in IntroView.beats {
                let age = t - bt
                if age < 0 || age > 0.9 { continue }
                let k = age / 0.9
                let rr = sz / 2 * CGFloat(1.02 + k * 0.35)
                ctx.opacity = 0.55 * amp * (1 - k) * fade * ep
                ctx.stroke(Path(ellipseIn: CGRect(x: cx - rr, y: cy - rr, width: rr * 2, height: rr * 2)),
                           with: .color(color(0xE9C66E)), lineWidth: CGFloat(2 + 2 * (1 - k)))
            }
        }

        // name
        let tp = phase(t, 1.3, 0.9)
        let ty = h * 0.74
        let fs = m * 0.085
        ctx.opacity = tp * fade
        let title = Text("GÖKTÜRKSS")
            .font(.system(size: fs, weight: .bold, design: .serif))
            .kerning(CGFloat(0.02 + 0.1 * tp) * fs)
            .foregroundColor(color(0xE6BF62))
        ctx.draw(title, at: CGPoint(x: w / 2, y: ty), anchor: .bottom)
        let lp = phase(t, 1.7, 0.8)
        let half = m * 0.27 * CGFloat(lp)
        ctx.opacity = 0.9 * lp * fade
        var line = Path()
        line.move(to: CGPoint(x: w / 2 - half, y: ty + 14))
        line.addLine(to: CGPoint(x: w / 2 + half, y: ty + 14))
        ctx.stroke(line, with: .color(color(0xC9962E)), lineWidth: 1.2)
        let ss = m * 0.032
        ctx.opacity = phase(t, 2.0, 0.7) * fade
        let sub = Text("IPTV PLAYER")
            .font(.system(size: ss, weight: .semibold))
            .kerning(ss * 0.5)
            .foregroundColor(color(0xE9DDBF))
        ctx.draw(sub, at: CGPoint(x: w / 2, y: ty + 14 + ss * 1.9), anchor: .center)
    }
}
