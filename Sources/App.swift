import SwiftUI
import AVFoundation

@main
struct HKHAANNSApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var store = Store.shared
    @AppStorage("theme") private var theme = 0
    @State private var intro = true

    init() {
        // 2.1: logo v2's "Ay Işığı" becomes everyone's main theme once; later choices stick.
        let d = UserDefaults.standard
        if !d.bool(forKey: "themeV21") {
            d.set(HKPalette.ay, forKey: "theme")
            d.set(true, forKey: "themeV21")
        }
        // 2.4: logo v3's "Gök Ağ" becomes everyone's main theme once.
        if !d.bool(forKey: "themeV24") {
            d.set(HKPalette.gokAg, forKey: "theme")
            d.set(true, forKey: "themeV24")
        }
        #if targetEnvironment(simulator)
        // tools/smoke.sh: "-hkTab 2" opens a tab directly.
        if d.object(forKey: "hkTab") != nil { _intro = State(initialValue: false) }
        #endif
    }

    @ViewBuilder
    private var root: some View {
        #if targetEnvironment(simulator)
        switch UserDefaults.standard.string(forKey: "hkOpen") ?? "" {
        case "watchlist": NavigationStack { WatchlistView() }.environmentObject(Router.shared)
        case "detail": NavigationStack { if let c = store.movies.first { DetailView(channel: c) } }.environmentObject(Router.shared)
        default: RootView().onAppear { Router.shared.tab = UserDefaults.standard.integer(forKey: "hkTab") }
        }
        #else
        RootView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                root
                    .environmentObject(store)
                    .environment(\.hk, HKPalette.at(theme))
                    .tint(HKPalette.at(theme).accent)
                if intro {
                    IntroView { withAnimation(.easeOut(duration: 0.45)) { intro = false } }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .preferredColorScheme(.dark)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Orientations the app allows right now (the player narrows it for "Hep yatay / Hep dikey").
    static var orientationLock: UIInterfaceOrientationMask = .allButUpsideDown

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        return true
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        AppDelegate.orientationLock
    }
}

@MainActor
enum Orientation {
    /// 0 otomatik, 1 hep yatay, 2 hep dikey.
    static func apply(_ mode: Int) {
        let mask: UIInterfaceOrientationMask
        switch mode {
        case 1: mask = .landscape
        case 2: mask = .portrait
        default: mask = UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
        }
        set(mask)
    }

    static func set(_ mask: UIInterfaceOrientationMask) {
        AppDelegate.orientationLock = mask
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    static var isLandscape: Bool {
        let s = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return s?.interfaceOrientation.isLandscape ?? false
    }

    /// The ⟳ button: flip between portrait and landscape right now.
    static func flip() {
        set(isLandscape ? .portrait : .landscape)
    }
}
