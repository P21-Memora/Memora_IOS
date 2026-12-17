//
//  AppSession.swift
//  Launch routing (item 13): auth state + profile listener → which root screen to show.
//

import Foundation
import Observation

@Observable
final class AppSession {
    enum Route: Equatable {
        case launching      // waiting for auth or the first profile snapshot
        case signedOut
        case verifyEmail    // a new email/password account hasn't verified its email yet
        case agreement      // the current User Agreement isn't accepted yet (new or updated)
        case onboarding     // onboarding not completed
        case main
        case profileError
    }

    private(set) var route: Route = .launching
    private(set) var uid: String?
    private(set) var profile: UserProfile?
    /// Bumped whenever saved memories change (keep, edit, favorite, delete) so lists can reload.
    private(set) var archiveVersion = 0

    func archiveChanged() { archiveVersion += 1 }

    private let deps: AppDependencies
    private var profileTask: Task<Void, Never>?
    private var started = false

    init(deps: AppDependencies) {
        self.deps = deps
    }

    /// Runs for the app's lifetime (ContentView .task).
    func run() async {
        guard !started else { return }
        started = true
        for await uid in deps.auth.userIdStream() {
            if uid == self.uid, route != .launching { continue }
            self.uid = uid
            profileTask?.cancel()
            profile = nil
            if let uid {
                if deps.auth.needsEmailVerification {
                    route = .verifyEmail
                } else {
                    route = .launching
                    listenToProfile(uid: uid)
                }
            } else {
                route = .signedOut
            }
        }
    }

    func retryProfile() {
        guard let uid else { return }
        profileTask?.cancel()
        route = .launching
        listenToProfile(uid: uid)
    }

    /// Asks Firebase whether the email is verified now (after the user tapped the link).
    /// Returns true when the app moves on to the agreement / onboarding / main screens.
    func checkEmailVerified() async throws -> Bool {
        guard route == .verifyEmail, let uid else { return true }
        guard try await deps.auth.refreshEmailVerification() else { return false }
        guard route == .verifyEmail, uid == self.uid else { return true } // signed out meanwhile
        route = .launching
        listenToProfile(uid: uid)
        return true
    }

    /// Item 52: sign out and clear local state.
    func signOut() {
        profileTask?.cancel()
        deps.photos.clearCache()
        profile = nil
        archiveVersion = 0
        try? deps.auth.signOut()
    }

    /// The streak as of today: a streak whose last day is before yesterday has ended.
    var effectiveStreak: Int {
        guard let p = profile, let last = p.lastReflectionDate else { return 0 }
        let tz = TimeZone(identifier: p.timezone) ?? .current
        return last >= CalendarDate.today(in: tz).adding(days: -1) ? p.currentStreak : 0
    }

    var reflectedToday: Bool {
        guard let p = profile, let last = p.lastReflectionDate else { return false }
        return last == CalendarDate.today(in: TimeZone(identifier: p.timezone) ?? .current)
    }

    /// Agreement first (new users and anyone on an older version), then onboarding, then the app.
    static func route(for profile: UserProfile?) -> Route {
        guard let profile, profile.acceptedAgreementVersion == UserAgreement.version else { return .agreement }
        return profile.onboardingState == .completed ? .main : .onboarding
    }

    private func listenToProfile(uid: String) {
        let stream = deps.profiles.profileStream(uid: uid)
        profileTask = Task { [weak self] in
            do {
                for try await profile in stream {
                    guard let self, !Task.isCancelled else { return }
                    self.profile = profile
                    self.route = Self.route(for: profile)
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.route = .profileError
            }
        }
    }
}
