import SwiftUI

/// The three v6 home themes (same colours and fonts as the Android app).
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
    ]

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
            .font(hk.f(13, .bold)).tracking(1.2).foregroundColor(hk.dim)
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
