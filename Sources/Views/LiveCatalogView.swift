import SwiftUI

/// v1.9 premium tile of the Canlı TV Kataloğu: GÖKTÜRKSS medallion, title, count, sample channel logos.
struct CatalogTile: View {
    let cat: LiveCatalog.Cat
    let items: [Channel]
    var compact = false
    @Environment(\.hk) private var hk

    private var samples: [Channel] {
        var seen = Set<String>(), out: [Channel] = []
        for c in items where !c.logo.isEmpty {
            if out.count >= 3 { break }
            if seen.insert(LiveCatalog.cleanName(c.name)).inserted { out.append(c) }
        }
        return out
    }

    var body: some View {
        HStack(spacing: compact ? 8 : 12) {
            Image(cat.image).resizable().scaledToFit()
                .frame(width: compact ? 62 : 84, height: compact ? 62 : 84)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(cat.title).font(hk.f(compact ? 15 : 18, .bold)).foregroundColor(Color(hex: 0xF2C45A))
                    .lineLimit(2).minimumScaleFactor(0.8).shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                Text("\(items.count) \(cat.id == "ozet" || cat.id == "radyo" ? "yayın" : "kanal")")
                    .font(hk.f(12)).foregroundColor(.white.opacity(0.8))
                if !samples.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(samples.prefix(compact ? 2 : 3)) { c in
                            RemoteImage(url: c.logo, fit: .fit, placeholder: "tv").padding(2)
                                .frame(width: 34, height: 24)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                        }
                    }
                    .padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: compact ? 104 : 120)
        .background(
            RoundedRectangle(cornerRadius: 18).fill(LinearGradient(
                stops: [.init(color: cat.color.opacity(0.6), location: 0), .init(color: Color(hex: 0x16110A), location: 0.55), .init(color: Color(hex: 0x080705), location: 1)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xF2C45A).opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 10, y: 6)
    }
}

/// TV tab: the catalog tiles, then every channel.
struct LiveCatalogView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk

    var body: some View {
        let m = LiveCatalog.build(store)
        let cats = LiveCatalog.cats.filter { !(m[$0.id] ?? []).isEmpty }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                NavigationLink { LiveView(kind: .live) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "tv.fill").font(.system(size: 22)).foregroundColor(Color(hex: 0xF2C45A))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tüm Kanallar").font(hk.f(16, .bold)).foregroundColor(.white)
                            Text("\(store.live.count) kanal · kategoriler").font(hk.f(12)).foregroundColor(hk.dim)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundColor(hk.accent)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
                }
                .buttonStyle(.plain)
                SectionTitle(text: "◆ Canlı TV Kataloğu")
                if store.loading && cats.isEmpty { ProgressView().frame(maxWidth: .infinity).padding(40) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 12)], spacing: 12) {
                    ForEach(cats) { c in
                        NavigationLink { LiveView(kind: c.id == "radyo" ? .radio : .live, preset: m[c.id], title: c.title) } label: {
                            CatalogTile(cat: c, items: m[c.id] ?? [], compact: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !cats.isEmpty {
                    NavigationLink { CatalogOrderPicker() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.up.arrow.down").foregroundColor(hk.accent)
                            Text("Kanal sırasını düzenle").font(hk.f(15, .semibold)).foregroundColor(.white)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(hk.dim)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Canlı TV")
        .refreshable { await store.refresh() }
    }
}

/// Giriş: the catalog as a horizontal row.
struct CatalogHomeRow: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk

    var body: some View {
        let m = LiveCatalog.build(store)
        let cats = LiveCatalog.cats.filter { !(m[$0.id] ?? []).isEmpty }
        if !cats.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "◆ Canlı TV Kataloğu").padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(cats) { c in
                            NavigationLink { LiveView(kind: c.id == "radyo" ? .radio : .live, preset: m[c.id], title: c.title) } label: {
                                CatalogTile(cat: c, items: m[c.id] ?? []).frame(width: 260)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 4)
                }
            }
        }
    }
}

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
            RemoteImage(url: c.logo).frame(maxWidth: .infinity, maxHeight: .infinity).blur(radius: 18).opacity(0.55).clipped()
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

/// 2.2: choose a catalog section whose channel order to edit.
struct CatalogOrderPicker: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk

    var body: some View {
        let m = LiveCatalog.build(store)
        List {
            ForEach(LiveCatalog.cats.filter { !(m[$0.id] ?? []).isEmpty }) { c in
                NavigationLink { CatalogOrderView(id: c.id) } label: {
                    HStack {
                        Image(c.image).resizable().scaledToFit().frame(width: 36, height: 36)
                        Text(c.title).font(hk.f(16, .semibold))
                        Spacer()
                        if !LiveCatalog.userOrder(c.id).isEmpty { Text("özel sıra").font(hk.f(12)).foregroundColor(hk.accent) }
                    }
                }
                .listRowBackground(hk.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Kanal sırası")
    }
}

/// 2.2: channel order of one Canlı TV Kataloğu section — drag (≡), A→Z, list order, suggested order, reset.
struct CatalogOrderView: View {
    let id: String
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [LiveCatalog.Entry] = []
    @State private var changed = false

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(text: "A → Z", selected: false) {
                            rows.sort { $0.name.compare($1.name, options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "tr_TR")) == .orderedAscending }
                            changed = true
                        }
                        Chip(text: "Liste sırası", selected: false) { let p = listPos(); rows.sort { (p[$0.key] ?? Int.max) < (p[$1.key] ?? Int.max) }; changed = true }
                        if let def = LiveCatalog.defaultOrder[id] {
                            Chip(text: "Önerilen sıra", selected: false) {
                                var d: [String: Int] = [:]
                                for (i, k) in def.enumerated() where d[k] == nil { d[k] = i }
                                let p = listPos()
                                rows.sort { a, b in
                                    let da = d[a.key] ?? Int.max, db = d[b.key] ?? Int.max
                                    return da != db ? da < db : (p[a.key] ?? Int.max) < (p[b.key] ?? Int.max)
                                }
                                changed = true
                            }
                        }
                        Chip(text: "Sıfırla", selected: false) { LiveCatalog.setOrder(id, []); rows = LiveCatalog.channels(id, store); changed = false }
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(Color.clear)
            }
            Section(footer: Text("Sağdaki ≡ ile sürükleyerek sırala.").font(hk.f(12))) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    HStack(spacing: 10) {
                        Text("\(i + 1)").font(hk.f(13, .bold)).foregroundColor(hk.dim).frame(width: 28, alignment: .trailing)
                        RemoteImage(url: r.sample.logo, fit: .fit, placeholder: "tv").frame(width: 46, height: 30)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(hk.f(15, .semibold)).foregroundColor(.white).lineLimit(1)
                            if r.count > 1 { Text("\(r.count) kaynak").font(hk.f(11)).foregroundColor(hk.dim) }
                        }
                    }
                    .listRowBackground(hk.card)
                }
                .onMove { from, to in rows.move(fromOffsets: from, toOffset: to); changed = true }
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle(LiveCatalog.title(id))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Kaydet") { if changed { LiveCatalog.setOrder(id, rows.map { $0.key }) }; store.objectWillChange.send(); dismiss() }
            }
        }
        .onAppear { if rows.isEmpty { rows = LiveCatalog.channels(id, store) } }
    }

    private func listPos() -> [String: Int] {
        var m: [String: Int] = [:]
        for (i, c) in (store.live + store.radios).enumerated() { let k = LiveCatalog.key(c); if m[k] == nil { m[k] = i } }
        return m
    }
}
