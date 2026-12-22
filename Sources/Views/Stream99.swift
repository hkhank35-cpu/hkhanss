import SwiftUI

// GÖKTÜRKSS STREAM iOS 2.16 — Android 9.9'un karşılığı: hız raporu, Aurora Premium radyo görseli.

// MARK: - Hız raporu

enum SpeedKind: String, CaseIterable {
    case home = "HOME", live = "LIVE", zap = "ZAP", movie = "MOVIE", episode = "EPISODE"

    var label: String {
        switch self {
        case .home: return "Ana ekranın hazır olması"
        case .live: return "Canlı kanal açılışı"
        case .zap: return "Kanal değiştirme"
        case .movie: return "Film başlatma"
        case .episode: return "Bölüm başlatma"
        }
    }
    /// İyi ve kötü sınırları (saniye), Android Speed.kt ile aynı.
    var good: Double {
        switch self {
        case .home, .live: return 1.5
        case .zap: return 1.0
        case .movie, .episode: return 2.0
        }
    }
    var bad: Double {
        switch self {
        case .home: return 3.5
        case .live: return 3.0
        case .zap: return 2.2
        case .movie, .episode: return 4.5
        }
    }
}

enum SpeedLog {
    private static let key = "hk_speed"

    static func mark(_ kind: SpeedKind, _ seconds: Double) {
        guard seconds > 0, seconds < 90 else { return }
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]] ?? [:]
        var list = all[kind.rawValue] ?? []
        list.append((seconds * 100).rounded() / 100)
        if list.count > 12 { list.removeFirst(list.count - 12) }
        all[kind.rawValue] = list
        UserDefaults.standard.set(all, forKey: key)
    }

    static func times(_ kind: SpeedKind) -> [Double] {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]])?[kind.rawValue] ?? []
    }

    static func typical(_ kind: SpeedKind) -> Double {
        let l = times(kind).sorted()
        return l.isEmpty ? 0 : l[l.count / 2]
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// Uygulamanın açılış anı; ana ekran ilk kez dolunca süre ölçülür.
    static let launch = Date()
    static var homeMarked = false
}

struct SpeedReportView: View {
    @Environment(\.hk) private var hk
    @State private var tick = 0

    var body: some View {
        List {
            Section(footer: Text(tip)) {
                ForEach(SpeedKind.allCases, id: \.rawValue) { k in row(k) }
            }
            Section {
                Button(role: .destructive) { SpeedLog.clear(); tick += 1 } label: { Text("Ölçümleri sıfırla") }
            }
        }
        .id(tick)
        .navigationTitle("⚡ Hız raporu")
    }

    private func row(_ k: SpeedKind) -> some View {
        let t = SpeedLog.typical(k), n = SpeedLog.times(k).count
        let color: Color = t <= k.good ? Color(hex: 0x3DDC97) : t <= k.bad ? Color(hex: 0xF5C84C) : Color(hex: 0xFF6B6B)
        let grade = t <= k.good * 0.6 ? "Çok hızlı" : t <= k.good ? "Hızlı" : t <= k.bad ? "Biraz yavaş" : "Yavaş"
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(k.label).font(hk.f(15, .semibold))
                Spacer()
                Text(t > 0 ? String(format: "%.1f sn", t).replacingOccurrences(of: ".", with: ",") : "—")
                    .font(hk.f(18, .heavy)).foregroundColor(t > 0 ? color : hk.dim)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(color).frame(width: t > 0 ? min(g.size.width, g.size.width * t / (k.bad * 1.4)) : 0)
                }
            }
            .frame(height: 6)
            Text(t > 0 ? "\(grade) · \(n) ölçüm" : "Henüz ölçüm yok: bir kez açınca burada görünür.")
                .font(hk.f(12)).foregroundColor(hk.dim)
        }
        .padding(.vertical, 4)
    }

    private var tip: String {
        let slow = SpeedKind.allCases.filter { let t = SpeedLog.typical($0); return t > $0.good }
        if slow.contains(.live) || slow.contains(.zap) { return "Canlı kanallar yavaş açılıyorsa Wi-Fi yerine daha güçlü bir bağlantı dene; sunucu yoğunsa bir süre sonra tekrar bak." }
        if !slow.isEmpty { return "Film ve bölümler yavaş başlıyorsa sunucu meşgul olabilir; ikinci açılış genelde daha hızlıdır." }
        return "Her şey hızlı görünüyor. 👍"
    }
}

// MARK: - Aurora Premium radyo görseli

/// Gece göğü, müziğe göre dalgalanan kuzey ışıkları, parıldayan yıldızlar, nefes alan hale,
/// altın vuruş halkaları ve dönen dairesel spektrum. Ses verisi okunmaz; ritim yumuşak bir sentezle üretilir.
struct AuroraView: View {
    var playing: Bool
    /// Logonun ekrandaki yarıçapı: spektrum onun çevresinde döner.
    var ring: CGFloat = 130
    private static let stars: [(CGFloat, CGFloat, CGFloat, Double, Double)] = (0..<90).map { i in
        var g = SplitMix(seed: UInt64(i * 7919 + 13))
        return (CGFloat(g.next()), CGFloat(g.next()) * 0.8, CGFloat(g.next()) * 1.3 + 0.4, g.next() * 6.28, 0.6 + g.next() * 1.6)
    }
    private static let cols: [Color] = [Color(hex: 0x4FE3C1), Color(hex: 0x6C8CFF), Color(hex: 0xC06CFF)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing)) { tl in
            Canvas { ctx, size in
                draw(&ctx, size, tl.date.timeIntervalSinceReferenceDate)
            }
        }
        .ignoresSafeArea()
        .drawingGroup()
    }

    private func bands(_ t: Double) -> (Double, Double, Double, Double) {
        let beat = pow(max(0, sin(t * .pi * 2 * 1.95)), 8)
        let bass = 0.35 + 0.5 * beat + 0.15 * sin(t * 0.7)
        let mid = max(0.1, 0.4 + 0.25 * sin(t * 3.1) * sin(t * 0.9) + 0.15 * sin(t * 7.3))
        let tre = max(0.05, 0.3 + 0.2 * sin(t * 9.7) * sin(t * 1.3) + 0.15 * sin(t * 13.1))
        return (bass, mid, tre, beat)
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        let W = size.width, H = size.height
        let t = time.truncatingRemainder(dividingBy: 10_000)
        let (bass, mid, tre, beat) = playing ? bands(t) : (0.3, 0.3, 0.2, 0)
        // 1. gece göğü
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [Color(hex: 0x070B1E), Color(hex: 0x0A0F24), Color(hex: 0x05060C)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: H)))
        // 2. yıldızlar
        for s in Self.stars {
            let a = 0.25 + 0.75 * (0.5 + 0.5 * sin(t * s.4 + s.3))
            ctx.fill(Path(ellipseIn: CGRect(x: s.0 * W, y: s.1 * H, width: s.2 * 2, height: s.2 * 2)), with: .color(.white.opacity(a)))
        }
        // 3. kuzey ışığı perdeleri
        let energy = [bass, mid, tre]
        var glow = ctx
        glow.blendMode = .plusLighter
        for i in 0..<3 {
            let base = H * (0.40 + CGFloat(i) * 0.09), amp = H * CGFloat(0.05 + energy[i] * 0.06)
            var p = Path()
            p.move(to: CGPoint(x: 0, y: H))
            var x: CGFloat = 0
            while x <= W + 14 {
                let y = base + CGFloat(sin(Double(x / W) * 6.283 * (1.2 + Double(i) * 0.35) + t * (0.35 + Double(i) * 0.18))) * amp
                    + CGFloat(sin(Double(x / W) * 17 + t * 1.3 + Double(i))) * amp * 0.25
                p.addLine(to: CGPoint(x: x, y: y))
                x += 14
            }
            p.addLine(to: CGPoint(x: W, y: H))
            p.closeSubpath()
            glow.fill(p, with: .linearGradient(Gradient(colors: [Self.cols[i].opacity(0), Self.cols[i].opacity(0.33), Self.cols[i].opacity(0)]),
                                               startPoint: CGPoint(x: 0, y: base - amp * 2), endPoint: CGPoint(x: 0, y: base + H * 0.25)))
        }
        let c = CGPoint(x: W / 2, y: H * 0.38), R = ring
        // 4. nefes alan hale
        let hr = R * CGFloat(2.1 + bass * 0.5)
        glow.fill(Path(ellipseIn: CGRect(x: c.x - hr, y: c.y - hr, width: hr * 2, height: hr * 2)),
                  with: .radialGradient(Gradient(colors: [Color(red: 0.47, green: 0.55, blue: 1).opacity(0.25 + bass * 0.2), .clear]),
                                        center: c, startRadius: R * 0.6, endRadius: hr))
        // 5. altın vuruş halkası
        if playing {
            let k = (t * 1.95).truncatingRemainder(dividingBy: 1)
            let rr = R * CGFloat(1.15 + k * 1.3)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                       with: .color(Color(hex: 0xE9C063).opacity((1 - k) * 0.5)), lineWidth: CGFloat(2.5 * (1 - k) + 0.5))
        }
        // 6. dönen dairesel spektrum
        let bars = 72, total = bars * 2, r0 = R * 1.1, rot = t * 0.08
        for j in 0..<total {
            let i = j < bars ? j : total - 1 - j
            let f = Double(i) / Double(bars)
            let band = f < 0.33 ? bass : f < 0.66 ? mid : tre
            let v = 0.15 + band * (0.5 + 0.5 * abs(sin(Double(i) * 1.7 + t * 2.3))) * (0.7 + 0.3 * sin(Double(i) * 0.37 + t * 5))
            let a = Double(j) / Double(total) * 6.283 + rot
            let len = R * 0.12 + CGFloat(v) * R * 0.5
            var p = Path()
            p.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * r0, y: c.y + CGFloat(sin(a)) * r0))
            p.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * (r0 + len), y: c.y + CGFloat(sin(a)) * (r0 + len)))
            let hue = (Double(j) / Double(total) + t * 0.05).truncatingRemainder(dividingBy: 1)
            ctx.stroke(p, with: .color(Color(hue: hue, saturation: 0.6, brightness: 1).opacity(0.55 + v * 0.45)),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        // 7. ters dönen kadran yayları
        for k in 0..<2 {
            let a0 = (k == 0 ? 1.0 : -1.0) * t * 0.4 + Double(k)
            var p = Path()
            p.addArc(center: c, radius: R * (0.98 + CGFloat(k) * 0.08), startAngle: .radians(a0), endAngle: .radians(a0 + 1.6), clockwise: false)
            ctx.stroke(p, with: .color(.white.opacity(0.28)), lineWidth: 1.5)
        }
    }
}

/// Small deterministic generator so the stars stay in place.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        return Double(z >> 11) / Double(1 << 53)
    }
}
