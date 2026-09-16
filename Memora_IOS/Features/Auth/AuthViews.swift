//
//  AuthViews.swift
//  Login (item 11) and Registration (item 12).
//

import SwiftUI

struct AuthFlowView: View {
    var body: some View {
        NavigationStack {
            LoginView()
        }
    }
}

struct LoginView: View {
    @Environment(AppDependencies.self) private var deps
    @State private var model = AuthFormModel()
    @FocusState private var focus: Field?
    private enum Field { case email, password }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                AuthHeader(title: "Welcome back", subtitle: "Turn everyday moments into memories.")

                VStack(spacing: 12) {
                    TextField("Email", text: $model.email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                        .authField()
                    SecureField("Password", text: $model.password)
                        .textContentType(.password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit { Task { await model.logIn(deps.auth) } }
                        .authField()
                    HStack {
                        Spacer()
                        Button("Forgot password?") { Task { await model.resetPassword(deps.auth) } }
                            .font(.footnote)
                            .disabled(model.isWorking)
                    }
                }

                AuthMessages(error: model.errorMessage, info: model.infoMessage)

                Button {
                    focus = nil
                    Task { await model.logIn(deps.auth) }
                } label: {
                    AuthButtonLabel(title: "Log In", isWorking: model.isWorking)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canLogIn)

                if deps.auth.supportsGoogleSignIn {
                    OrDivider()
                    GoogleButton(isWorking: model.isWorking) { Task { await model.google(deps.auth) } }
                }

                NavigationLink {
                    RegisterView()
                } label: {
                    Text("New to Memora? \(Text("Create an account").bold())")
                }
                .font(.subheadline)
                .padding(.top, 8)
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct RegisterView: View {
    @Environment(AppDependencies.self) private var deps
    @State private var model = AuthFormModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                AuthHeader(title: "Create your account", subtitle: "Your memories stay private to you.")

                VStack(spacing: 12) {
                    TextField("Email", text: $model.email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .authField()
                    SecureField("Password (6+ characters)", text: $model.password)
                        .textContentType(.newPassword)
                        .authField()
                    SecureField("Confirm password", text: $model.confirmPassword)
                        .textContentType(.newPassword)
                        .authField()
                    if let hint = model.registerHint {
                        Text(hint)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                AuthMessages(error: model.errorMessage, info: model.infoMessage)

                Button {
                    Task { await model.register(deps.auth) }
                } label: {
                    AuthButtonLabel(title: "Create Account", isWorking: model.isWorking)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canRegister)

                if deps.auth.supportsGoogleSignIn {
                    OrDivider()
                    GoogleButton(isWorking: model.isWorking) { Task { await model.google(deps.auth) } }
                }
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Pieces

private struct AuthHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .padding(.bottom, 8)
                .accessibilityHidden(true)
            Text(title).font(.largeTitle.bold())
            Text(subtitle).font(.body).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 32)
    }
}

private struct AuthMessages: View {
    let error: String?
    let info: String?

    var body: some View {
        if let error {
            Label(error, systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if let info {
            Label(info, systemImage: "checkmark.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct AuthButtonLabel: View {
    let title: String
    let isWorking: Bool

    var body: some View {
        ZStack {
            Text(title).opacity(isWorking ? 0 : 1)
            if isWorking { ProgressView() }
        }
        .frame(maxWidth: .infinity, minHeight: 32)
        .fontWeight(.semibold)
        .accessibilityLabel(isWorking ? "\(title), working" : title)
    }
}

private struct OrDivider: View {
    var body: some View {
        HStack {
            Rectangle().frame(height: 1).foregroundStyle(.quaternary)
            Text("or").font(.footnote).foregroundStyle(.secondary)
            Rectangle().frame(height: 1).foregroundStyle(.quaternary)
        }
        .accessibilityHidden(true)
    }
}

private struct GoogleButton: View {
    let isWorking: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Continue with Google", systemImage: "g.circle.fill")
                .frame(maxWidth: .infinity, minHeight: 32)
                .fontWeight(.semibold)
        }
        .buttonStyle(.bordered)
        .disabled(isWorking)
    }
}

private extension View {
    func authField() -> some View {
        padding(14)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
    }
}
