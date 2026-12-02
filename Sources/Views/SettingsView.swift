import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.hk) private var hk
    @AppStorage("theme") private var theme = 0
    @AppStorage("rotation") private var rotation = 0
    @AppStorage("introSound") private var introSound = true
    @State private var adding = false
    @State private var confirmClear = false

    var body: some View {
        List {
            Section("Listelerim") {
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
            }

            Section("Görünüm") {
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

            Section {
                Picker("Ekran yönü", selection: $rotation) {
                    Text("Otomatik (yatay + dikey)").tag(0)
                    Text("Hep yatay").tag(1)
                    Text("Hep dikey").tag(2)
                }
            } header: { Text("Oynatıcı") } footer: {
                Text("Oynatıcıdaki ⟳ düğmesiyle izlerken de yön değiştirebilirsiniz. MKV/AVI dosyaları için VLC uygulaması önerilir.")
            }

            Section("Açılış") {
                Toggle("Açılış müziği (gırtlak müziği + kam davulu)", isOn: $introSound)
            }

            Section("Veriler") {
                Button(role: .destructive) { confirmClear = true } label: { Label("İzleme geçmişini temizle", systemImage: "trash") }
            }

            Section("Hakkında") {
                HStack { Text("Sürüm"); Spacer(); Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "").foregroundColor(hk.dim) }
                HStack { Text("Kanal / Film / Dizi"); Spacer(); Text("\(store.live.count) / \(store.movies.count) / \(store.seriesCards.count)").foregroundColor(hk.dim) }
                Text("Yazı tipleri SIL Open Font License 1.1 ile lisanslıdır.").font(hk.f(12)).foregroundColor(hk.dim)
            }
        }
        .scrollContentBackground(.hidden)
        .background(hk.bg.ignoresSafeArea())
        .navigationTitle("Ayarlar")
        .sheet(isPresented: $adding) { AddPlaylistView() }
        .confirmationDialog("İzleme geçmişi ve kaldığınız yerler silinsin mi?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Sil", role: .destructive) { store.clearHistory() }
        }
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
