//
//  AuthService.swift
//  Sign-in state, email/password auth and Google sign-in (item 11).
//  Google sign-in needs the GoogleSignIn SPM package; without it the button is hidden.
//

import Foundation
import UIKit
import FirebaseCore
import FirebaseAuth
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

protocol AuthService {
    /// The signed-in user's uid, or nil.
    var currentUserId: String? { get }
    var currentUserEmail: String? { get }
    /// Name from the sign-in provider (Google), used to prefill onboarding.
    var currentUserDisplayName: String? { get }
    var supportsGoogleSignIn: Bool { get }
    /// True when the account signs in with email + password (can change password).
    var isPasswordUser: Bool { get }
    /// True when this is a new email/password account that hasn't verified its email (contracts/account.ts).
    var needsEmailVerification: Bool { get }
    /// Emits the uid now and on every sign-in / sign-out.
    func userIdStream() -> AsyncStream<String?>
    func signIn(email: String, password: String) async throws
    /// Creates the account and sends Firebase's verification email.
    func signUp(email: String, password: String) async throws
    func sendEmailVerification() async throws
    /// Reloads the user from Firebase; when the email is now verified, refreshes the ID token
    /// (the backend reads email_verified from it) and returns true.
    func refreshEmailVerification() async throws -> Bool
    func signInWithGoogle() async throws
    func sendPasswordReset(email: String) async throws
    /// Re-authenticates with the current password, then sets the new one.
    func changePassword(current: String, new: String) async throws
    func signOut() throws
}

enum AuthServiceError: Error {
    case googleUnavailable
    case cancelled
}

final class FirebaseAuthService: AuthService {
    private let auth: Auth

    init(auth: Auth) {
        self.auth = auth
    }

    var currentUserId: String? { auth.currentUser?.uid }
    var currentUserEmail: String? { auth.currentUser?.email }
    var currentUserDisplayName: String? { auth.currentUser?.displayName }

    var supportsGoogleSignIn: Bool {
        #if canImport(GoogleSignIn)
        true
        #else
        false
        #endif
    }

    func userIdStream() -> AsyncStream<String?> {
        let auth = self.auth
        return AsyncStream { continuation in
            let handle = auth.addStateDidChangeListener { _, user in
                continuation.yield(user?.uid)
            }
            continuation.onTermination = { _ in
                auth.removeStateDidChangeListener(handle)
            }
        }
    }

    func signIn(email: String, password: String) async throws {
        _ = try await auth.signIn(withEmail: email, password: password)
    }

    func signUp(email: String, password: String) async throws {
        let result = try await auth.createUser(withEmail: email, password: password)
        // Best effort: the verify screen can always resend.
        try? await result.user.sendEmailVerification()
    }

    var needsEmailVerification: Bool {
        guard let user = auth.currentUser else { return false }
        return EmailVerification.isRequired(
            isPasswordAccount: user.providerData.contains { $0.providerID == "password" },
            isVerified: user.isEmailVerified,
            createdAt: user.metadata.creationDate
        )
    }

    func sendEmailVerification() async throws {
        guard let user = auth.currentUser else { return }
        try await user.sendEmailVerification()
    }

    func refreshEmailVerification() async throws -> Bool {
        guard let user = auth.currentUser else { return false }
        try await user.reload()
        guard let fresh = auth.currentUser, fresh.isEmailVerified else { return false }
        _ = try await fresh.getIDTokenResult(forcingRefresh: true)
        return true
    }

    func signInWithGoogle() async throws {
        #if canImport(GoogleSignIn)
        guard let clientID = FirebaseApp.app()?.options.clientID,
              let presenter = Self.topViewController() else {
            throw AuthServiceError.googleUnavailable
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        let result: GIDSignInResult
        do {
            result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        } catch let error as GIDSignInError where error.code == .canceled {
            throw AuthServiceError.cancelled
        }
        guard let idToken = result.user.idToken?.tokenString else {
            throw AuthServiceError.googleUnavailable
        }
        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken, accessToken: result.user.accessToken.tokenString
        )
        _ = try await auth.signIn(with: credential)
        #else
        throw AuthServiceError.googleUnavailable
        #endif
    }

    func sendPasswordReset(email: String) async throws {
        try await auth.sendPasswordReset(withEmail: email)
    }

    var isPasswordUser: Bool {
        auth.currentUser?.providerData.contains { $0.providerID == "password" } ?? false
    }

    func changePassword(current: String, new: String) async throws {
        guard let user = auth.currentUser, let email = user.email else { throw AuthServiceError.googleUnavailable }
        let credential = EmailAuthProvider.credential(withEmail: email, password: current)
        _ = try await user.reauthenticate(with: credential)
        try await user.updatePassword(to: new)
    }

    func signOut() throws {
        #if canImport(GoogleSignIn)
        GIDSignIn.sharedInstance.signOut()
        #endif
        try auth.signOut()
    }

    private static func topViewController() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?.rootViewController
        var top = root
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

/// User-facing copy for Firebase Auth / Google sign-in errors.
func authErrorMessage(_ error: Error) -> String? {
    if let e = error as? AuthServiceError {
        switch e {
        case .cancelled: return nil
        case .googleUnavailable: return "Google sign-in isn't available right now."
        }
    }
    let ns = error as NSError
    guard ns.domain == "FIRAuthErrorDomain" else { return "Something went wrong. Please try again." }
    switch ns.code {
    case 17008: return "That email address doesn't look right."                    // invalidEmail
    case 17009, 17004, 17011: return "Email or password is incorrect."               // wrongPassword, invalidCredential, userNotFound
    case 17007: return "An account with this email already exists. Try logging in."  // emailAlreadyInUse
    case 17026: return "Password must be at least 6 characters."                     // weakPassword
    case 17010: return "Too many attempts. Please wait a moment and try again."      // tooManyRequests
    case 17020: return "No connection. Check your internet and try again."           // networkError
    case 17012: return "This email is already linked to another sign-in method."     // accountExistsWithDifferentCredential
    default: return "Something went wrong. Please try again."
    }
}
