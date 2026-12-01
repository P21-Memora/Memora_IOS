//
//  OnboardingView.swift
//  Profile setup questionnaire (item 14). Resumes at the saved step.
//

import SwiftUI

struct OnboardingView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @State private var model: OnboardingViewModel

    init(profile: UserProfile?) {
        _model = State(initialValue: OnboardingViewModel(profile: profile, suggestedName: nil))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.step.title).font(.title.weight(.heavy))
                        Text(model.step.subtitle).foregroundStyle(Theme.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)

                    stepContent
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .background(SkyBackground())
        .tint(Theme.accent)
        .animation(.default, value: model.step)
        .onAppear {
            if model.displayName.isEmpty, let name = deps.auth.currentUserDisplayName {
                model.displayName = name
            }
        }
    }

    // MARK: Header / footer

    private var header: some View {
        HStack(spacing: 12) {
            if !model.isFirstStep {
                Button {
                    model.back()
                } label: {
                    Image(systemName: "chevron.left").font(.headline)
                }
                .accessibilityLabel("Back")
                .disabled(model.isSaving)
            }
            ProgressView(value: model.progress)
                .accessibilityLabel("Step \(model.step.rawValue + 1) of \(OnboardingViewModel.Step.allCases.count)")
            Menu {
                Button("Sign Out", role: .destructive) { session.signOut() }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("More")
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                Task { await model.next(deps.profiles) }
            } label: {
                ZStack {
                    Text(model.isLastStep ? "Finish" : "Continue").opacity(model.isSaving ? 0 : 1)
                    if model.isSaving { ProgressView().tint(Theme.onAccent) }
                }
            }
            .buttonStyle(.memoraPrimary)
            .disabled(!model.canContinue)

            if model.isLastStep {
                Button("Skip for now") { Task { await model.skipAboutYou(deps.profiles) } }
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.plumInk)
                    .disabled(model.isSaving)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    // MARK: Steps

    @ViewBuilder
    private var stepContent: some View {
        switch model.step {
        case .name:
            TextField("Your name", text: $model.displayName)
                .textContentType(.givenName)
                .submitLabel(.continue)
                .onSubmit { Task { await model.next(deps.profiles) } }
                .padding(14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        case .goals:
            VStack(spacing: 10) {
                ForEach(Goal.allCases, id: \.self) { goal in
                    ChoiceRow(
                        title: goal.displayName,
                        isSelected: model.isSelected(goal),
                        isMulti: true,
                        isEnabled: model.isSelected(goal) || model.canSelectMore()
                    ) { model.toggle(goal) }
                }
            }
        case .style:
            VStack(spacing: 10) {
                ForEach(ResponseStyle.allCases, id: \.self) { style in
                    ChoiceRow(
                        title: style.displayName,
                        detail: style.example,
                        isSelected: model.responseStyle == style,
                        isMulti: false
                    ) { model.responseStyle = style }
                }
            }
        case .aboutYou:
            aboutYou
        }
    }

    private var aboutYou: some View {
        VStack(alignment: .leading, spacing: 20) {
            OptionalPicker(title: "Age range", selection: $model.ageRange, options: AgeRange.allCases) { $0.displayName }
            OptionalPicker(title: "Gender", selection: $model.gender, options: Gender.allCases) { $0.displayName }
            if model.gender == .selfDescribe {
                TextField("Describe (optional)", text: $model.genderSelfDescription)
                    .padding(14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Current situation").font(.headline)
                Text("Choose any that apply.").font(.footnote).foregroundStyle(Theme.inkSoft)
                FlowChips(options: Situation.allCases, label: { $0.displayName },
                          isSelected: { model.isSelected($0) }, toggle: { model.toggle($0) })
            }
            OptionalPicker(title: "Relationship status", selection: $model.relationshipStatus,
                           options: RelationshipStatus.allCases) { $0.displayName }
        }
    }
}

// MARK: - Reusable pieces

private extension ResponseStyle {
    var example: String {
        switch self {
        case .gentleSupportive: "Warm, patient, and encouraging."
        case .thoughtfulCurious: "Asks questions to help you think things through."
        case .briefDirect: "Short replies that get to the point."
        }
    }
}

struct ChoiceRow: View {
    let title: String
    var detail: String? = nil
    let isSelected: Bool
    let isMulti: Bool
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                    if let detail {
                        Text(detail).font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                }
                Spacer()
                Image(systemName: isSelected
                      ? (isMulti ? "checkmark.square.fill" : "largecircle.fill.circle")
                      : (isMulti ? "square" : "circle"))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.inkSoft))
                    .font(.title3)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.clear), lineWidth: 2)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct OptionalPicker<Option: Hashable>: View {
    let title: String
    @Binding var selection: Option?
    let options: [Option]
    let label: (Option) -> String

    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Picker(title, selection: $selection) {
                Text("Not set").tag(Option?.none)
                ForEach(options, id: \.self) { option in
                    Text(label(option)).tag(Option?.some(option))
                }
            }
            .pickerStyle(.menu)
        }
    }
}

struct FlowChips<Option: Hashable>: View {
    let options: [Option]
    let label: (Option) -> String
    let isSelected: (Option) -> Bool
    let toggle: (Option) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(options, id: \.self) { option in
                let selected = isSelected(option)
                Button { toggle(option) } label: {
                    Text(label(option))
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(selected ? AnyShapeStyle(Theme.plumTint) : AnyShapeStyle(Theme.card),
                                    in: Capsule())
                        .overlay { Capsule().strokeBorder(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.clear)) }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
