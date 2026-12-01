//
//  YouView.swift
//  You (items 50–53): name, preferences, appearance, privacy, password, sign out, delete account.
//

import SwiftUI
import PhotosUI

enum AppearancePreference: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: Self { self }
    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
    static let storageKey = "appearance"
}

struct YouView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system.rawValue
    @State private var editingName = false
    @State private var editingGoals = false
    @State private var changingPassword = false
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var isDeleting = false
    @State private var errorMessage: String?
    @State private var showAvatarLibrary = false
    @State private var pendingAvatar: PendingAvatar?
    @State private var avatarItem: PhotosPickerItem?
    @State private var isUpdatingAvatar = false

    private var profile: UserProfile? { session.profile }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    AvatarView(photoId: profile?.avatarPhotoId, size: 72)
                        .overlay {
                            if isUpdatingAvatar {
                                ProgressView()
                                    .tint(.white)
                                    .frame(width: 72, height: 72)
                                    .background(.black.opacity(0.35), in: Circle())
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile?.displayName ?? "Your name").font(.title3.weight(.heavy))
                        Text(deps.auth.currentUserEmail ?? "").font(.subheadline).foregroundStyle(Theme.inkSoft)
                    }
                }
                .padding(.vertical, 4)
                Button("Edit Name") { editingName = true }
                Button("Change Profile Picture") { showAvatarLibrary = true }
                    .disabled(isUpdatingAvatar)
                if let p = profile, p.longestStreak > 0 {
                    LabeledContent("Reflection streak", value: "\(session.effectiveStreak) days")
                    LabeledContent("Longest streak", value: "\(p.longestStreak) days")
                }
            }

            if let p = profile {
                Section {
                    Picker("Response style", selection: Binding(
                        get: { p.responseStyle },
                        set: { style in Task { await update(UpdateProfileRequest(responseStyle: style)) } }
                    )) {
                        ForEach(ResponseStyle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Button {
                        editingGoals = true
                    } label: {
                        LabeledContent("Goals", value: p.goals.isEmpty ? "None" : p.goals.map(\.displayName).joined(separator: ", "))
                            .foregroundStyle(.primary)
                    }
                } header: {
                    Text("Conversation")
                } footer: {
                    Text("These shape how Memora talks with you. They're never used to label or classify your memories.")
                }
            }

            Section("Appearance") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearancePreference.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
            }

            Section("Privacy") {
                NavigationLink("How your data is used") { PrivacyInfoView() }
                NavigationLink("User Agreement") { UserAgreementReadView() }
            }

            Section("Account") {
                if deps.auth.isPasswordUser {
                    Button("Change Password") { changingPassword = true }
                }
                Button("Sign Out") { confirmSignOut = true }
                Button("Delete Account", role: .destructive) { confirmDelete = true }
            }

            if let errorMessage {
                Section { Label(errorMessage, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SkyBackground())
        .navigationTitle("You")
        .disabled(isDeleting)
        .overlay {
            if isDeleting {
                ProgressView("Deleting your account…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .sheet(isPresented: $editingName) {
            EditNameSheet(current: profile?.displayName ?? "") { name in
                await update(UpdateProfileRequest(displayName: .some(name)))
            }
        }
        .sheet(isPresented: $editingGoals) {
            EditGoalsSheet(current: profile?.goals ?? []) { goals in
                await update(UpdateProfileRequest(goals: goals.canonical))
            }
        }
        .sheet(isPresented: $changingPassword) { ChangePasswordSheet() }
        .photosPicker(isPresented: $showAvatarLibrary, selection: $avatarItem, matching: .images)
        .onChange(of: avatarItem) { _, item in
            guard let item else { return }
            avatarItem = nil
            Task {
                // Downscale big photos first (also fixes orientation) so the editor stays responsive.
                if let data = try? await item.loadTransferable(type: Data.self),
                   let original = UIImage(data: data),
                   let jpeg = ImageProcessing.jpeg(original, maxPixels: StorageLimits.photoMaxPixels),
                   let image = UIImage(data: jpeg) {
                    pendingAvatar = PendingAvatar(image: image)
                } else {
                    errorMessage = "Couldn't read that photo. Try another one."
                }
            }
        }
        .fullScreenCover(item: $pendingAvatar) { pending in
            AvatarCropView(image: pending.image) {
                pendingAvatar = nil
            } onChoose: { cropped in
                pendingAvatar = nil
                Task { await setAvatar(cropped) }
            }
        }
        .confirmationDialog("Sign out of Memora?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) { session.signOut() }
        }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Account and All Data", role: .destructive) { Task { await deleteAccount() } }
        } message: {
            Text("This permanently deletes your conversations, memories, photos, Insights and account. It can't be undone.")
        }
    }

    @discardableResult
    private func update(_ request: UpdateProfileRequest) async -> Bool {
        errorMessage = nil
        do {
            try await deps.profiles.updateProfile(request)
            return true
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't save your change.")
            return false
        }
    }

    /// Uploads the new picture, then points the profile at it. The backend deletes the old one.
    private func setAvatar(_ image: UIImage) async {
        guard let uid = session.uid else { return }
        isUpdatingAvatar = true
        errorMessage = nil
        defer { isUpdatingAvatar = false }
        do {
            let photoId = try await deps.photos.uploadAvatar(image, uid: uid)
            try await deps.profiles.updateProfile(UpdateProfileRequest(avatarPhotoId: .some(photoId)))
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't update your profile picture.")
        }
    }

    private func deleteAccount() async {
        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false }
        do {
            try await deps.profiles.deleteAccountData(requestId: newRequestId())
            session.signOut()
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't delete your account. Try again.")
        }
    }
}

// MARK: - Sheets

private struct EditNameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var saving = false
    let onSave: (String) async -> Bool

    init(current: String, onSave: @escaping (String) async -> Bool) {
        _name = State(initialValue: current)
        self.onSave = onSave
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name).textContentType(.givenName)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.mist)
            .navigationTitle("Name")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task { if await onSave(trimmed) { dismiss() }; saving = false }
                    }
                    .disabled(trimmed.isEmpty || trimmed.count > TextLimits.displayNameMaxChars || saving)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct EditGoalsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var goals: [Goal]
    @State private var saving = false
    let onSave: ([Goal]) async -> Bool

    init(current: [Goal], onSave: @escaping ([Goal]) async -> Bool) {
        _goals = State(initialValue: current)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    Text("Choose up to \(SharedConstants.maxGoals).").foregroundStyle(Theme.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(Goal.allCases, id: \.self) { goal in
                        let selected = goals.contains(goal)
                        ChoiceRow(title: goal.displayName, isSelected: selected, isMulti: true,
                                  isEnabled: selected || goals.count < SharedConstants.maxGoals) {
                            if let i = goals.firstIndex(of: goal) { goals.remove(at: i) } else { goals.append(goal) }
                        }
                    }
                }
                .padding(20)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.mist)
            .navigationTitle("Goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task { if await onSave(goals) { dismiss() }; saving = false }
                    }
                    .disabled(goals.isEmpty || saving)
                }
            }
        }
    }
}

private struct ChangePasswordSheet: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var new = ""
    @State private var confirm = ""
    @State private var saving = false
    @State private var error: String?
    @State private var done = false

    private var canSave: Bool { !current.isEmpty && new.count >= 6 && new == confirm && !saving }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Current password", text: $current).textContentType(.password)
                    SecureField("New password (6+ characters)", text: $new).textContentType(.newPassword)
                    SecureField("Confirm new password", text: $confirm).textContentType(.newPassword)
                }
                if !confirm.isEmpty && new != confirm {
                    Text("Passwords don't match.").foregroundStyle(Theme.inkSoft)
                }
                if let error { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                if done { Label("Password updated.", systemImage: "checkmark.circle").foregroundStyle(.green) }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.mist)
            .navigationTitle("Change Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(done ? "Done" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button("Save") { Task { await save() } }.disabled(!canSave || done)
                    }
                }
            }
        }
    }

    private func save() async {
        saving = true
        error = nil
        defer { saving = false }
        do {
            try await deps.auth.changePassword(current: current, new: new)
            done = true
        } catch {
            self.error = authErrorMessage(error) ?? "Couldn't change your password."
        }
    }
}

/// Item 51: plain-language privacy information.
struct PrivacyInfoView: View {
    var body: some View {
        List {
            Section("What Memora stores") {
                Text("Your conversations, the memories you keep, their photos and your Insights — stored in your account on Google Firebase. Other users can't see them. They aren't end-to-end encrypted: the Memora team can access them from the server side to run and fix the service (see the User Agreement).")
            }
            Section("How AI is used") {
                Text("To reply in chat, draft a memory, or write Insights, Memora sends the relevant conversation or kept memories to OpenAI from our server. Your email and account details are never sent, and requests are made with OpenAI's response storage turned off.")
                Text("Insights use only memories you chose to keep. Counts are calculated by the app, not the AI.")
            }
            Section("What Memora doesn't do") {
                Text("Memora doesn't diagnose, score your mood, or assess your mental health. Your profile answers only shape the tone of conversations.")
            }
            Section("Photos") {
                Text("Photos are resized on your phone and location data is removed before upload. They're never shared through public links.")
            }
            Section("Your control") {
                Text("You can edit or delete any memory, and delete your whole account from You → Delete Account. Deleting removes your conversations, memories, photos and Insights.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.mist)
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
