import SwiftUI
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

@main struct MyApp: App {
    @State private var dependencies: AppDependencies
    @State private var session: AppSession
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system.rawValue

    init() {
        FirebaseBootstrap.configure()
        Theme.configureNavigationBar()
        let deps = AppDependencies.live()
        _dependencies = State(initialValue: deps)
        _session = State(initialValue: AppSession(deps: deps))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(dependencies)
                .environment(session)
                .preferredColorScheme(AppearancePreference(rawValue: appearance)?.colorScheme)
                // Afterglow (Core/Theme.swift): SF Rounded everywhere, plum for actions, Ink for text.
                .fontDesign(.rounded)
                .tint(Theme.accent)
                .foregroundStyle(Theme.ink)
                #if canImport(GoogleSignIn)
                .onOpenURL { url in _ = GIDSignIn.sharedInstance.handle(url) }
                #endif
        }
    }
}
