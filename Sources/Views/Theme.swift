import SwiftUI

/// The v6 home themes and the GÖKTÜRKSS signature themes (same colours as the Android app).
struct HKPalette: Equatable {
    let name: String
    let bg: Color
    let card: Color
    let accent: Color
    let accent2: Color
    let gold: Color
    let dim: Color
    let font: String
    /// Selected card outline: white on Aurora, accent otherwise.
    let focus: Color

    static let all: [HKPalette] = [
        HKPalette(name: "Aurora", bg: Color(hex: 0x09090F), card: Color(hex: 0x1C1B29), accent: Color(hex: 0xFF4D8D),
                  accent2: Color(hex: 0xFF8A3D), gold: Color(hex: 0xFFC56B), dim: Color(hex: 0x9C9CAE), font: "Inter", focus: .white),
        HKPalette(name: "Stream", bg: Color(hex: 0x061113), card: Color(hex: 0x0C1E20), accent: Color(hex: 0x3DF5C4),
                  accent2: Color(hex: 0xFF5468), gold: Color(hex: 0xFFD27A), dim: Color(hex: 0x8FA9A6), font: "Manrope", focus: Color(hex: 0x3DF5C4)),
        HKPalette(name: "Bento", bg: Color(hex: 0x0F0E0D), card: Color(hex: 0x1A1917), accent: Color(hex: 0xD4FF3A),
                  accent2: Color(hex: 0xFF6B5B), gold: Color(hex: 0xFFD24A), dim: Color(hex: 0xA8A39A), font: "Space Grotesk", focus: Color(hex: 0xD4FF3A)),
        // 1.7: GÖKTÜRKSS imza temaları (same palettes as Android themes_gk.xml).
        HKPalette(name: "Göktürk Altını", bg: Color(hex: 0x0A0806), card: Color(hex: 0x1A1409), accent: Color(hex: 0xE6BC5C),
                  accent2: Color(hex: 0xC9963A), gold: Color(hex: 0xFFD27A), dim: Color(hex: 0xA49A86), font: "Inter", focus: Color(hex: 0xFFE6A8)),
        HKPalette(name: "Gök Mavi", bg: Color(hex: 0x050B16), card: Color(hex: 0x0F1A2E), accent: Color(hex: 0x4FA3FF),
                  accent2: Color(hex: 0xE6BC5C), gold: Color(hex: 0xE6BC5C), dim: Color(hex: 0x93A3BC), font: "Inter", focus: Color(hex: 0x9CD0FF)),
        HKPalette(name: "Kızıl Kurt", bg: Color(hex: 0x0E0505), card: Color(hex: 0x1E0B0B), accent: Color(hex: 0xE0383E),
                  accent2: Color(hex: 0xE6BC5C), gold: Color(hex: 0xE6BC5C), dim: Color(hex: 0xB09090), font: "Inter", focus: Color(hex: 0xFF8A8A)),
        HKPalette(name: "Bozkır Yeşili", bg: Color(hex: 0x070B07), card: Color(hex: 0x121A10), accent: Color(hex: 0x8FBF5A),
                  accent2: Color(hex: 0xE6BC5C), gold: Color(hex: 0xE6BC5C), dim: Color(hex: 0x9AA58E), font: "Inter", focus: Color(hex: 0xCDEB9A)),
        // 2.1: "Ay Işığı" from logo v2 (moonlit wolf medallion): night navy, gold ring, moon blue. The default.
        HKPalette(name: "Ay Işığı", bg: Color(hex: 0x040A18), card: Color(hex: 0x0E1C3A), accent: Color(hex: 0xE3B55B),
                  accent2: Color(hex: 0x4F86D6), gold: Color(hex: 0xFFD98A), dim: Color(hex: 0x9AA8C4), font: "Inter", focus: Color(hex: 0xFFE3A3)),
        // 2.4: "Gök Ağ" from logo v3 (navy blueprint grid, cyan signal, gold accents). The default.
        HKPalette(name: "Gök Ağ", bg: Color(hex: 0x061224), card: Color(hex: 0x0F2642), accent: Color(hex: 0x5FD3FF),
                  accent2: Color(hex: 0xE9C063), gold: Color(hex: 0xF2CF7A), dim: Color(hex: 0x93A8C2), font: "Inter", focus: Color(hex: 0x9FE4FF)),
    ]

    /// Index of "Ay Işığı".
    static let ay = 7
    /// Index of "Gök Ağ" (logo v3), the default since 2.4.
    static let gokAg = 8

    static func at(_ i: Int) -> HKPalette { all[max(0, min(i, all.count - 1))] }

    func f(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        Font.custom(font, size: size).weight(weight)
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing)
    }
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = HKPalette.all[0] }
extension EnvironmentValues {
    var hk: HKPalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Remote image with a soft placeholder (poster, logo or cover).
struct RemoteImage: View {
    let url: String
    var fit: ContentMode = .fill
    var placeholder: String = "film"
    @Environment(\.hk) private var hk

    var body: some View {
        AsyncImage(url: URL(string: url)) { phase in
            switch phase {
            case .success(let img): img.resizable().aspectRatio(contentMode: fit)
            default:
                ZStack {
                    hk.card
                    Image(systemName: placeholder).font(.system(size: 22)).foregroundColor(hk.dim.opacity(0.6))
                }
            }
        }
        .clipped()
    }
}

/// Section header like "EN ÇOK İZLENENLER".
struct SectionTitle: View {
    let text: String
    @Environment(\.hk) private var hk
    var body: some View {
        Text(text.uppercased(with: Locale(identifier: "tr_TR")))
            .hkTitle(13).tracking(1.2).foregroundColor(hk.dim)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Selectable pill chip.
struct Chip: View {
    let text: String
    let selected: Bool
    let action: () -> Void
    @Environment(\.hk) private var hk
    var body: some View {
        Button(action: action) {
            Text(text).font(hk.f(14, .bold))
                .foregroundColor(selected ? hk.accent : .white)
                .padding(.horizontal, 16).frame(height: 38)
                .background(Capsule().fill(selected ? hk.accent.opacity(0.18) : hk.card))
                .overlay(Capsule().stroke(selected ? hk.accent : Color.white.opacity(0.06), lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }
}

/// Primary gradient button.
struct GradientButton: View {
    let title: String
    var icon: String?
    let action: () -> Void
    @Environment(\.hk) private var hk
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title).font(hk.f(16, .bold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity).frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 16).fill(hk.gradient))
        }
        .buttonStyle(.plain)
    }
}

/// Category picker row used by the TV / Film / Dizi / Radyo screens.
struct GroupBar: View {
    let groups: [String]
    @Binding var selected: String?
    @Environment(\.hk) private var hk
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(text: "Tümü", selected: selected == nil) { selected = nil }
                ForEach(groups, id: \.self) { g in
                    Chip(text: g, selected: selected == g) { selected = g }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - GÖKTÜRKSS oynat düğmesi: Ay Yıldız / Bozkurt / Klasik (Ayarlar › Oynatıcı)

/// Polygons drawn in a 24×24 box, filled even-odd (holes for the wolf's eyes and nose).
struct GlyphShape: Shape {
    let polys: [[CGPoint]]
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        let ox = rect.midX - 12 * s, oy = rect.midY - 12 * s
        var p = Path()
        for poly in polys where poly.count > 2 {
            p.addLines(poly.map { CGPoint(x: ox + $0.x * s, y: oy + $0.y * s) })
            p.closeSubpath()
        }
        return p
    }

    private static func arc(_ cx: Double, _ cy: Double, _ r: Double, from a0: Double, to a1: Double, steps: Int = 40) -> [CGPoint] {
        (0...steps).map { i -> CGPoint in
            let a = (a0 + (a1 - a0) * Double(i) / Double(steps)) * .pi / 180
            return CGPoint(x: cx + r * cos(a), y: cy + r * sin(a))
        }
    }

    /// Crescent (two circles) + five-pointed star pointing at it.
    static let ayYildiz = GlyphShape(polys: [
        arc(8.7, 12, 7, from: -34.05, to: -325.95) + arc(10.5, 12, 5.6, from: 44.4, to: 315.6),
        (0..<10).map { i -> CGPoint in
            let a = Double.pi + Double(i) * Double.pi / 5
            let r = i % 2 == 0 ? 3.3 : 1.33
            return CGPoint(x: 18.6 + r * cos(a), y: 12 + r * sin(a))
        },
    ])

    /// Geometric wolf head (bozkurt) with eye and nose cut-outs.
    static let kurt = GlyphShape(polys: [
        [(4.6, 2.6), (8.6, 7.4), (12, 6.4), (15.4, 7.4), (19.4, 2.6), (19.8, 10.6), (21.6, 13.6), (16.2, 16.4), (12, 21.8), (7.8, 16.4), (2.4, 13.6), (4.2, 10.6)].map { CGPoint(x: $0.0, y: $0.1) },
        [(7.6, 11), (10.8, 12.3), (8.7, 13)].map { CGPoint(x: $0.0, y: $0.1) },
        [(16.4, 11), (13.2, 12.3), (15.3, 13)].map { CGPoint(x: $0.0, y: $0.1) },
        [(10.9, 18.3), (13.1, 18.3), (12, 19.7)].map { CGPoint(x: $0.0, y: $0.1) },
    ])

    static let klasik = GlyphShape(polys: [[CGPoint(x: 9, y: 6), CGPoint(x: 9, y: 18), CGPoint(x: 18.5, y: 12)]])
}

/// The chosen play symbol (0 ay yıldız, 1 bozkurt, 2 klasik).
struct PlayGlyph: View {
    @AppStorage("playIcon") private var playIcon = 0
    var body: some View {
        (playIcon == 1 ? GlyphShape.kurt : playIcon == 2 ? GlyphShape.klasik : GlyphShape.ayYildiz)
            .fill(style: FillStyle(eoFill: true))
    }
}

/// Round gold play / pause button of the player.
struct GoldPlayButton: View {
    let paused: Bool
    var size: CGFloat = 84
    let action: () -> Void

    static let gold = LinearGradient(colors: [Color(hex: 0xFFF3C9), Color(hex: 0xE6BC5C), Color(hex: 0x9C6B19)], startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(GoldPlayButton.gold)
                Circle().stroke(Color(hex: 0xFFE6A0).opacity(0.5), lineWidth: 1.5)
                if paused {
                    PlayGlyph().frame(width: size * 0.56, height: size * 0.56)
                } else {
                    Image(systemName: "pause.fill").font(.system(size: size * 0.36, weight: .black))
                }
            }
            .foregroundColor(Color(hex: 0x1A1204))
            .frame(width: size, height: size)
            .shadow(color: Color(hex: 0xE6BC5C).opacity(0.45), radius: 16)
            .overlay(Circle().stroke(Color(hex: 0xE6BC5C).opacity(0.22), lineWidth: 5).padding(-5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 2.6 IMDb işareti, başlık boyutu

/// IMDb'nin sarı işareti + puan.
struct ImdbBadge: View {
    let rating: Double
    var size: CGFloat = 11
    var body: some View {
        HStack(spacing: size * 0.35) {
            Text("IMDb").font(.system(size: size, weight: .black)).foregroundColor(.black)
                .padding(.horizontal, size * 0.32).padding(.vertical, size * 0.08)
                .background(RoundedRectangle(cornerRadius: size * 0.22).fill(Color(hex: 0xF5C518)))
            Text(String(format: "%.1f", rating)).font(.system(size: size, weight: .heavy)).foregroundColor(.white)
        }
        .padding(.leading, size * 0.3).padding(.trailing, size * 0.55).padding(.vertical, size * 0.3)
        .background(Capsule().fill(Color(hex: 0x061224).opacity(0.85)))
    }
}

enum TitleSize {
    /// Ayarlar › Başlık yazı boyutu: 0 otomatik, 1 %70 … 5 %130.
    static func factor(_ v: Int) -> CGFloat { [1, 0.7, 0.85, 1, 1.15, 1.3][max(0, min(v, 5))] }
}

/// Başlık yazısı: seçilen boyut; sığmazsa kendiliğinden küçülür (en fazla %60).
struct HKTitle: ViewModifier {
    let size: CGFloat
    var weight: Font.Weight = .bold
    var lines = 1
    @AppStorage("titleSize") private var titleSize = 0
    @Environment(\.hk) private var hk
    func body(content: Content) -> some View {
        content.font(hk.f(size * TitleSize.factor(titleSize), weight)).lineLimit(lines).minimumScaleFactor(0.6)
    }
}
extension View {
    func hkTitle(_ size: CGFloat, _ weight: Font.Weight = .bold, lines: Int = 1) -> some View { modifier(HKTitle(size: size, weight: weight, lines: lines)) }
}
