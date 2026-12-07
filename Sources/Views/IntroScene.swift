import SwiftUI

/// Drawing of the "Ay Işığı" opening (see IntroView). Same timeline and layout as desktop src/intro.js and
/// Android NeonIntroView.kt.
enum IntroScene {
    static func ease(_ x: Double) -> Double {
        let c = min(1, max(0, x))
        return 1 - pow(1 - c, 3)
    }

    static func easeBack(_ x0: Double) -> Double {
        let x = min(1, max(0, x0))
        let c = 1.4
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
        return age < 0.5 ? amp * exp(-age * 7) : 0
    }

    static func color(_ hex: UInt32, _ a: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: a)
    }

    /// Jagged mountain ridge, 0 = high … 1 = low, deterministic.
    static func ridge(_ n: Int, _ peaks: Int, _ seed: Int) -> [Double] {
        var ks: [(Double, Double)] = [(0, 0.4 + rnd(seed, 0) * 0.5)]
        for i in 1..<peaks {
            let x = Double(i) / Double(peaks) + (rnd(seed, i * 3 + 1) - 0.5) * 0.4 / Double(peaks)
            let y = i % 2 == 1 ? rnd(seed, i * 3 + 2) * 0.25 : 0.55 + rnd(seed, i * 3 + 2) * 0.45
            ks.append((x, y))
        }
        ks.append((1, 0.4 + rnd(seed, 999) * 0.5))
        return (0...n).map { i in
            let x = Double(i) / Double(n)
            var j = 0
            while j < ks.count - 2 && ks[j + 1].0 < x { j += 1 }
            let k = (x - ks[j].0) / max(1e-6, ks[j + 1].0 - ks[j].0)
            return 1 - (ks[j].1 + (ks[j + 1].1 - ks[j].1) * k) + (rnd(seed, 2000 + i) - 0.5) * 0.06
        }
    }

    static let far = ridge(120, 9, 31)
    static let near = ridge(160, 13, 57)

    static let goldStops = Gradient(stops: [
        .init(color: color(0xFFF0B8), location: 0), .init(color: color(0xE3B55B), location: 0.3), .init(color: color(0x8A5A16), location: 0.55),
        .init(color: color(0xF2CF7A), location: 0.75), .init(color: color(0x9C6A1E), location: 1),
    ])
    static let silverStops = Gradient(stops: [
        .init(color: color(0xFFFFFF), location: 0), .init(color: color(0xE4E8EF), location: 0.3), .init(color: color(0x9AA3B2), location: 0.5),
        .init(color: color(0x6E7788), location: 0.53), .init(color: color(0xC4CAD4), location: 0.6), .init(color: color(0xF4F6F9), location: 0.85),
        .init(color: color(0xA7AFBC), location: 1),
    ])

    /// Arc as a polyline (angles in radians, 0 = right, growing clockwise on screen).
    static func arc(_ c: CGPoint, _ r: CGFloat, _ a0: Double, _ a1: Double) -> Path {
        var p = Path()
        let steps = 120
        for i in 0...steps {
            let a = a0 + (a1 - a0) * Double(i) / Double(steps)
            let pt = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }

    /// Logo-style metal letters: blue glow, dark outer edge, gold outline, chrome-silver fill, optional light sweep.
    static func metal(_ ctx: GraphicsContext, _ text: @escaping (Color) -> Text, size fs: CGFloat, at c: CGPoint, sweep: Double?) {
        let white = ctx.resolve(text(.white))
        let box = white.measure(in: CGSize(width: 10_000, height: 10_000))
        let rect = CGRect(x: c.x - box.width / 2 - fs, y: c.y - box.height / 2 - fs, width: box.width + fs * 2, height: box.height + fs * 2)
        let top = c.y - box.height * 0.3
        let bottom = c.y + box.height * 0.32
        // glow
        var g = ctx
        g.addFilter(.blur(radius: fs * 0.22))
        g.draw(ctx.resolve(text(color(0x2A5CC0, 0.95))), at: c)
        // dark outer edge
        let dark = ctx.resolve(text(color(0x050A14)))
        for i in 0..<12 {
            let a = Double(i) * .pi / 6
            ctx.draw(dark, at: CGPoint(x: c.x + fs * 0.07 * CGFloat(cos(a)), y: c.y + fs * 0.07 * CGFloat(sin(a)) + fs * 0.03))
        }
        // gold outline
        var gl = ctx
        gl.clipToLayer { l in
            for i in 0..<12 {
                let a = Double(i) * .pi / 6
                l.draw(white, at: CGPoint(x: c.x + fs * 0.038 * CGFloat(cos(a)), y: c.y + fs * 0.038 * CGFloat(sin(a))))
            }
        }
        gl.fill(Path(rect), with: .linearGradient(goldStops, startPoint: CGPoint(x: c.x, y: top - fs * 0.1), endPoint: CGPoint(x: c.x, y: bottom + fs * 0.05)))
        // chrome-silver fill + sweep
        var sl = ctx
        sl.clipToLayer { l in l.draw(white, at: c) }
        sl.fill(Path(rect), with: .linearGradient(silverStops, startPoint: CGPoint(x: c.x, y: top), endPoint: CGPoint(x: c.x, y: bottom)))
        if let s = sweep, s > 0, s < 1 {
            let x = rect.minX + CGFloat(-0.2 + s * 1.4) * rect.width
            let band = Gradient(colors: [color(0xFFFFFF, 0), color(0xFFFFFF, 0.85), color(0xFFFFFF, 0)])
            sl.fill(Path(rect), with: .linearGradient(band, startPoint: CGPoint(x: x - rect.width * 0.08, y: rect.minY), endPoint: CGPoint(x: x + rect.width * 0.08, y: rect.maxY)))
        }
    }

    static func goldBar(_ ctx: GraphicsContext, _ x0: CGFloat, _ x1: CGFloat, _ y: CGFloat, _ th: CGFloat) {
        var p = Path()
        p.move(to: CGPoint(x: x0, y: y)); p.addLine(to: CGPoint(x: x1, y: y - th)); p.addLine(to: CGPoint(x: x1, y: y + th)); p.closeSubpath()
        let g = Gradient(stops: [.init(color: color(0xE3B55B, 0), location: 0), .init(color: color(0xE3B55B), location: 0.5), .init(color: color(0xFFF0B8), location: 1)])
        ctx.fill(p, with: .linearGradient(g, startPoint: CGPoint(x: x0, y: y), endPoint: CGPoint(x: x1, y: y)))
    }

    static func draw(_ context: GraphicsContext, size: CGSize, t: Double) {
        var ctx = context
        let w = size.width
        let h = size.height
        let m = min(w, h)
        let fade = 1 - phase(t, IntroView.duration - 0.45, 0.45)
        let b = beat(t)
        let cx = w / 2
        let cy = h * (h > w ? 0.3 : 0.32)
        let full = Path(CGRect(origin: .zero, size: size))

        // night sky
        let sky = Gradient(stops: [.init(color: color(0x16305E), location: 0), .init(color: color(0x0A1834), location: 0.35),
                                   .init(color: color(0x050C1E), location: 0.7), .init(color: color(0x02050C), location: 1)])
        ctx.fill(full, with: .radialGradient(sky, center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: max(w, h) * 0.85))

        // stars
        let sp = phase(t, 0, 1.2)
        for i in 0..<150 {
            let r = CGFloat(0.3 + rnd(i, 3) * rnd(i, 6) * 1.6)
            let x = CGFloat(rnd(i, 1)) * w
            let y = CGFloat(rnd(i, 2) * 0.8) * h
            ctx.opacity = sp * fade * (0.35 + 0.65 * (0.5 + 0.5 * sin(t * (0.6 + rnd(i, 5) * 2.4) + rnd(i, 4) * 6.28)))
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color(0xDCE8FF)))
        }

        // moon glow behind the emblem
        let ep = phase(t, 0.1, 1.4)
        let sz = m * 0.44 * CGFloat(0.86 + 0.14 * easeBack((t - 0.1) / 1.4)) * CGFloat(1 + b * 0.015)
        let r = sz / 2
        let ey = cy + CGFloat(1 - ep) * m * 0.06
        ctx.opacity = ep * fade * (0.75 + b * 0.5)
        let halo = Gradient(stops: [.init(color: color(0x96C8FF, 0.42), location: 0.17), .init(color: color(0x4682F0, 0.16), location: 0.45), .init(color: color(0x285AC8, 0), location: 1)])
        ctx.fill(Path(ellipseIn: CGRect(x: cx - r * 2.3, y: ey - r * 2.3, width: r * 4.6, height: r * 4.6)),
                 with: .radialGradient(halo, center: CGPoint(x: cx, y: ey), startRadius: 0, endRadius: r * 2.3))

        // mountains, pines, mist
        let ma = phase(t, 0, 1) * fade
        func layer(_ pts: [Double], _ top: CGFloat, _ amp: CGFloat, _ lift: CGFloat) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: 0, y: h))
            for (i, v) in pts.enumerated() { p.addLine(to: CGPoint(x: CGFloat(i) / CGFloat(pts.count - 1) * w, y: h * top + CGFloat(v) * h * amp - lift)) }
            p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
            return p
        }
        ctx.opacity = ma
        // tall phone screens: lower, flatter hills so the peaks do not turn into spikes
        let tall = h > w * 1.2
        let nearTop: CGFloat = tall ? 0.86 : 0.8
        let nearAmp: CGFloat = tall ? 0.07 : 0.13
        let farP = layer(far, tall ? 0.75 : 0.66, tall ? 0.11 : 0.2, CGFloat(phase(t, 0, 1.6)) * 0.015 * h)
        ctx.fill(farP, with: .color(color(0x0A1A3C)))
        ctx.stroke(farP, with: .color(color(0xA0CDFF, 0.28)), lineWidth: 1.2)
        let nearP = layer(near, nearTop, nearAmp, 0)
        ctx.fill(nearP, with: .color(color(0x040B1A)))
        ctx.stroke(nearP, with: .color(color(0x8CBEFF, 0.12)), lineWidth: 1.2)
        var pines = Path()
        for i in 0..<70 {
            let px = rnd(i, 21)
            let ph = CGFloat(0.5 + rnd(i, 22) * 0.8)
            let j = Int(px * Double(near.count - 1))
            let x = CGFloat(px) * w
            let y = h * nearTop + CGFloat(near[j]) * h * nearAmp + 2
            let th = min(h * 0.045, w * 0.07) * ph
            let tw = th * 0.32
            for k in 0..<3 {
                let yy = y - th * CGFloat(k) * 0.3
                let s = 1 - CGFloat(k) * 0.22
                pines.move(to: CGPoint(x: x - tw * s, y: yy)); pines.addLine(to: CGPoint(x: x, y: yy - th * 0.55)); pines.addLine(to: CGPoint(x: x + tw * s, y: yy)); pines.closeSubpath()
            }
        }
        ctx.fill(pines, with: .color(color(0x040B1A)))
        for i in 0..<3 {
            let x = CGFloat((Double(i) * 0.37 + t * (0.018 + Double(i) * 0.006)).truncatingRemainder(dividingBy: 1.4) - 0.2) * w
            let y = h * (0.86 + CGFloat(i) * 0.04)
            let mist = Gradient(colors: [color(0x78A0E6, 0.10), color(0x78A0E6, 0)])
            ctx.fill(full, with: .radialGradient(mist, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: w * 0.35))
        }

        // rising silver-blue motes + gold dust
        for i in 0..<60 {
            let speed = 0.012 + rnd(i, 35) * 0.03
            var y = (rnd(i, 32) - t * speed).truncatingRemainder(dividingBy: 1)
            if y < 0 { y += 1 }
            let rr = CGFloat(0.6 + rnd(i, 33) * 1.6)
            let x = CGFloat(rnd(i, 31)) * w + CGFloat(sin(t + rnd(i, 34) * 6.28)) * 8
            ctx.opacity = max(0, sp * fade * (0.25 + 0.45 * sin(t * 2 + rnd(i, 34) * 6.28)))
            ctx.fill(Path(ellipseIn: CGRect(x: x - rr, y: CGFloat(y) * h - rr, width: rr * 2, height: rr * 2)),
                     with: .color(rnd(i, 36) < 0.45 ? color(0xF6DFA0) : color(0xB8D8FF)))
        }

        // the moon-and-wolf window, with a moonlight sweep
        let rect = CGRect(x: cx - r, y: ey - r, width: sz, height: sz)
        let img = ctx.resolve(Image("IntroArt"))
        ctx.opacity = ep * fade
        let swp = (t - 1.55) / 1.0
        if swp > 0 && swp < 1 {
            let sx = rect.minX - sz * 0.6 + CGFloat(swp) * sz * 2.2
            let shine = Gradient(colors: [color(0xDCEBFF, 0), color(0xDCEBFF, 0.45), color(0xDCEBFF, 0)])
            ctx.drawLayer { layer in
                layer.draw(img, in: rect)
                layer.blendMode = .sourceAtop
                layer.fill(Path(rect), with: .linearGradient(shine, startPoint: CGPoint(x: sx - sz * 0.22, y: rect.minY),
                                                             endPoint: CGPoint(x: sx + sz * 0.22, y: rect.minY + sz * 0.45)))
            }
        } else {
            ctx.draw(img, in: rect)
        }

        // gold double ring drawing itself from the top towards both sides
        let rp = phase(t, 0.35, 1.2)
        let center = CGPoint(x: cx, y: ey)
        if rp > 0 {
            let a0 = -Double.pi / 2 - Double.pi * rp
            let a1 = -Double.pi / 2 + Double.pi * rp
            let gold = GraphicsContext.Shading.linearGradient(goldStops, startPoint: CGPoint(x: cx - r, y: ey - r), endPoint: CGPoint(x: cx + r, y: ey + r))
            var glow = ctx
            glow.opacity = fade * (0.35 + b * 0.5)
            glow.addFilter(.blur(radius: 5 + CGFloat(b) * 6))
            glow.stroke(arc(center, r * 1.03, a0, a1), with: .color(color(0xFFD278)), lineWidth: max(4, m * 0.01))
            ctx.opacity = fade
            ctx.stroke(arc(center, r * 1.03, a0, a1), with: gold, style: StrokeStyle(lineWidth: max(2.5, m * 0.006), lineCap: .round))
            ctx.stroke(arc(center, r * 1.075, a0, a1), with: gold, lineWidth: max(1, m * 0.0018))
            if rp > 0.98 {
                for i in 0..<4 {
                    let a = -Double.pi / 2 + Double(i) * Double.pi / 2
                    let px = cx + CGFloat(cos(a)) * r * 1.052
                    let py = ey + CGFloat(sin(a)) * r * 1.052
                    let d = m * 0.011
                    let ca = CGFloat(cos(a)), sa = CGFloat(sin(a))
                    func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: px + u * ca - v * sa, y: py + u * sa + v * ca) }
                    var p = Path()
                    p.move(to: pt(-d, 0)); p.addLine(to: pt(0, -d * 0.6)); p.addLine(to: pt(d, 0)); p.addLine(to: pt(0, d * 0.6)); p.closeSubpath()
                    ctx.fill(p, with: gold)
                }
            }
        }
        // beat rings (gold, then moon blue)
        if t > 0.2 {
            for (n, bt) in IntroView.beats.enumerated() {
                let age = t - bt.0
                if age < 0 || age > 1 { continue }
                let rr = r * CGFloat(1.08 + age * 0.4)
                ctx.opacity = 0.5 * bt.1 * (1 - age) * fade * ep
                ctx.stroke(Path(ellipseIn: CGRect(x: cx - rr, y: ey - rr, width: rr * 2, height: rr * 2)),
                           with: .color(n % 2 == 1 ? color(0x9FCBFF) : color(0xE9C66E)), lineWidth: CGFloat(1.5 + 2.5 * (1 - age)))
            }
        }

        // the name, like the logo
        let fs = min(m * 0.118, w * 0.1)
        let titleY = ey + r * 1.075 + fs * 0.42 + fs * 0.62
        let tp = phase(t, 1.2, 1.0)
        if tp > 0 {
            var tc = ctx
            let open = CGFloat(tp) * (w * 0.5)
            tc.clip(to: Path(CGRect(x: cx - open, y: titleY - fs * 1.5, width: open * 2, height: fs * 3)))
            tc.opacity = min(1, tp * 1.4) * fade
            tc.translateBy(x: 0, y: CGFloat(1 - tp) * fs * 0.12)
            metal(tc, { c in Text("GÖKTÜRKSS").font(.custom("Cinzel-Black", size: fs)).kerning(fs * 0.02).foregroundColor(c) },
                  size: fs, at: CGPoint(x: cx, y: titleY), sweep: (t - 2.35) / 0.95)
        }
        let sy = titleY + fs * 0.72
        let fl = phase(t, 2.0, 0.35) * (1 - phase(t, 2.6, 1.6) * 0.55)
        if fl > 0 {
            var f = ctx
            f.opacity = fl * fade
            f.translateBy(x: cx, y: sy - fs * 0.3)
            f.scaleBy(x: 1, y: 0.12)
            let fg = Gradient(stops: [.init(color: color(0xC8E6FF, 0.9), location: 0), .init(color: color(0x5AA0FF, 0.55), location: 0.08), .init(color: color(0x2864FF, 0), location: 1)])
            f.fill(Path(ellipseIn: CGRect(x: -fs * 2.6, y: -fs * 2.6, width: fs * 5.2, height: fs * 5.2)),
                   with: .radialGradient(fg, center: .zero, startRadius: 0, endRadius: fs * 2.6))
        }
        let lp = phase(t, 1.9, 0.8)
        if lp > 0 {
            let small = fs * 0.34
            let sub: (Color) -> Text = { c in Text("IPTV PLAYER").font(.custom("Cinzel-Bold", size: small)).kerning(small * 0.22).foregroundColor(c) }
            let sw = ctx.resolve(sub(.white)).measure(in: CGSize(width: 10_000, height: 1_000)).width
            let gap = sw * 0.5 + fs * 0.25
            let len = fs * 1.9 * CGFloat(lp)
            ctx.opacity = fade
            goldBar(ctx, cx - gap - len, cx - gap, sy, fs * 0.025)
            goldBar(ctx, cx + gap + len, cx + gap, sy, fs * 0.025)
            var sc = ctx
            sc.opacity = phase(t, 2.05, 0.7) * fade
            metal(sc, sub, size: small, at: CGPoint(x: cx, y: sy), sweep: nil)
        }
        // winged gold wolf head
        let wp = phase(t, 2.5, 0.7)
        if wp > 0 {
            let wy = sy + fs * 0.85
            let s = fs * 0.62 * CGFloat(0.9 + 0.1 * wp)
            ctx.opacity = wp * fade
            let wolfRect = CGRect(x: cx - s / 2, y: wy - s / 2, width: s, height: s)
            let wg = Gradient(stops: [.init(color: color(0xFFF0B8), location: 0), .init(color: color(0xE3B55B), location: 0.45), .init(color: color(0x8A5A16), location: 1)])
            ctx.fill(GlyphShape.kurt.path(in: wolfRect), with: .linearGradient(wg, startPoint: CGPoint(x: cx, y: wolfRect.minY), endPoint: CGPoint(x: cx, y: wolfRect.maxY)), style: FillStyle(eoFill: true))
            let wl = fs * 1.5 * CGFloat(wp)
            for dir in [-1.0, 1.0] {
                for k in 0..<3 {
                    let kk = CGFloat(k)
                    let x0 = cx + CGFloat(dir) * s * 0.55
                    let x1 = cx + CGFloat(dir) * (s * 0.55 + wl * (1 - kk * 0.22))
                    let y0 = wy - s * 0.05 + kk * s * 0.18
                    var p = Path()
                    p.move(to: CGPoint(x: x0, y: y0 - s * 0.05)); p.addLine(to: CGPoint(x: x1, y: y0 - s * 0.16 - kk * s * 0.02)); p.addLine(to: CGPoint(x: x0, y: y0 + s * 0.03)); p.closeSubpath()
                    let g = Gradient(colors: [color(0xF2CF7A), color(0xE3B55B, 0)])
                    ctx.fill(p, with: .linearGradient(g, startPoint: CGPoint(x: x0, y: y0), endPoint: CGPoint(x: x1, y: y0)))
                }
            }
        }
    }
}
