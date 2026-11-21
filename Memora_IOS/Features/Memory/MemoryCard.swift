//
//  MemoryCard.swift
//  THE memory card used in every list (Memories tab, Calendar day list, Insights tag detail).
//  Change the card's look or its "…" actions here only.
//
//  Shows: first photo (when there is one), date + favorite heart, serif title, up to two emotions,
//  a two-line preview and the tags (#travel #family, one line). The "…" menu toggles Favorite and Deletes (with confirmation); both call
//  session.archiveChanged() so every list reloads. Navigation is up to the caller (wrap it in a link).
//

import SwiftUI

struct MemoryCard: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session

    let item: Identified<Memory>
    /// Hide the "…" menu where actions don't make sense.
    var showsActions = true

    @State private var confirmDelete = false
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var memory: Memory { item.value }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 14) {
                if let photoId = memory.photoIds.first {
                    // Stretches to the text column's height (same 12 pt margin top and bottom), at least 104 pt.
                    StoragePhotoView(photoId: photoId)
                        .frame(width: 104)
                        .frame(minHeight: 104, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    header
                    Text(memory.title)
                        .font(.title3.weight(.semibold))
                        .fontDesign(.serif)
                        .lineLimit(2)
                    emotions
                    Text(memory.body)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if !memory.tags.isEmpty {
                        Text(memory.tags.map(MemoryTag.display).joined(separator: " "))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.tint)
                            .lineLimit(1)
                            .accessibilityLabel("Tags: \(memory.tags.joined(separator: ", "))")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Lets the photo match the row's natural height instead of a fixed square.
            .fixedSize(horizontal: false, vertical: true)
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .opacity(isWorking ? 0.6 : 1)
        .accessibilityElement(children: .contain)
        .confirmationDialog("Delete this memory?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Memory", role: .destructive) { Task { await delete() } }
        } message: {
            Text("This can't be undone. Your conversation stays, and Insights will update.")
        }
    }

    // MARK: Pieces

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(memory.experienceDate.dateForDisplay().formatted(date: .abbreviated, time: .omitted))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if memory.isFavorite {
                Image(systemName: "heart.fill").font(.caption).foregroundStyle(.pink)
                    .accessibilityLabel("Favorite")
            }
            Spacer(minLength: 4)
            if showsActions {
                Menu {
                    Button { Task { await toggleFavorite() } } label: {
                        Label(memory.isFavorite ? "Remove from Favorites" : "Favorite",
                              systemImage: memory.isFavorite ? "heart.slash" : "heart")
                    }
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .frame(width: 32, height: 24)
                        .contentShape(Rectangle())
                }
                .disabled(isWorking)
                .accessibilityLabel("More actions")
            }
        }
    }

    @ViewBuilder
    private var emotions: some View {
        if !memory.emotions.isEmpty {
            HStack(spacing: 6) {
                ForEach(memory.emotions.prefix(2), id: \.self) { e in
                    Text(e.displayName)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                }
                if memory.emotions.count > 2 {
                    Text("+\(memory.emotions.count - 2)").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Actions

    private func toggleFavorite() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await deps.memories.setFavorite(memoryId: item.id, isFavorite: !memory.isFavorite)
            session.archiveChanged()
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't update favorite.")
        }
    }

    private func delete() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await deps.memories.delete(memoryId: item.id, requestId: newRequestId())
            session.archiveChanged()
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't delete this memory.")
        }
    }
}
