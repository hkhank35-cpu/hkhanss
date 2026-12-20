import SwiftUI

// 2.15 — İzleme Listem, sıralama + yıl filtresi, öneri rafları.

/// Film/Dizi ızgarası: filtre ve sıralama arka planda yapılır; eksik puanlar geldikçe sıra yenilenir.
@MainActor
final class VodGridModel: ObservableObject {
    struct Request: Equatable {
        var kind: Kind
        var lists: String
        var group: String?
        var query: String
        var sort: VodSort
        var year: Int?
        var versions: Int
        var imdbOn: Bool
    }
    @Published private(set) var items: [Channel] = []
    @Published private(set) var groups: [String] = []
    @Published private(set) var years: [VodSort.Year] = []
    @Published private(set) var total = 0
    @Published private(set) var loaded = false
    /// "Puanlar tamamlanıyor… 120/900"
    @Published private(set) var progress = ""

    func load(_ r: Request, store: Store) async {
        progress = ""
        if !r.query.isEmpty { try? await Task.sleep(nanoseconds: 250_000_000) }
        if Task.isCancelled { return }
        let all = r.kind == .movie ? store.movies : store.seriesCards
        total = all.count
        groups = store.groups(all)
        let q = Radio.norm(r.query.trimmed)
        let picked = await Task.detached(priority: .userInitiated) {
            all.filter { (r.group == nil || $0.group == r.group) && (q.isEmpty || Radio.norm($0.name).contains(q)) }
        }.value
        if Task.isCancelled { return }
        let base = r.kind == .movie ? Versions.shared.merge(picked) : picked
        let snap = await show(base, r)
        if Task.isCancelled || !(r.sort.needsRatings || r.sort == .year || r.year != nil) { return }
        let n = await RatingFill.run(base, snap: snap) { [weak self] done, count in
            guard let self else { return }
            await self.tick(base, r, done, count)
        }
        if Task.isCancelled { return }
        progress = ""
        if n > 0 { _ = await show(base, r) }
    }

    private func tick(_ base: [Channel], _ r: Request, _ done: Int, _ count: Int) async {
        if Task.isCancelled { return }
        progress = "Puanlar tamamlanıyor… \(done)/\(count)"
        _ = await show(base, r)
    }

    private func show(_ base: [Channel], _ r: Request) async -> RatingSnap {
        let snap = await RatingSnap.take()
        let out = await Task.detached(priority: .userInitiated) {
            (VodSort.sort(VodSort.filter(base, year: r.year, snap), r.sort, snap), VodSort.years(base, snap))
        }.value
        if !Task.isCancelled {
            items = out.0
            years = out.1
            loaded = true
        }
        return snap
    }
}

/// Seçim düğmesi görünümü (Sırala, Yıl).
struct MenuPill: View {
    let icon: String
    let text: String
    let active: Bool
    @Environment(\.hk) private var hk
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold))
            Text(text).font(hk.f(13, .bold)).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).opacity(0.7)
        }
        .foregroundColor(active ? hk.accent : .white)
        .padding(.horizontal, 14).frame(height: 36)
        .background(Capsule().fill(active ? hk.accent.opacity(0.18) : hk.card))
        .overlay(Capsule().stroke(active ? hk.accent : Color.white.opacity(0.06)))
    }
}

struct SortYearBar: View {
    @Binding var sort: VodSort
    @Binding var year: Int?
    let years: [VodSort.Year]
    let shown: Int
    @Environment(\.hk) private var hk

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Sırala", selection: $sort) { ForEach(VodSort.allCases) { m in Text(m.title).tag(m) } }
            } label: { MenuPill(icon: "arrow.up.arrow.down", text: sort.short, active: sort != .standard) }
            Menu {
                Picker("Yıl", selection: $year) {
                    Text("Tüm yıllar").tag(Int?.none)
                    ForEach(years) { y in Text("\(y.title)  (\(y.count))").tag(Int?.some(y.id)) }
                }
            } label: { MenuPill(icon: "calendar", text: yearText, active: year != nil) }
            Spacer(minLength: 0)
            Text("\(shown)").font(hk.f(12, .semibold).monospacedDigit()).foregroundColor(hk.dim)
        }
        .padding(.horizontal, 16)
    }

    private var yearText: String {
        guard let year else { return "Yıl" }
        return years.first { $0.id == year }?.title ?? (year < 0 ? "\(-year)–\(-year + 9)" : year == 0 ? "Yılı bilinmeyen" : String(year))
    }
}

// MARK: - İzleme Listem

/// Basılı tutma menüsündeki düğme.
struct WatchMenuButton: View {
    let channel: Channel
    @ObservedObject private var store = Store.shared
    var body: some View {
        if let card = store.card(for: channel) {
            let on = store.inWatchlist(card)
            Button { store.toggleWatch(card); Haptics.tap() } label: {
                Label(on ? "İzleme Listemden çıkar" : "İzleme Listeme ekle", systemImage: on ? "bookmark.slash" : "bookmark")
            }
        }
    }
}

struct WatchlistView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk
    @State private var tab = 0

    var body: some View {
        let all = store.watchChannels
        let list = tab == 0 ? all : all.filter { $0.kind == (tab == 1 ? .movie : .series) }
        ScrollView {
            if all.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "bookmark").font(.system(size: 44)).foregroundColor(hk.accent)
                    Text("İzleme listen boş").font(hk.f(18, .bold)).foregroundColor(.white)
                    Text("Bir film ya da dizinin sayfasında yer imi düğmesine dokun veya afişine basılı tut.")
                        .font(hk.f(14)).foregroundColor(hk.dim).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 40).padding(.top, 110)
            } else {
                Picker("", selection: $tab) {
                    Text("Tümü (\(all.count))").tag(0)
                    Text("Filmler").tag(1)
                    Text("Diziler").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16).padding(.vertical, 8)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108, maximum: 170), spacing: 12, alignment: .top)], spacing: 16) {
                    ForEach(list) { c in
                        NavigationLink { DetailView(channel: c) } label: { PosterCard(channel: c) }
                            .buttonStyle(.plain)
                            .contextMenu { WatchMenuButton(channel: c) }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("İzleme Listem")
    }
}

// MARK: - TMDB anahtarı (Ayarlar › Görünüm)

struct TmdbKeySection: View {
    @AppStorage("tmdbKey") private var saved = ""
    @State private var text = ""
    @State private var status = ""
    @State private var busy = false

    var body: some View {
        Section(header: Text("TMDB puanları"),
                footer: Text(status.isEmpty ? "Sunucunun TMDB puanı vermediği yapımlar için. Anahtar themoviedb.org › Ayarlar › API sayfasından ücretsiz alınır; anahtarsız da uygulama çalışır." : status)) {
            SecureField("TMDB anahtarı", text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(busy ? "Deneniyor…" : "Kaydet ve dene") { Task { await save() } }.disabled(busy || text.trimmed == saved)
        }
        .onAppear { text = saved }
    }

    private func save() async {
        let k = text.trimmed
        if k.isEmpty { saved = ""; status = "Anahtar silindi."; return }
        busy = true
        let ok = await Tmdb.test(k)
        busy = false
        if ok { saved = k; await Tmdb.shared.keyChanged() }
        status = ok ? "✓ Anahtar çalışıyor." : "Anahtar kabul edilmedi ya da internet yok; kaydedilmedi."
    }
}
