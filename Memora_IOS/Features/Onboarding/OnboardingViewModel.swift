//
//  OnboardingViewModel.swift
//  Resumable profile questionnaire (items 14–15). Each step is saved with updateProfile, so the
//  user resumes where they left off; the last step (style) calls completeOnboarding.
//  Answers shape how Memora talks and what it asks about — never classification.
//  The optional "About you" demographics step was dropped in Dec 2026 (profileVersion 2).
//

import Foundation
import Observation

@Observable
final class OnboardingViewModel {
    enum Step: Int, CaseIterable {
        case name, goals, style

        var title: String {
            switch self {
            case .name: "What should Memora call you?"
            case .goals: "What would you like Memora to help with?"
            case .style: "How should Memora talk with you?"
            }
        }

        var subtitle: String {
            switch self {
            case .name: "You can change this later in You."
            case .goals: "Choose up to \(SharedConstants.maxGoals)."
            case .style: "This sets the tone of your conversations."
            }
        }
    }

    var step: Step
    var displayName: String
    private(set) var goals: [Goal]
    var responseStyle: ResponseStyle

    private(set) var isSaving = false
    var errorMessage: String?

    private var timezone: String { TimeZone.current.identifier }

    init(profile: UserProfile?, suggestedName: String?) {
        let resumeAt = min(profile?.onboardingStep ?? 0, Step.allCases.count - 1)
        step = Step(rawValue: resumeAt) ?? .name
        displayName = profile?.displayName ?? suggestedName ?? ""
        goals = profile?.goals ?? []
        responseStyle = profile?.responseStyle ?? SharedConstants.defaultResponseStyle
    }

    var progress: Double { Double(step.rawValue + 1) / Double(Step.allCases.count) }
    var isFirstStep: Bool { step == .name }
    var isLastStep: Bool { step == .style }

    private var trimmedName: String { displayName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var canContinue: Bool {
        guard !isSaving else { return false }
        switch step {
        case .name: return !trimmedName.isEmpty && trimmedName.count <= TextLimits.displayNameMaxChars
        case .goals: return !goals.isEmpty
        case .style: return true
        }
    }

    func isSelected(_ goal: Goal) -> Bool { goals.contains(goal) }
    func canSelectMore() -> Bool { goals.count < SharedConstants.maxGoals }

    func toggle(_ goal: Goal) {
        if let i = goals.firstIndex(of: goal) { goals.remove(at: i) }
        else if canSelectMore() { goals.append(goal) }
    }

    func back() {
        errorMessage = nil
        if let prev = Step(rawValue: step.rawValue - 1) { step = prev }
    }

    /// Saves the current step, then advances (or completes onboarding on the last step).
    func next(_ profiles: any ProfileRepository) async {
        guard canContinue else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            switch step {
            case .name:
                try await profiles.updateProfile(UpdateProfileRequest(
                    displayName: .some(trimmedName), timezone: timezone, onboardingStep: 1))
            case .goals:
                try await profiles.updateProfile(UpdateProfileRequest(
                    goals: goals.canonical, onboardingStep: 2))
            case .style:
                try await complete(profiles)
                return // AppSession routes to the main tabs when the profile updates.
            }
            if let nextStep = Step(rawValue: step.rawValue + 1) { step = nextStep }
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't save. Please try again.")
        }
    }

    private func complete(_ profiles: any ProfileRepository) async throws {
        try await profiles.completeOnboarding(CompleteOnboardingRequest(
            goals: goals.canonical,
            responseStyle: responseStyle,
            timezone: timezone
        ))
    }
}
