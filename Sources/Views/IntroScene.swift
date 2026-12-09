import SwiftUI

/// Drawing of the "Gök Ağ" opening v4 (logo v3, see IntroView). Same timeline and layout as desktop
/// src/intro.js and Android NeonIntroView.kt: navy blueprint grid, self-drawing network nodes, the emblem
/// growing inside a cyan ring, the main hit at `IntroView.hit` (light burst, shock ring, broadcast waves),
/// chrome "GÖKTÜRKSS" (Orbitron) opening from the centre with a light sweep, gold "IPTV PLAYER".
enum IntroScene {
    static func ease(_ x: Double) -> Double {
        let c = min(1, max(0, x))
        return 1 - pow(1 - c, 3)
    }

    static func easeBack(_ x0: Double) -> Double {
        let x = min(1, max(0, x0))
        let c = 1.5
        return 1 + (c + 1) * pow(x - 1, 3) + c * pow(x - 1, 2)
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
        return age < 0.6 ? amp * exp(-age * 6) : 0
    }

    static func color(_ hex: UInt32, _ a: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: a)
    }

    static let cyan = color(0x5FD3FF)
    static let cyanLight = color(0xBDEBFF)

    /// Network constellations (corners, like the logo): points 0..1 and edges (from, to, start time).
    struct Net { let pts: [CGPoint]; let edges: [(Int, Int, Double)] }
    static let nets: [Net] = {
        let boxes: [(Double, Double, Double, Double)] = [(0.62, 0, 0.38, 0.42), (0, 0.58, 0.36, 0.42), (0, 0, 0.22, 0.26), (0.8, 0.7, 0.2, 0.3)]
        return boxes.enumerated().map { k, b in
            let n = k < 2 ? 7 : 4
            let pts = (0..<n).map { i in CGPoint(x: b.0 + rnd(k * 50 + i, 1) * b.2, y: b.1 + rnd(k * 50 + i, 2) * b.3) }
            var edges: [(Int, Int, Double)] = []
            for i in 1..<n {
                var best = 0
                var bd = 9.0
                for j in 0..<i {
                    let d = hypot(pts[i].x - pts[j].x, pts[i].y - pts[j].y)
                    if d < bd { bd = d; best = j }
                }
                edges.append((best, i, 0.15 + rnd(k * 50 + i, 3) * 1.6))
            }
            if n > 4 { edges.append((1, n - 1, 1.2 + rnd(k, 4) * 0.6)) }
            return Net(pts: pts, edges: edges)
        }
    }()

    static let chromeStops = Gradient(stops: [
        .init(color: color(0xFFFFFF), location: 0), .init(color: color(0xDDE6F0), location: 0.38), .init(color: color(0x8C9CB0), location: 0.5),
        .init(color: color(0x5D6C80), location: 0.54), .init(color: color(0xB9C6D4), location: 0.62), .init(color: color(0xEEF4FA), location: 0.88),
        .init(color: color(0x9EAEC0), location: 1),
    ])
    static let goldStops = Gradient(stops: [
        .init(color: color(0xFFF1C4), location: 0), .init(color: color(0xE9C063), location: 0.5), .init(color: color(0xB07A22), location: 1),
    ])

    /// Arc as a polyline (angles in radians, 0 = right, growing clockwise on screen).
    static func arc(_ c: CGPoint, _ r: CGFloat, _ a0: Double, _ a1: Double) -> Path {
        var p = Path()
        let steps = 90
        for i in 0...steps {
            let a = a0 + (a1 - a0) * Double(i) / Double(steps)
            let pt = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }

    /// Logo-style chrome letters: cyan glow, dark edge, light-blue rim, chrome fill, optional light sweep.
    static func chrome(_ ctx: GraphicsContext, _ text: @escaping (Color) -> Text, size fs: CGFloat, at c: CGPoint, sweep: Double?) {
        let white = ctx.resolve(text(.white))
        let box = white.measure(in: CGSize(width: 10_000, height: 10_000))
        let rect = CGRect(x: c.x - box.width / 2 - fs, y: c.y - box.height / 2 - fs, width: box.width + fs * 2, height: box.height + fs * 2)
        let top = c.y - box.height * 0.3
        let bottom = c.y + box.height * 0.32
        var g = ctx
        g.addFilter(.blur(radius: fs * 0.2))
        g.draw(ctx.resolve(text(color(0x50C8FF, 0.9))), at: c)
        let dark = ctx.resolve(text(color(0x08182A)))
        let rim = ctx.resolve(text(color(0x9FE4FF)))
        for i in 0..<12 {
            let a = Double(i) * .pi / 6
            ctx.draw(dark, at: CGPoint(x: c.x + fs * 0.05 * CGFloat(cos(a)), y: c.y + fs * 0.05 * CGFloat(sin(a))))
        }
        for i in 0..<12 {
            let a = Double(i) * .pi / 6
            ctx.draw(rim, at: CGPoint(x: c.x + fs * 0.018 * CGFloat(cos(a)), y: c.y + fs * 0.018 * CGFloat(sin(a))))
        }
        var sl = ctx
        sl.clipToLayer { l in l.draw(white, at: c) }
        sl.fill(Path(rect), with: .linearGradient(chromeStops, startPoint: CGPoint(x: c.x, y: top), endPoint: CGPoint(x: c.x, y: bottom)))
        if let s = sweep, s > 0, s < 1 {
            let x = rect.minX + CGFloat(-0.2 + s * 1.4) * rect.width
            let band = Gradient(colors: [color(0xFFFFFF, 0), color(0xFFFFFF, 0.9), color(0xFFFFFF, 0)])
            sl.fill(Path(rect), with: .linearGradient(band, startPoint: CGPoint(x: x - rect.width * 0.07, y: rect.minY), endPoint: CGPoint(x: x + rect.width * 0.07, y: rect.maxY)))
        }
    }

    static func draw(_ ctx: GraphicsContext, size: CGSize, t: Double) {
        let w = size.width, h = size.height, m = min(w, h)
        guard w > 0, h > 0 else { return }
        let dur = IntroView.duration, hitT = IntroView.hit
        let fade = 1 - phase(t, dur - 0.45, 0.45)
        let b = beat(t)
        let hit = t >= hitT ? exp(-(t - hitT) * 4) : 0
        let cx = w / 2, cy = h * 0.4

        // background
        let bg = Gradient(stops: [.init(color: color(0x18406A), location: 0), .init(color: color(0x0C2340), location: 0.4),
                                  .init(color: color(0x071528), location: 0.75), .init(color: color(0x030A16), location: 1)])
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(bg, center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: max(w, h) * 0.8))

        // blueprint grid
        let cell = m * 0.085
        var grid = Path()
        var x = cx.truncatingRemainder(dividingBy: cell)
        while x < w { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: h)); x += cell }
        var y = cy.truncatingRemainder(dividingBy: cell)
        while y < h { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: w, y: y)); y += cell }
        var gc = ctx
        gc.opacity = fade * phase(t, 0, 1.6)
        let gg = Gradient(stops: [.init(color: color(0x6EBEF0, 0.16), location: 0), .init(color: color(0x6EBEF0, 0.08), location: 0.75), .init(color: color(0x6EBEF0, 0), location: 1)])
        gc.stroke(grid, with: .radialGradient(gg, center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: hypot(w, h) * 0.75), lineWidth: 1)

        // network
        for net in nets {
            for (i, j, t0) in net.edges {
                let k = phase(t, t0, 0.7)
                guard k > 0 else { continue }
                let a = CGPoint(x: net.pts[i].x * w, y: net.pts[i].y * h)
                let e = CGPoint(x: net.pts[j].x * w, y: net.pts[j].y * h)
                var p = Path(); p.move(to: a); p.addLine(to: CGPoint(x: a.x + (e.x - a.x) * k, y: a.y + (e.y - a.y) * k))
                ctx.stroke(p, with: .color(color(0x5FD3FF, 0.45 * fade * 0.9)), lineWidth: 1.2)
            }
            for (i, pt) in net.pts.enumerated() {
                let k = phase(t, 0.1 + Double(i) * 0.18, 0.5)
                guard k > 0 else { continue }
                let r = (2.2 + b * 2.5) * k
                let c = CGPoint(x: pt.x * w, y: pt.y * h)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 3.2, y: c.y - r * 3.2, width: r * 6.4, height: r * 6.4)), with: .color(color(0x5FD3FF, fade * 0.9 * k * 0.35)))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(color(0xBDEBFF, fade * 0.9 * k)))
            }
        }

        // light dust
        let sp = phase(t, 0.2, 1.2)
        for i in 0..<50 {
            let px = rnd(i, 10), py = rnd(i, 11), pr = 0.5 + rnd(i, 12) * 1.5, ph = rnd(i, 13) * 6.28, spd = 0.008 + rnd(i, 14) * 0.02
            let yy = ((py - t * spd).truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)
            let a = max(0, sp * fade * (0.2 + 0.4 * sin(t * 2 + ph)))
            let c = CGPoint(x: px * w + sin(t * 0.8 + ph) * 6, y: yy * h)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - pr, y: c.y - pr, width: pr * 2, height: pr * 2)), with: .color(color(0x9FE4FF, a)))
        }

        // emblem + halo
        let ep = phase(t, 0.5, 1.5)
        let sz = m * 0.5 * (0.88 + 0.12 * easeBack((t - 0.5) / 1.5)) * (1 + hit * 0.03 + b * 0.01)
        let R = sz / 2
        let ey = cy + (1 - ep) * m * 0.04
        let center = CGPoint(x: cx, y: ey)
        let halo = Gradient(stops: [.init(color: color(0x5FD3FF, 0.38), location: 0.15), .init(color: color(0x3C96E6, 0.14), location: 0.45), .init(color: color(0x286ED2, 0), location: 1)])
        var hc = ctx
        hc.opacity = ep * fade * min(1, 0.7 + b * 0.4 + hit * 0.6)
        hc.fill(Path(ellipseIn: CGRect(x: cx - R * 1.9, y: ey - R * 1.9, width: R * 3.8, height: R * 3.8)), with: .radialGradient(halo, center: center, startRadius: 0, endRadius: R * 1.9))
        var ic = ctx
        ic.opacity = ep * fade
        ic.draw(ctx.resolve(Image("IntroArt")), in: CGRect(x: cx - R, y: ey - R, width: sz, height: sz))
        if hit > 0.01 {
            var fc = ctx
            fc.blendMode = .plusLighter
            fc.opacity = hit * fade
            let fl = Gradient(colors: [color(0xD2F5FF, 0.55), color(0x5FD3FF, 0)])
            fc.fill(Path(ellipseIn: CGRect(x: cx - R * 1.1, y: ey - R * 1.1, width: R * 2.2, height: R * 2.2)), with: .radialGradient(fl, center: center, startRadius: 0, endRadius: R * 1.1))
        }

        // self-drawing ring
        let rp = phase(t, 0.8, 1.4)
        if rp > 0 {
            let path = arc(center, R * 1.02, .pi / 2 - .pi * rp, .pi / 2 + .pi * rp)
            ctx.stroke(path, with: .color(color(0x5FD3FF, fade * (0.18 + b * 0.25))), style: StrokeStyle(lineWidth: max(6, m * 0.012), lineCap: .round))
            ctx.stroke(path, with: .color(color(0x5FD3FF, fade * 0.9)), style: StrokeStyle(lineWidth: max(1.5, m * 0.003), lineCap: .round))
        }
        // shock ring + broadcast waves
        if t >= hitT {
            let k = min(1, (t - hitT) / 1.1)
            let rr = R * (1.02 + ease(k) * 0.9)
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - rr, y: ey - rr, width: rr * 2, height: rr * 2)), with: .color(color(0xBDEBFF, (1 - k) * 0.7 * fade)), lineWidth: 1 + 3 * (1 - k))
            for i in 0..<3 {
                let kk = min(1, max(0, (t - hitT - 0.12 - Double(i) * 0.16) / 0.9))
                guard kk > 0, kk < 1 else { continue }
                let r2 = R * (1.12 + kk * 0.5 + Double(i) * 0.07)
                for side in [0.0, Double.pi] {
                    ctx.stroke(arc(center, r2, side - 0.45, side + 0.45), with: .color(color(0x5FD3FF, (1 - kk) * 0.6 * fade)), lineWidth: 2)
                }
            }
        }
        if hit > 0.01 { ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color(0xCFF2FF, hit * 0.18 * fade))) }

        // title
        let fs = min(m * 0.1, w * 0.085)
        let titleY = ey + R * 1.06 + fs * 0.85
        let tp = phase(t, hitT - 0.05, 0.8)
        if tp > 0 {
            var tc = ctx
            let open = tp * (w * 0.5)
            tc.clip(to: Path(CGRect(x: cx - open, y: titleY - fs * 1.5, width: open * 2, height: fs * 3)))
            tc.opacity = min(1, tp * 1.4) * fade
            let sc = 1.08 - 0.08 * tp
            tc.translateBy(x: cx, y: titleY); tc.scaleBy(x: sc, y: sc); tc.translateBy(x: -cx, y: -titleY)
            let sw = (t - 2.95) / 0.9
            chrome(tc, { c in Text("GÖKTÜRKSS").font(.custom("Orbitron-Black", size: fs)).kerning(fs * 0.04).foregroundColor(c) },
                   size: fs, at: CGPoint(x: cx, y: titleY), sweep: sw)
        }
        let small = fs * 0.36
        let sy = titleY + fs * 0.95
        let lp = phase(t, 2.55, 0.8)
        if lp > 0 {
            let sub = Text("IPTV PLAYER").font(.custom("Orbitron-Bold", size: small)).kerning(small * 0.18)
            let resolved = ctx.resolve(sub.foregroundColor(.white))
            let sw = resolved.measure(in: CGSize(width: 10_000, height: 1_000)).width
            let gap = sw * 0.5 + fs * 0.12, len = fs * 1.6 * lp
            for dir in [-1.0, 1.0] {
                let x0 = cx + dir * gap, x1 = cx + dir * (gap + len)
                let bar = Gradient(colors: [color(0xE9C063, 0.9 * fade), color(0xE9C063, 0)])
                ctx.fill(Path(CGRect(x: min(x0, x1), y: sy - 1, width: abs(x1 - x0), height: 2)),
                         with: .linearGradient(bar, startPoint: CGPoint(x: x0, y: sy), endPoint: CGPoint(x: x1, y: sy)))
            }
            var sc = ctx
            sc.opacity = phase(t, 2.6, 0.6) * fade
            var glow = sc
            glow.addFilter(.blur(radius: small * 0.35))
            glow.draw(ctx.resolve(sub.foregroundColor(color(0xFFC85A, 0.45))), at: CGPoint(x: cx, y: sy))
            var gl = sc
            gl.clipToLayer { l in l.draw(resolved, at: CGPoint(x: cx, y: sy)) }
            gl.fill(Path(CGRect(x: cx - sw, y: sy - small, width: sw * 2, height: small * 2)),
                    with: .linearGradient(goldStops, startPoint: CGPoint(x: cx, y: sy - small * 0.5), endPoint: CGPoint(x: cx, y: sy + small * 0.5)))
        }
        // 2.5: "signer: HKHAN" under IPTV PLAYER.
        let gp = phase(t, 2.75, 0.5)
        if gp > 0 {
            let tiny = fs * 0.22
            let sig = Text("signer: HKHAN").font(.custom("Orbitron-Bold", size: tiny)).kerning(tiny * 0.16)
            let gy = sy + fs * 0.62 + (1 - gp) * fs * 0.15
            var sc = ctx
            sc.opacity = gp * fade * 0.95
            var glow = sc
            glow.addFilter(.blur(radius: tiny * 0.4))
            glow.draw(ctx.resolve(sig.foregroundColor(color(0x5FD3FF, 0.6))), at: CGPoint(x: cx, y: gy))
            sc.draw(ctx.resolve(sig.foregroundColor(color(0xCFE6F7, 1))), at: CGPoint(x: cx, y: gy))
        }
    }
}
