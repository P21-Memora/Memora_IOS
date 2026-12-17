//
//  AuthViews.swift
//  Login (item 11), Registration (item 12) and email verification for new email accounts.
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
                .buttonStyle(.memoraPrimary)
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
        .background(SkyBackground())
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
                            .foregroundStyle(Theme.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                AuthMessages(error: model.errorMessage, info: model.infoMessage)

                Button {
                    Task { await model.register(deps.auth) }
                } label: {
                    AuthButtonLabel(title: "Create Account", isWorking: model.isWorking)
                }
                .buttonStyle(.memoraPrimary)
                .disabled(!model.canRegister)

                if deps.auth.supportsGoogleSignIn {
                    OrDivider()
                    GoogleButton(isWorking: model.isWorking) { Task { await model.google(deps.auth) } }
                }
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(SkyBackground())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shown after sign-up (and on every launch) until a new email/password account verifies its
/// email. Checks again whenever the app comes back to the front, e.g. after tapping the link in Mail.
struct VerifyEmailView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @State private var isChecking = false
    @State private var isSending = false
    /// A link was just sent at sign-up, so Resend waits a little.
    @State private var resendAvailableAt = Date.now.addingTimeInterval(30)
    @State private var errorMessage: String?
    @State private var infoMessage: String?

    private var email: String { deps.auth.currentUserEmail ?? "your email" }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    MemoraOrb(size: 64)
                        .padding(.bottom, 8)
                    Text("Check your inbox").font(.largeTitle.weight(.heavy))
                    Text("We sent a verification link to \(Text(email).bold()). Tap the link, then come back here.")
                        .font(.body)
                        .foregroundStyle(Theme.inkSoft)
                }
                .multilineTextAlignment(.center)
                .padding(.top, 32)

                AuthMessages(error: errorMessage, info: infoMessage)

                Button {
                    Task { await check(silently: false) }
                } label: {
                    AuthButtonLabel(title: "I've Verified My Email", isWorking: isChecking)
                }
                .buttonStyle(.memoraPrimary)
                .disabled(isChecking)

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let wait = max(0, Int(resendAvailableAt.timeIntervalSince(context.date).rounded(.up)))
                    Button {
                        Task { await resend() }
                    } label: {
                        Text(wait > 0 ? "Resend Email (\(wait)s)" : "Resend Email")
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.memoraSoft)
                    .disabled(wait > 0 || isSending)
                }

                Text("Can't find it? Check your spam or junk folder.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)

                Button("Use a Different Email") { session.signOut() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.plumInk)
                    .padding(.top, 8)
            }
            .padding(24)
        }
        .background(SkyBackground())
        .task { await check(silently: true) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await check(silently: true) } }
        }
    }

    /// Silent checks (on appear, on returning to the app) never show "not verified yet".
    private func check(silently: Bool) async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        if !silently {
            errorMessage = nil
            infoMessage = nil
        }
        do {
            let verified = try await session.checkEmailVerified()
            if !verified && !silently {
                errorMessage = "Your email isn't verified yet. Tap the link in the email, then try again."
            }
        } catch {
            if !silently { errorMessage = authErrorMessage(error) }
        }
    }

    private func resend() async {
        guard !isSending else { return }
        isSending = true
        defer { isSending = false }
        errorMessage = nil
        infoMessage = nil
        do {
            try await deps.auth.sendEmailVerification()
            infoMessage = "A new link is on its way to \(email)."
            resendAvailableAt = .now.addingTimeInterval(60)
        } catch {
            errorMessage = authErrorMessage(error)
        }
    }
}

// MARK: - Pieces

private struct AuthHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 8) {
            MemoraOrb(size: 64)
                .padding(.bottom, 8)
            Text(title).font(.largeTitle.weight(.heavy))
            Text(subtitle).font(.body).foregroundStyle(Theme.inkSoft)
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
                .foregroundStyle(Theme.inkSoft)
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
            if isWorking { ProgressView().tint(Theme.onAccent) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel(isWorking ? "\(title), working" : title)
    }
}

private struct OrDivider: View {
    var body: some View {
        HStack {
            Rectangle().frame(height: 1).foregroundStyle(Theme.inkSoft.opacity(0.25))
            Text("or").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            Rectangle().frame(height: 1).foregroundStyle(Theme.inkSoft.opacity(0.25))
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
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.memoraSoft)
        .disabled(isWorking)
    }
}

private extension View {
    func authField() -> some View {
        padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
    }
}
