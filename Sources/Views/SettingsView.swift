import SwiftUI

/// Premium, simple settings: a profile card, quick toggles and a short list of categories.
struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk
    @AppStorage("theme") private var theme = 0
    @AppStorage("rotation") private var rotation = 0
    @AppStorage("introSound") private var introSound = true
    @AppStorage("playIcon") private var playIcon = 0
    @State private var confirmClear = false

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                profileCard
                quickTiles
                VStack(spacing: 0) {
                    category("list.bullet.rectangle.fill", 0xFF4D8D, "Listelerim", "\(store.playlists.count) liste · \(store.live.count) kanal") { ListsSettingsView() }
                    category("play.circle.fill", 0xE6BC5C, "Oynatıcı", "Oynat düğmesi, ekran yönü") { PlayerSettingsView() }
                    category("paintpalette.fill", 0x3DF5C4, "Görünüm", HKPalette.at(theme).name + " teması") { AppearanceSettingsView() }
                    category("info.circle.fill", 0x8FA9A6, "Hakkında", "Sürüm \(version)", last: true) { AboutSettingsView() }
                }
                .background(RoundedRectangle(cornerRadius: 20).fill(hk.card))
                Button(role: .destructive) { confirmClear = true } label: {
                    Label("İzleme geçmişini temizle", systemImage: "trash").font(hk.f(15, .semibold))
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 16).fill(hk.card))
                }
            }
            .padding(16)
        }
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Ayarlar")
        .confirmationDialog("İzleme geçmişi ve kaldığınız yerler silinsin mi?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Sil", role: .destructive) { store.clearHistory() }
        }
    }

    private var profileCard: some View {
        HStack(spacing: 14) {
            Image("Emblem").resizable().scaledToFit().frame(width: 64, height: 64)
                .shadow(color: Color(hex: 0xE6BC5C).opacity(0.5), radius: 12)
            VStack(alignment: .leading, spacing: 4) {
                Text("GÖKTÜRKSS").font(.system(size: 22, weight: .bold, design: .serif))
                    .foregroundStyle(GoldPlayButton.gold)
                Text("Premium · v\(version)").font(hk.f(13, .semibold)).foregroundColor(.white.opacity(0.85))
                Text("Cihaz: \(RemoteConfig.deviceId)").font(.system(size: 12, design: .monospaced)).foregroundColor(hk.dim)
            }
            Spacer()
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(LinearGradient(colors: [Color(hex: 0x2A2110), hk.card], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: 0xE6BC5C).opacity(0.35), lineWidth: 1))
    }

    private var quickTiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            tile(introSound ? "speaker.wave.2.fill" : "speaker.slash.fill", "Açılış müziği", introSound ? "Açık" : "Kapalı", introSound) { introSound.toggle() }
            tile("rotate.right.fill", "Ekran yönü", ["Otomatik", "Hep yatay", "Hep dikey"][max(0, min(rotation, 2))], rotation != 0) { rotation = (rotation + 1) % 3 }
            tile("paintpalette.fill", "Tema", HKPalette.at(theme).name, true) { theme = (theme + 1) % HKPalette.all.count }
            tile(playIcon == 1 ? "pawprint.fill" : playIcon == 2 ? "play.fill" : "moon.stars.fill", "Oynat düğmesi",
                 ["Ay Yıldız", "Bozkurt", "Klasik"][max(0, min(playIcon, 2))], true) { playIcon = (playIcon + 1) % 3 }
        }
    }

    private func tile(_ icon: String, _ title: String, _ value: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold))
                    .foregroundColor(on ? .black : .white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(on ? AnyShapeStyle(GoldPlayButton.gold) : AnyShapeStyle(Color.white.opacity(0.08))))
                Text(title).font(hk.f(14, .bold)).foregroundColor(.white)
                Text(value).font(hk.f(12)).foregroundColor(hk.dim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18).fill(hk.card))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(on ? Color(hex: 0xE6BC5C).opacity(0.35) : Color.white.opacity(0.05)))
        }
        .buttonStyle(.plain)
    }

    private func category<D: View>(_ icon: String, _ color: UInt32, _ title: String, _ sub: String, last: Bool = false, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: color).opacity(0.85)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(hk.f(16, .bold)).foregroundColor(.white)
                    Text(sub).font(hk.f(12)).foregroundColor(hk.dim).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundColor(hk.dim)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .overlay(alignment: .bottom) {
                if !last { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1).padding(.leading, 64) }
            }
        }
        .buttonStyle(.plain)
    }
}

struct ListsSettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk
    @State private var adding = false

    var body: some View {
        List {
            Section {
                ForEach(store.playlists) { p in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.name).font(hk.f(15, .bold))
                        Text(p.type == .xtream ? "Xtream · \(p.server)" : "M3U · \(p.url)").font(hk.f(12)).foregroundColor(hk.dim).lineLimit(1)
                    }
                }
                .onDelete { idx in idx.map { store.playlists[$0] }.forEach(store.removePlaylist) }
                Button { adding = true } label: { Label("Liste Ekle", systemImage: "plus.circle.fill") }
                Button { Task { await store.refresh() } } label: {
                    HStack {
                        Label("Listeleri Yenile", systemImage: "arrow.clockwise")
                        if store.loading { Spacer(); ProgressView() }
                    }
                }
            } footer: { Text("Silmek için sola kaydırın.") }
        }
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Listelerim")
        .sheet(isPresented: $adding) { AddPlaylistView() }
    }
}

struct PlayerSettingsView: View {
    @Environment(\.hk) private var hk
    @AppStorage("rotation") private var rotation = 0
    @AppStorage("playIcon") private var playIcon = 0

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    ForEach(0..<3, id: \.self) { i in
                        Button { playIcon = i } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle().fill(GoldPlayButton.gold)
                                    (i == 1 ? GlyphShape.kurt : i == 2 ? GlyphShape.klasik : GlyphShape.ayYildiz)
                                        .fill(Color(hex: 0x1A1204), style: FillStyle(eoFill: true))
                                        .frame(width: 34, height: 34)
                                }
                                .frame(width: 62, height: 62)
                                .overlay(Circle().stroke(playIcon == i ? Color.white : Color.clear, lineWidth: 2.5).padding(-5))
                                Text(["Ay Yıldız", "Bozkurt", "Klasik"][i]).font(hk.f(13, .bold)).foregroundColor(playIcon == i ? hk.gold : hk.dim)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 10)
            } header: { Text("Oynat düğmesi") }

            Section {
                Picker("Ekran yönü", selection: $rotation) {
                    Text("Otomatik (yatay + dikey)").tag(0)
                    Text("Hep yatay").tag(1)
                    Text("Hep dikey").tag(2)
                }
            } header: { Text("Ekran") } footer: {
                Text("Oynatıcıdaki ⟳ düğmesiyle izlerken de yön değiştirebilirsiniz. MKV/AVI dosyaları için VLC uygulaması önerilir.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Oynatıcı")
    }
}

struct AppearanceSettingsView: View {
    @Environment(\.hk) private var hk
    @AppStorage("theme") private var theme = 0
    @AppStorage("introSound") private var introSound = true
    @AppStorage("imdbRatings") private var imdbRatings = true
    @AppStorage("titleSize") private var titleSize = 0
    @AppStorage("livePreview") private var livePreview = true
    @AppStorage("mergeVersions") private var mergeVersions = true
    @AppStorage("ageLabels") private var ageLabels = true
    @AppStorage("muteSubs") private var muteSubs = true
    @AppStorage("haptics") private var haptics = true

    var body: some View {
        List {
            Section("Tema") {
                ForEach(Array(HKPalette.all.enumerated()), id: \.offset) { i, p in
                    Button { theme = i } label: {
                        HStack(spacing: 12) {
                            HStack(spacing: -6) {
                                Circle().fill(p.bg).frame(width: 22, height: 22).overlay(Circle().stroke(Color.white.opacity(0.3)))
                                Circle().fill(p.accent).frame(width: 22, height: 22)
                                Circle().fill(p.accent2).frame(width: 22, height: 22)
                            }
                            Text(p.name).font(p.f(16, .bold)).foregroundColor(.white)
                            Text(p.font).font(hk.f(12)).foregroundColor(hk.dim)
                            Spacer()
                            if theme == i { Image(systemName: "checkmark").foregroundColor(hk.accent) }
                        }
                    }
                }
            }
            Section("Açılış") {
                Toggle("Açılış müziği", isOn: $introSound)
            }
            Section(footer: Text("Otomatik: sığmayan başlıklar kendiliğinden küçülür.")) {
                Picker("Başlık yazı boyutu", selection: $titleSize) {
                    Text("Otomatik").tag(0); Text("En küçük (%70)").tag(1); Text("Küçük (%85)").tag(2)
                    Text("Normal (%100)").tag(3); Text("Büyük (%115)").tag(4); Text("En büyük (%130)").tag(5)
                }
            }
            Section(footer: Text("Film ve dizi afişlerinde IMDb puanını gösterir (internetten bulunur, cihazda saklanır).")) {
                Toggle("IMDb puanları", isOn: $imdbRatings)
            }
            TmdbKeySection()
            Section(header: Text("Yenilikler"), footer: Text("Yaş etiketleri Wikidata'dan (IMDb kimliğiyle) gelir; içerik uyarıları filmin türüne göredir.")) {
                NavigationLink { HomeSectionsEditor() } label: { Text("Ana sayfa bölümleri") }
                NavigationLink { SpeedReportView() } label: { Text("⚡ Hız raporu") }
                Toggle("Canlı TV önizleme", isOn: $livePreview)
                Toggle("Film sürümlerini tek afişte topla", isOn: $mergeVersions)
                Toggle("Yaş etiketleri ve içerik uyarıları", isOn: $ageLabels)
                Toggle("Sessize alınca altyazıyı aç", isOn: $muteSubs)
                Toggle("Dokunsal geri bildirim", isOn: $haptics)
            }
        }
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Görünüm")
    }
}

struct AboutSettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk

    var body: some View {
        List {
            HStack { Text("Sürüm"); Spacer(); Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "").foregroundColor(hk.dim) }
            HStack { Text("Kanal / Film / Dizi"); Spacer(); Text("\(store.live.count) / \(store.movies.count) / \(store.seriesCards.count)").foregroundColor(hk.dim) }
            HStack { Text("Cihaz kimliği"); Spacer(); Text(RemoteConfig.deviceId).font(.system(.body, design: .monospaced)).foregroundColor(hk.dim) }
            Text("IMDb verileri Stremio Cinemeta üzerinden gelir. Yazı tipleri SIL Open Font License 1.1 ile lisanslıdır.").font(hk.f(12)).foregroundColor(hk.dim)
        }
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Hakkında")
    }
}

struct AddPlaylistView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hk) private var hk
    @State private var type: Playlist.PType = .xtream
    @State private var name = ""
    @State private var url = ""
    @State private var server = ""
    @State private var user = ""
    @State private var pass = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Picker("Tür", selection: $type) {
                    Text("Xtream Codes").tag(Playlist.PType.xtream)
                    Text("M3U Bağlantısı").tag(Playlist.PType.m3u)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                Section {
                    TextField("Liste adı (isteğe bağlı)", text: $name)
                    if type == .xtream {
                        TextField("Sunucu (http://adres:port)", text: $server).keyboardType(.URL)
                        TextField("Kullanıcı adı", text: $user)
                        SecureField("Şifre", text: $pass)
                    } else {
                        TextField("M3U adresi (http://…)", text: $url, axis: .vertical).keyboardType(.URL)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                if let error {
                    Text(error).foregroundColor(hk.accent2).font(hk.f(14))
                }

                Section {
                    Button { Task { await add() } } label: {
                        HStack { Spacer(); if busy { ProgressView() } else { Text("Ekle ve Yükle").bold() }; Spacer() }
                    }
                    .disabled(busy || !valid)
                }
            }
            .scrollContentBackground(.hidden)
            .background(hk.bg.ignoresSafeArea())
            .navigationTitle("Liste Ekle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } } }
        }
    }

    private var valid: Bool {
        type == .xtream ? !server.trimmed.isEmpty && !user.trimmed.isEmpty && !pass.isEmpty : url.trimmed.lowercased().hasPrefix("http")
    }

    private func add() async {
        busy = true
        error = nil
        var p = Playlist(name: name.trimmed, type: type)
        if type == .xtream {
            p.server = server.trimmed; p.user = user.trimmed; p.pass = pass
            if p.name.isEmpty { p.name = URL(string: XtreamClient.normalize(p.server))?.host ?? "Xtream" }
        } else {
            p.url = url.trimmed
            if p.name.isEmpty { p.name = "M3U Listem" }
        }
        do {
            let loaded = try await Store.load(p)
            store.addPlaylist(p, channels: loaded)
            busy = false
            dismiss()
        } catch {
            self.error = error.localizedDescription
            busy = false
        }
    }
}
