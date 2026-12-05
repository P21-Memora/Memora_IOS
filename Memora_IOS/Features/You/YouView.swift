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
        ScrollView {
            VStack(spacing: 18) {
                profileCard
                streakTiles
                if let p = profile {
                    YouGroup(title: "Conversation",
                             footer: "These shape how Memora talks with you. They're never used to label or classify your memories.") {
                        Menu {
                            Picker("Response style", selection: Binding(
                                get: { p.responseStyle },
                                set: { style in Task { await update(UpdateProfileRequest(responseStyle: style)) } }
                            )) {
                                ForEach(ResponseStyle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                            }
                        } label: {
                            YouRow(icon: "text.bubble", title: "Response style", value: p.responseStyle.displayName, accessory: .menu)
                        }
                        YouDivider()
                        Button { editingGoals = true } label: {
                            YouRow(icon: "target", title: "Goals",
                                   value: p.goals.isEmpty ? "None" : p.goals.map(\.displayName).joined(separator: ", "))
                        }
                    }
                }
                YouGroup(title: "Appearance") {
                    appearancePicker.padding(12)
                }
                YouGroup(title: "Privacy") {
                    NavigationLink { PrivacyInfoView() } label: {
                        YouRow(icon: "lock.shield", title: "How your data is used")
                    }
                    YouDivider()
                    NavigationLink { UserAgreementReadView() } label: {
                        YouRow(icon: "doc.text", title: "User Agreement")
                    }
                }
                YouGroup(title: "Account") {
                    if deps.auth.isPasswordUser {
                        Button { changingPassword = true } label: {
                            YouRow(icon: "key", title: "Change password")
                        }
                        YouDivider()
                    }
                    // The dialogs are attached to their own rows: on newer iOS a confirmation dialog
                    // appears as a popover pointing at the view it's attached to.
                    Button { confirmSignOut = true } label: {
                        YouRow(icon: "rectangle.portrait.and.arrow.right", title: "Sign out", accessory: .none)
                    }
                    .confirmationDialog("Sign out of Memora?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                        Button("Sign Out", role: .destructive) { session.signOut() }
                    }
                    YouDivider()
                    Button { confirmDelete = true } label: {
                        YouRow(icon: "trash", title: "Delete account", accessory: .none, isDestructive: true)
                    }
                    .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete Account and All Data", role: .destructive) { Task { await deleteAccount() } }
                    } message: {
                        Text("This permanently deletes your conversations, memories, photos, Insights and account. It can't be undone.")
                    }
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Theme.screenMargin)
            .padding(.bottom, 28)
        }
        .background(SkyBackground())
        .navigationTitle("You")
        .disabled(isDeleting)
        .overlay {
            if isDeleting {
                ProgressView("Deleting your account…")
                    .padding(24)
                    .glassSurface()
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
    }

    // MARK: Pieces

    /// Avatar with a glow ring, name, email, and the two profile actions.
    private var profileCard: some View {
        VStack(spacing: 10) {
            AvatarView(photoId: profile?.avatarPhotoId, size: 96)
                .overlay {
                    if isUpdatingAvatar {
                        ProgressView()
                            .tint(.white)
                            .frame(width: 96, height: 96)
                            .background(.black.opacity(0.35), in: Circle())
                    }
                }
                .padding(4)
                .overlay(Circle().strokeBorder(
                    AngularGradient(colors: [Theme.glow, Theme.rose, Theme.orbLilac, Theme.glow], center: .center),
                    lineWidth: 3))
                .shadow(color: Theme.glow.opacity(0.35), radius: 14)
            VStack(spacing: 2) {
                Text(profile?.displayName ?? "Your name")
                    .font(.title2.weight(.heavy))
                Text(deps.auth.currentUserEmail ?? "")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
            .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Button("Edit name") { editingName = true }
                Button("Change photo") { showAvatarLibrary = true }
                    .disabled(isUpdatingAvatar)
            }
            .buttonStyle(.memoraSoft)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .glassSurface(radius: Theme.heroRadius)
        .shadow(color: Theme.accent.opacity(0.10), radius: 15, y: 10)
    }

    /// Current and longest streak (glow marks the streak).
    private var streakTiles: some View {
        HStack(spacing: 8) {
            streakTile(value: session.effectiveStreak, label: "day streak", color: Theme.glowInk, icon: "flame.fill")
            streakTile(value: profile?.longestStreak ?? 0, label: "longest streak", color: Theme.accent, icon: "trophy.fill")
        }
    }

    private func streakTile(value: Int, label: String, color: Color, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(value)").font(.title2.weight(.heavy).monospacedDigit()).foregroundStyle(color)
                Text(label).font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .memoraCard(radius: 22)
        .accessibilityElement(children: .combine)
    }

    /// System / Light / Dark as a frosted segmented bar (same look as the Insights periods).
    private var appearancePicker: some View {
        HStack(spacing: 4) {
            ForEach(AppearancePreference.allCases) { option in
                let selected = appearance == option.rawValue
                Button { appearance = option.rawValue } label: {
                    Text(option.title)
                        .font(.subheadline.weight(selected ? .heavy : .bold))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background { if selected { Capsule().fill(Theme.accent) } }
                        .contentShape(Capsule())
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.plumTint.opacity(0.6), in: Capsule())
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
                Text("Memora doesn't diagnose, score your mood, or assess your mental health. Your goals and response style only shape how Memora talks with you and what it asks about. Memora doesn't ask for your age, gender or other personal details.")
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

// MARK: - Grouped rows (Afterglow)

/// A heading over a solid card of rows, with an optional footnote.
private struct YouGroup<Content: View>: View {
    let title: String
    var footer: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: title).padding(.horizontal, 6)
            VStack(spacing: 0) { content() }
                .memoraCard()
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.horizontal, 6)
            }
        }
    }
}

/// Icon in a plum-tint tile, title, optional value, and a chevron (or menu arrows).
private struct YouRow: View {
    enum Accessory { case chevron, menu, none }

    let icon: String
    let title: String
    var value: String? = nil
    var accessory: Accessory = .chevron
    var isDestructive = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(isDestructive ? Color.red : Theme.plumInk)
                .frame(width: 34, height: 34)
                .background(isDestructive ? Color.red.opacity(0.12) : Theme.plumTint, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(isDestructive ? Color.red : Theme.ink)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            switch accessory {
            case .chevron:
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.inkSoft)
            case .menu:
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.bold)).foregroundStyle(Theme.inkSoft)
            case .none:
                EmptyView()
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

private struct YouDivider: View {
    var body: some View {
        Divider().overlay(Theme.plumTint).padding(.leading, 60)
    }
}

