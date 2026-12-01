import SwiftUI

/// Root router (item 13): launching → auth → User Agreement → onboarding → main tabs.
struct ContentView: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        Group {
            switch session.route {
            case .launching:
                LaunchView()
            case .signedOut:
                AuthFlowView()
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

struct LaunchView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            ProgressView()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Memora")
    }
}
