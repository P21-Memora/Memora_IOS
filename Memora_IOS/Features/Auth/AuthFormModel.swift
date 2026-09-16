//
//  AuthFormModel.swift
//  Login / registration form state (items 11–12). Routing happens in AppSession when auth changes.
//

import Foundation
import Observation

@Observable
final class AuthFormModel {
    var email = ""
    var password = ""
    var confirmPassword = ""
    private(set) var isWorking = false
    var errorMessage: String?
    var infoMessage: String?

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var emailLooksValid: Bool {
        let e = trimmedEmail
        return e.contains("@") && e.contains(".") && e.count >= 5
    }

    var canLogIn: Bool { emailLooksValid && !password.isEmpty && !isWorking }
    var canRegister: Bool {
        emailLooksValid && password.count >= 6 && password == confirmPassword && !isWorking
    }
    /// Inline hint under the register fields.
    var registerHint: String? {
        if !password.isEmpty && password.count < 6 { return "Password must be at least 6 characters." }
        if !confirmPassword.isEmpty && password != confirmPassword { return "Passwords don't match." }
        return nil
    }

    func logIn(_ auth: any AuthService) async {
        await perform { try await auth.signIn(email: self.trimmedEmail, password: self.password) }
    }

    func register(_ auth: any AuthService) async {
        await perform { try await auth.signUp(email: self.trimmedEmail, password: self.password) }
    }

    func google(_ auth: any AuthService) async {
        await perform { try await auth.signInWithGoogle() }
    }

    func resetPassword(_ auth: any AuthService) async {
        guard emailLooksValid else {
            errorMessage = "Enter your email address above first."
            return
        }
        await perform {
            try await auth.sendPasswordReset(email: self.trimmedEmail)
            self.infoMessage = "If an account exists for \(self.trimmedEmail), a reset link is on its way."
        }
    }

    private func perform(_ work: @escaping () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        infoMessage = nil
        defer { isWorking = false }
        do {
            try await work()
        } catch {
            errorMessage = authErrorMessage(error)
        }
    }
}
