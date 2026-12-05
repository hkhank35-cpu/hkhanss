import SwiftUI

/// Giriş: "Şu an canlı maçlar · popüler ligler" and "Şu an TV'de maç veren kanallar". Refreshes every minute
/// while the home screen is visible.
struct LiveSportsSection: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.hk) private var hk
    @State private var result = LiveSports.Result()
    @State private var picking: LiveMatch?

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if !result.matches.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "⚽ Şu an canlı maçlar · tüm ligler (\(result.matches.count))").padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 12) {
                            ForEach(result.matches.prefix(40)) { item in
                                Button { tap(item) } label: { MatchCard(item: item) }.buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            if !result.channels.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "📺 Şu an TV'de maç veren kanallar (\(result.channels.count))").padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 12) {
                            ForEach(result.channels) { sc in
                                Button { play(sc.channel) } label: { SportChannelCard(item: sc) }.buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                if !store.live.isEmpty {
                    result = await LiveSports.find(live: store.live, favorites: store.favoriteChannels, playlists: store.playlists)
                }
                try? await Task.sleep(nanoseconds: 60_000_000_000)
            }
        }
        .sheet(item: $picking) { m in
            ChannelPicker(match: m, channels: LiveSports.guesses(m, live: store.live)) { c in picking = nil; play(c) }
        }
    }

    private func tap(_ item: LiveMatchItem) {
        if let c = item.channel { play(c) } else { picking = item.match }
    }

    private func play(_ c: Channel) {
        let live = store.live
        router.open(live, live.firstIndex(of: c) ?? 0)
    }
}

private struct MatchCard: View {
    let item: LiveMatchItem
    @Environment(\.hk) private var hk

    var body: some View {
        let m = item.match
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(m.league.uppercased()).font(hk.f(10, .semibold)).foregroundColor(hk.dim).lineLimit(1)
                Spacer(minLength: 6)
                Text("● " + m.clock).font(hk.f(11, .bold)).foregroundColor(Color(hex: 0xFF5A5F))
            }
            row(m.homeLogo, m.home, m.homeScore)
            row(m.awayLogo, m.away, m.awayScore)
            Text(item.channel.map { "📺 " + $0.name } ?? "Kanal seç ›").font(hk.f(11)).foregroundColor(hk.dim).lineLimit(1)
        }
        .padding(12)
        .frame(width: 230)
        .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
    }

    private func row(_ logo: String, _ name: String, _ score: String) -> some View {
        HStack(spacing: 8) {
            RemoteImage(url: logo, fit: .fit, placeholder: "soccerball").frame(width: 20, height: 20)
            Text(name).font(hk.f(14, .semibold)).foregroundColor(.white).lineLimit(1)
            Spacer(minLength: 4)
            Text(score).font(hk.f(16, .bold)).foregroundColor(hk.accent)
        }
    }
}

private struct SportChannelCard: View {
    let item: SportChannel
    @Environment(\.hk) private var hk

    var body: some View {
        HStack(spacing: 10) {
            RemoteImage(url: item.channel.logo, fit: .fit, placeholder: "tv").frame(width: 54, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.channel.name).font(hk.f(14, .semibold)).foregroundColor(.white).lineLimit(1)
                Text(item.caption).font(hk.f(11)).foregroundColor(hk.dim).lineLimit(1)
            }
        }
        .padding(12)
        .frame(width: 250, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
    }
}

/// The guide did not say which channel shows the match: the league's usual broadcasters first.
private struct ChannelPicker: View {
    let match: LiveMatch
    let channels: [Channel]
    let onPick: (Channel) -> Void
    @Environment(\.hk) private var hk
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if channels.isEmpty { Text("Listende spor kanalı bulunamadı").foregroundColor(hk.dim) }
                    ForEach(channels) { c in
                        Button { onPick(c) } label: {
                            HStack(spacing: 12) {
                                RemoteImage(url: c.logo, fit: .fit, placeholder: "tv").frame(width: 48, height: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.name).foregroundColor(.white)
                                    Text(c.group).font(.caption).foregroundColor(hk.dim)
                                }
                            }
                        }
                    }
                } footer: {
                    Text("Rehberde bu maçı veren kanal bulunamadı. Ligi genelde veren kanallar başta.")
                }
            }
            .navigationTitle("\(match.home) - \(match.away)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
        }
    }
}
