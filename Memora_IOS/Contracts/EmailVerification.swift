//
//  EmailVerification.swift
//  Memora — MIRROR of contracts/account.ts (EMAIL_VERIFICATION_REQUIRED_FROM, mustVerifyEmail).
//  Email/password accounts created at or after the cutoff must verify their email before using
//  the app. Older email/password accounts and Google accounts are never asked.
//

import Foundation

nonisolated enum EmailVerification {
    /// Same moment as EMAIL_VERIFICATION_REQUIRED_FROM in the backend.
    static let requiredFromISO = "2026-12-17T21:00:00Z"
    static let requiredFrom: Date = ISO8601DateFormatter().date(from: requiredFromISO)!

    /// `createdAt` nil (unknown) counts as a new account, as on the backend.
    static func isRequired(isPasswordAccount: Bool, isVerified: Bool, createdAt: Date?) -> Bool {
        guard isPasswordAccount, !isVerified else { return false }
        guard let createdAt else { return true }
        return createdAt >= requiredFrom
    }
}
