//
//  EmailVerificationTests.swift
//  Must match the backend rule (contracts/account.test.ts).
//

import Foundation
import Testing
@testable import Memora_IOS

struct EmailVerificationTests {
    @Test func onlyNewUnverifiedPasswordAccounts() {
        let cutoff = EmailVerification.requiredFrom
        let before = cutoff.addingTimeInterval(-1)
        #expect(EmailVerification.isRequired(isPasswordAccount: true, isVerified: false, createdAt: cutoff))
        #expect(EmailVerification.isRequired(isPasswordAccount: true, isVerified: false, createdAt: nil))
        #expect(!EmailVerification.isRequired(isPasswordAccount: true, isVerified: false, createdAt: before))
        #expect(!EmailVerification.isRequired(isPasswordAccount: true, isVerified: true, createdAt: cutoff))
        #expect(!EmailVerification.isRequired(isPasswordAccount: false, isVerified: false, createdAt: cutoff))
        #expect(EmailVerification.requiredFromISO == "2026-12-17T21:00:00Z")
    }
}
