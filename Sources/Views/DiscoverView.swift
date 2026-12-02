import SwiftUI

/// "Bugün ne izlesem?" — random film/series from your own lists, filtered by type, category and rating.
struct DiscoverView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hk) private var hk
    @AppStorage("discover_type") private var type = 0
    @AppStorage("discover_rating") private var minRating = 0
    @State private var category: String?
    @State private var pick: Channel?
    @State private var noResult = false
    @State private var spin = 0.0
    @State private var recent: [String] = []
    @State private var openDetail = false

    private let ratings: [Double] = [0, 7, 8, 8.5]

    private var pool: [Channel] {
        switch type {
        case 1: return store.movies
        case 2: return store.seriesCards
        default: return store.movies + store.seriesCards
        }
    }

    private var categories: [String] {
        var count: [String: Int] = [:]
        for c in pool where !c.group.isEmpty { count[c.group, default: 0] += 1 }
        return count.sorted { $0.value > $1.value }.map(\.key)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(text: "İçerik türü")
                    HStack(spacing: 8) {
                        ForEach(Array(["Tümü", "Filmler", "Diziler"].enumerated()), id: \.offset) { i, t in
                            Chip(text: t, selected: type == i) { type = i; category = nil }
                        }
                    }
                    SectionTitle(text: "Kategori")
                    Menu {
                        Button("Tüm kategoriler") { category = nil }
                        ForEach(categories, id: \.self) { g in Button(g) { category = g } }
                    } label: {
                        HStack {
                            Text(category ?? "Tüm kategoriler").font(hk.f(14, .bold)).foregroundColor(.white).lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.down").foregroundColor(hk.accent)
                        }
                        .padding(.horizontal, 16).frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 14).fill(hk.card))
                    }
                    SectionTitle(text: "En düşük puan")
                    HStack(spacing: 8) {
                        ForEach(Array(["Tümü", "7.0+", "8.0+", "8.5+"].enumerated()), id: \.offset) { i, t in
                            Chip(text: t, selected: minRating == i) { minRating = i }
                        }
                    }

                    if let pick {
                        resultCard(pick).transition(.scale.combined(with: .opacity))
                    } else if noResult {
                        VStack(spacing: 6) {
                            Text("Uygun içerik bulunamadı").font(hk.f(16, .bold)).foregroundColor(.white)
                            Text("Filtreleri gevşetip tekrar deneyin").font(hk.f(13)).foregroundColor(hk.dim)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 30)
                    } else {
                        Text("🎲").font(.system(size: 76)).rotationEffect(.degrees(spin))
                            .frame(maxWidth: .infinity).padding(.vertical, 24)
                    }

                    GradientButton(title: pick == nil ? "ZAR AT" : "Başka Öner", icon: "dice.fill") { roll() }
                }
                .padding(20)
            }
            .background(hk.bg.ignoresSafeArea())
            .navigationTitle("Bugün Ne İzlesem?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
            .navigationDestination(isPresented: $openDetail) {
                if let pick { DetailView(channel: pick) }
            }
        }
        .environmentObject(store)
        .environmentObject(router)
        .environment(\.hk, hk)
    }

    private func resultCard(_ c: Channel) -> some View {
        HStack(alignment: .top, spacing: 14) {
            RemoteImage(url: c.logo).frame(width: 110, height: 160).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 6) {
                Text(c.kind == .series ? "DİZİ" : "FİLM").font(hk.f(11, .bold)).tracking(1).foregroundColor(.black)
                    .padding(.horizontal, 8).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: 6).fill(hk.accent))
                Text(c.name).font(hk.f(19, .bold)).foregroundColor(.white).lineLimit(3)
                if c.rating > 0 { Text(String(format: "★ %.1f", c.rating)).font(hk.f(14, .bold)).foregroundColor(hk.gold) }
                Text([c.group, c.genre].filter { !$0.isEmpty }.joined(separator: " · ")).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(2)
                if !c.plot.isEmpty { Text(c.plot).font(hk.f(12)).foregroundColor(.white.opacity(0.85)).lineLimit(4) }
                Button { openDetail = true } label: {
                    Label("İncele", systemImage: "arrow.right.circle.fill").font(hk.f(14, .bold)).foregroundColor(hk.accent)
                }
                .padding(.top, 4)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
    }

    private func roll() {
        let min = ratings[max(0, minRating) % ratings.count]
        let candidates = pool.filter { (category == nil || $0.group == category) && (min <= 0 || $0.rating >= min) }
        guard !candidates.isEmpty else { withAnimation { pick = nil; noResult = true }; return }
        noResult = false
        var fresh = candidates.filter { !recent.contains($0.url) }
        if fresh.isEmpty { recent = []; fresh = candidates }
        let chosen = fresh.randomElement()!
        recent.append(chosen.url)
        if recent.count > 30 { recent.removeFirst() }
        withAnimation(.easeInOut(duration: 0.45)) { pick = nil; spin += 720 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            withAnimation(.spring()) { pick = chosen }
        }
    }
}
