//
//  OnboardingViewModel.swift
//  Resumable profile questionnaire (items 14–15). Each step is saved with updateProfile, so the
//  user resumes where they left off; the last step calls completeOnboarding.
//  Answers shape chat tone only — never classification.
//

import Foundation
import Observation

@Observable
final class OnboardingViewModel {
    enum Step: Int, CaseIterable {
        case name, goals, style, aboutYou

        var title: String {
            switch self {
            case .name: "What should Memora call you?"
            case .goals: "What would you like Memora to help with?"
            case .style: "How should Memora talk with you?"
            case .aboutYou: "A little about you"
            }
        }

        var subtitle: String {
            switch self {
            case .name: "You can change this later in You."
            case .goals: "Choose up to \(SharedConstants.maxGoals)."
            case .style: "This sets the tone of your conversations."
            case .aboutYou: "Optional. It only helps Memora match its tone to you."
            }
        }
    }

    var step: Step
    var displayName: String
    private(set) var goals: [Goal]
    var responseStyle: ResponseStyle
    var ageRange: AgeRange?
    var gender: Gender?
    var genderSelfDescription: String
    private(set) var situations: [Situation]
    var relationshipStatus: RelationshipStatus?

    private(set) var isSaving = false
    var errorMessage: String?

    private var timezone: String { TimeZone.current.identifier }

    init(profile: UserProfile?, suggestedName: String?) {
        let resumeAt = min(profile?.onboardingStep ?? 0, Step.allCases.count - 1)
        step = Step(rawValue: resumeAt) ?? .name
        displayName = profile?.displayName ?? suggestedName ?? ""
        goals = profile?.goals ?? []
        responseStyle = profile?.responseStyle ?? SharedConstants.defaultResponseStyle
        let d = profile?.demographics
        ageRange = d?.ageRange
        gender = d?.gender
        genderSelfDescription = d?.genderSelfDescription ?? ""
        situations = d?.situations ?? []
        relationshipStatus = d?.relationshipStatus
    }

    var progress: Double { Double(step.rawValue + 1) / Double(Step.allCases.count) }
    var isFirstStep: Bool { step == .name }
    var isLastStep: Bool { step == .aboutYou }

    private var trimmedName: String { displayName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var canContinue: Bool {
        guard !isSaving else { return false }
        switch step {
        case .name: return !trimmedName.isEmpty && trimmedName.count <= TextLimits.displayNameMaxChars
        case .goals: return !goals.isEmpty
        case .style, .aboutYou: return true
        }
    }

    func isSelected(_ goal: Goal) -> Bool { goals.contains(goal) }
    func canSelectMore() -> Bool { goals.count < SharedConstants.maxGoals }

    func toggle(_ goal: Goal) {
        if let i = goals.firstIndex(of: goal) { goals.remove(at: i) }
        else if canSelectMore() { goals.append(goal) }
    }

    func isSelected(_ situation: Situation) -> Bool { situations.contains(situation) }
    func toggle(_ situation: Situation) {
        if let i = situations.firstIndex(of: situation) { situations.remove(at: i) }
        else { situations.append(situation) }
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
                try await profiles.updateProfile(UpdateProfileRequest(
                    responseStyle: responseStyle, onboardingStep: 3))
            case .aboutYou:
                try await complete(profiles, demographics: demographicsInput)
                return // AppSession routes to the main tabs when the profile updates.
            }
            if let nextStep = Step(rawValue: step.rawValue + 1) { step = nextStep }
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't save. Please try again.")
        }
    }

    /// "Skip" on the optional step: finish without demographics.
    func skipAboutYou(_ profiles: any ProfileRepository) async {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await complete(profiles, demographics: DemographicsInput(
                ageRange: nil, gender: nil, genderSelfDescription: nil, situations: [], relationshipStatus: nil))
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't save. Please try again.")
        }
    }

    private var demographicsInput: DemographicsInput {
        let selfDescription = genderSelfDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return DemographicsInput(
            ageRange: ageRange,
            gender: gender,
            genderSelfDescription: gender == .selfDescribe && !selfDescription.isEmpty
                ? String(selfDescription.prefix(TextLimits.genderSelfDescriptionMaxChars)) : nil,
            situations: situations,
            relationshipStatus: relationshipStatus
        )
    }

    private func complete(_ profiles: any ProfileRepository, demographics: DemographicsInput) async throws {
        try await profiles.completeOnboarding(CompleteOnboardingRequest(
            goals: goals.canonical,
            responseStyle: responseStyle,
            demographics: demographics,
            timezone: timezone
        ))
    }
}
