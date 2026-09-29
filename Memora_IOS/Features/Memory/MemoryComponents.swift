//
//  MemoryComponents.swift
//  Shared pieces for showing a memory (Preview, Detail, lists).
//

import SwiftUI

/// Generic sheet/cover target by document ID.
struct SheetTarget: Identifiable, Hashable {
    let id: String
}

/// Title, date, body and labels of a memory.
struct MemoryContentView: View {
    let memory: Memory

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(memory.experienceDate.dateForDisplay().formatted(date: .long, time: .omitted))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(memory.title)
                    .font(.title2.bold())
            }
            if !memory.photoIds.isEmpty {
                PhotoGrid(photoIds: memory.photoIds, size: 120)
                    .frame(height: 120)
            }
            Text(memory.body)
                .font(.body)
                .lineSpacing(3)
                .textSelection(.enabled)
            if !memory.emotions.isEmpty {
                LabelGroup(title: "Emotions", labels: memory.emotions.map(\.displayName), systemImage: "heart")
            }
            if !memory.lifeAreas.isEmpty {
                LabelGroup(title: "Life Areas", labels: memory.lifeAreas.map(\.displayName), systemImage: "square.grid.2x2")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LabelGroup: View {
    let title: String
    let labels: [String]
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(labels, id: \.self) { label in
                    Text(label)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(labels.joined(separator: ", "))")
    }
}
