import SwiftUI
import AVKit

/// 📊 Maç merkezi: key moments (tap = jump there), statistics, Turkish play-by-play, league table,
/// line-ups and ESPN's free videos. Same content as Android MatchDialog / desktop #pcenter.
struct MatchCenterView: View {
    @ObservedObject var watch: MatchWatch
    let playbackWall: () -> Double
    /// "tampon" / "canlı" / "yok" for a moment.
    let availability: (GoalMoment) -> String
    let onJump: (GoalMoment) -> Void
    let onVideo: (MatchVideo) -> Void
    let onRelink: () -> Void
    @Environment(\.hk) private var hk
    @Environment(\.dismiss) private var dismiss
    @State private var favTick = 0

    var body: some View {
        NavigationView {
            ScrollView {
                if let m = watch.match {
                    VStack(alignment: .leading, spacing: 10) {
                        header(m)
                        content(m)
                    }
                    .padding(16)
                } else {
                    Text("Bu kanala bağlı maç yok").foregroundColor(hk.dim).padding(30)
                }
            }
            .background(hk.bg.ignoresSafeArea())
            .navigationTitle("Maç merkezi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Maçı değiştir") { dismiss(); onRelink() }
                        if !watch.reveal { Button("Henüz izlemediğin anları göster (spoiler)") { watch.reveal = true } }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func header(_ m: LiveMatch) -> some View {
        VStack(spacing: 6) {
            Text(m.league).font(hk.f(12)).foregroundColor(hk.dim)
            HStack(alignment: .top) {
                team(m.home, m.homeLogo, m.homeId)
                Text(watch.seenScore(playbackWall: playbackWall())).font(hk.f(30, .bold)).foregroundColor(.white).padding(.top, 10)
                team(m.away, m.awayLogo, m.awayId)
            }
            Text([watch.info?.detail ?? m.clock, watch.info?.venue ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(hk.f(12)).foregroundColor(hk.dim)
        }
        .frame(maxWidth: .infinity)
    }

    private func team(_ name: String, _ logo: String, _ id: String) -> some View {
        let fav = MatchCenter.isFav(id) && favTick >= 0
        return VStack(spacing: 4) {
            AsyncImage(url: URL(string: logo)) { img in img.resizable().scaledToFit() } placeholder: { Color.clear }
                .frame(width: 44, height: 44)
            Text(name).font(hk.f(14, .bold)).foregroundColor(.white).multilineTextAlignment(.center).lineLimit(2)
            if !id.isEmpty {
                Button {
                    MatchCenter.toggleFav(id, name)
                    favTick += 1
                } label: {
                    Text(fav ? "★ Favori" : "☆ Favori").font(hk.f(12, .bold)).foregroundColor(fav ? hk.gold : hk.dim)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .overlay(Capsule().stroke(fav ? hk.gold : hk.dim.opacity(0.5)))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func section(_ t: String) -> some View {
        Text(t.uppercased(with: Locale(identifier: "tr_TR"))).font(hk.f(12, .bold)).tracking(1.2).foregroundColor(hk.accent).padding(.top, 12)
    }

    @ViewBuilder
    private func content(_ m: LiveMatch) -> some View {
        let pw = playbackWall()
        let moments = (watch.info?.moments ?? []).filter { watch.reveal || MatchCenter.seen($0, playbackWall: pw) }.reversed()
        if !moments.isEmpty {
            section("Önemli anlar")
            ForEach(Array(moments)) { mo in
                Button { dismiss(); onJump(mo) } label: {
                    HStack {
                        Text(mo.minute).font(hk.f(13, .bold).monospacedDigit()).foregroundColor(hk.dim).frame(width: 52, alignment: .leading)
                        Text(mo.label).font(hk.f(14)).foregroundColor(.white).lineLimit(1)
                        Spacer()
                        Text(availability(mo)).font(hk.f(11)).foregroundColor(hk.dim)
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        if let v = watch.info?.videos, !v.isEmpty {
            section("ESPN videoları")
            ForEach(v) { x in
                Button { dismiss(); onVideo(x) } label: {
                    Label(x.title, systemImage: "play.rectangle.fill").font(hk.f(14)).foregroundColor(.white).lineLimit(2)
                }.padding(.vertical, 4)
            }
        }
        if let s = watch.info?.stats, !s.isEmpty {
            section("İstatistik")
            ForEach(s) { x in
                let h = Double(x.home.replacingOccurrences(of: "%", with: "")) ?? 0, a = Double(x.away.replacingOccurrences(of: "%", with: "")) ?? 0
                let share = h + a > 0 ? h / (h + a) : 0.5
                VStack(spacing: 4) {
                    HStack { Text(x.home).bold(); Spacer(); Text(x.label).foregroundColor(hk.dim); Spacer(); Text(x.away).bold() }
                        .font(hk.f(13)).foregroundColor(.white)
                    GeometryReader { g in
                        HStack(spacing: 2) {
                            Capsule().fill(hk.accent).frame(width: max(4, (g.size.width - 2) * share))
                            Capsule().fill(hk.accent2)
                        }
                    }
                    .frame(height: 5)
                }
                .padding(.vertical, 3)
            }
        }
        if let c = watch.info?.commentary, !c.isEmpty {
            section("Canlı anlatım")
            ForEach(Array(c.prefix(50))) { x in
                HStack(alignment: .top) {
                    Text(x.minute.isEmpty ? "•" : x.minute).font(hk.f(12, .bold).monospacedDigit()).foregroundColor(hk.dim).frame(width: 52, alignment: .leading)
                    Text(x.text).font(hk.f(13)).foregroundColor(.white).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 3)
            }
        }
        if let t = watch.info?.standings, !t.isEmpty {
            section("Puan durumu" + ((watch.info?.standingsTitle ?? "").isEmpty ? "" : " · " + (watch.info?.standingsTitle ?? "")))
            HStack { Text("#").frame(width: 26, alignment: .leading); Text("Takım"); Spacer(); Text("O").frame(width: 28); Text("AV").frame(width: 38); Text("P").frame(width: 30) }
                .font(hk.f(11)).foregroundColor(hk.dim)
            ForEach(t) { r in
                HStack {
                    Text("\(r.rank)").frame(width: 26, alignment: .leading)
                    Text(r.team).lineLimit(1)
                    Spacer()
                    Text(r.played).frame(width: 28)
                    Text(r.gd).frame(width: 38)
                    Text(r.points).bold().frame(width: 30)
                }
                .font(hk.f(13, r.mark ? .bold : .regular).monospacedDigit())
                .foregroundColor(r.mark ? hk.accent : .white)
            }
        }
        if let l = watch.info?.lineups, !l.isEmpty {
            section("Kadrolar")
            HStack(alignment: .top, spacing: 12) {
                ForEach([true, false], id: \.self) { home in
                    VStack(alignment: .leading, spacing: 3) {
                        if let side = l.first(where: { $0.home == home }) {
                            Text(side.formation).font(hk.f(13, .bold)).foregroundColor(hk.accent)
                            ForEach(side.players, id: \.self) { p in Text(p).font(hk.f(13)).foregroundColor(.white).lineLimit(1) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// ESPN's free match videos in the system player (the live channel pauses meanwhile).
struct ESPNVideoView: UIViewControllerRepresentable {
    let url: String
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        if let u = URL(string: url) { vc.player = AVPlayer(url: u); vc.player?.play() }
        return vc
    }
    func updateUIViewController(_ vc: AVPlayerViewController, context: Context) {}
    static func dismantleUIViewController(_ vc: AVPlayerViewController, coordinator: ()) { vc.player?.pause() }
}
