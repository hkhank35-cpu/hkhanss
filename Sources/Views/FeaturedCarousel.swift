import SwiftUI

/// Giriş: featured popular films/series, changes by itself.
struct FeaturedCarousel: View {
    let items: [Channel]
    @Environment(\.hk) private var hk
    @State private var index = 0
    private let timer = Timer.publish(every: 7, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $index) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, c in
                NavigationLink { DetailView(channel: c) } label: { slide(c, rank: i + 1) }
                    .buttonStyle(.plain)
                    .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .frame(height: 250)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: 0xF2C45A).opacity(0.25)))
        .padding(.horizontal, 16)
        .onReceive(timer) { _ in
            guard items.count > 1 else { return }
            withAnimation(.easeInOut(duration: 0.5)) { index = (index + 1) % items.count }
        }
    }

    private func slide(_ c: Channel, rank: Int) -> some View {
        ZStack(alignment: .bottomLeading) {
            // An overlay: a filling picture must not make the slide taller than the card.
            Color.clear.overlay { RemoteImage(url: c.logo).blur(radius: 18).opacity(0.55) }.clipped()
            LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0.25)], startPoint: .bottom, endPoint: .top)
            HStack(alignment: .bottom, spacing: 14) {
                RemoteImage(url: c.logo, placeholder: c.kind == .series ? "play.rectangle" : "film")
                    .frame(width: 120, height: 180).clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(color: .black.opacity(0.6), radius: 12, y: 6)
                VStack(alignment: .leading, spacing: 6) {
                    Text("🔥 POPÜLER #\(rank) · \(c.kind == .series ? "DİZİ" : "FİLM")").font(hk.f(11, .bold)).tracking(1.5).foregroundColor(Color(hex: 0xF2C45A))
                    Text(c.name).font(hk.f(20, .bold)).foregroundColor(.white).lineLimit(2)
                    HStack(spacing: 8) {
                        if c.rating > 0 { Text(String(format: "★ %.1f", c.rating)).foregroundColor(hk.gold) }
                        if !c.genre.isEmpty { Text(c.genre).lineLimit(1) }
                    }
                    .font(hk.f(12, .semibold)).foregroundColor(.white.opacity(0.8))
                    Label("İzle", systemImage: "play.fill").font(hk.f(14, .bold)).foregroundColor(.black)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Capsule().fill(Color(hex: 0xF2C45A)))
                        .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(16).padding(.bottom, 14)
        }
    }
}
