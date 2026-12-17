import SwiftUI

/// Root router (item 13): launching → auth → email verification (new email accounts) → User Agreement → onboarding → main tabs.
struct ContentView: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        Group {
            switch session.route {
            case .launching:
                LaunchView()
            case .signedOut:
                AuthFlowView()
            case .verifyEmail:
                VerifyEmailView()
            case .agreement:
                UserAgreementView()
            case .onboarding:
                OnboardingView(profile: session.profile)
            case .main:
                MainTabView()
            case .profileError:
                ContentUnavailableView {
                    Label("Couldn't load your profile", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("Check your connection and try again.")
                } actions: {
                    Button("Try Again") { session.retryProfile() }
                        .buttonStyle(.borderedProminent)
                    Button("Sign Out", role: .destructive) { session.signOut() }
                }
            }
        }
        .animation(.default, value: session.route)
        .task { await session.run() }
    }
}

/// Shown while auth and the profile load. Matches the system launch screen (Info.plist
/// UILaunchScreen: the LaunchLogo image centred on Mist), so the hand-off is seamless.
struct LaunchView: View {
    var body: some View {
        ZStack {
            Theme.mist
            Image("LaunchLogo")
        }
        // Centre on the whole screen, as the system launch screen does (not the safe area).
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Memora is loading")
    }
}
