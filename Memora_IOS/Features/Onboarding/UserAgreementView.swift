//
//  UserAgreementView.swift
//  Shown before onboarding to new users, and once to existing users whenever the agreement
//  version changes (AppSession route .agreement). Accepting calls updateProfile, which records
//  the version and time on the profile.
//

import SwiftUI

/// The agreement text (also used read-only from You → User Agreement).
struct UserAgreementText: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(UserAgreement.title).font(.title2.weight(.heavy))
                Text(UserAgreement.effectiveDate).font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            ForEach(UserAgreement.sections) { section in
                VStack(alignment: .leading, spacing: 6) {
                    Text(section.title).font(.headline)
                    Text(section.body).font(.body)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }
}

struct UserAgreementView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session

    @State private var agreed = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    /// Existing users see this when the agreement changed.
    private var isUpdate: Bool { session.profile?.acceptedAgreementVersion != nil || session.profile?.onboardingState == .completed }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if isUpdate {
                        Label("We've updated the User Agreement. Please review and accept it to keep using Memora.",
                              systemImage: "doc.text")
                            .font(.subheadline)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.plumTint, in: RoundedRectangle(cornerRadius: 16))
                    }
                    UserAgreementText()
                }
                .padding(20)
            }
            VStack(spacing: 12) {
                Toggle(isOn: $agreed) {
                    Text("I have read and agree to the User Agreement, including that the Memora team can access my data from the server side.")
                        .font(.subheadline)
                }
                .toggleStyle(CheckboxToggleStyle())
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.red)
                }
                Button { Task { await accept() } } label: {
                    ZStack {
                        if isSaving { ProgressView().tint(Theme.onAccent) } else { Text("Agree and Continue") }
                    }
                }
                .buttonStyle(.memoraPrimary)
                .disabled(!agreed || isSaving)
                Button("Sign Out", role: .destructive) { session.signOut() }
                    .font(.subheadline)
            }
            .padding(20)
            .background(.ultraThinMaterial)
        }
        .background(SkyBackground())
    }

    private func accept() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await deps.profiles.updateProfile(UpdateProfileRequest(acceptedAgreementVersion: UserAgreement.version))
            // The profile listener moves on to onboarding or the app.
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't save your answer. Check your connection and try again.")
        }
    }
}

/// A square checkbox for the agreement.
private struct CheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(configuration.isOn ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.inkSoft))
                configuration.label
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// You → User Agreement (read-only).
struct UserAgreementReadView: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let at = session.profile?.agreementAcceptedAt {
                    Label("You accepted this agreement on \(at.formatted(date: .long, time: .omitted)).",
                          systemImage: "checkmark.seal")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                }
                UserAgreementText()
            }
            .padding(20)
        }
        .background(Theme.mist)
        .navigationTitle("User Agreement")
        .navigationBarTitleDisplayMode(.inline)
    }
}
