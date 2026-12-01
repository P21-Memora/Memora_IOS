//
//  TagViews.swift
//  Tag editing in Edit Memory: the memory's tags as removable chips, a field to add one,
//  and the user's own tags to tap and reuse. Tags are stored without "#" (Tag.swift).
//

import SwiftUI

/// Wraps chips onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : spacing + size.width
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let r = rows.count - 1
            rows[r].width += rows[r].indices.isEmpty ? size.width : spacing + size.width
            rows[r].height = max(rows[r].height, size.height)
            rows[r].indices.append(i)
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}

/// The Tags section of Edit Memory.
struct TagEditorSection: View {
    @Bindable var model: MemoryEditModel

    var body: some View {
        Section {
            if !model.tags.isEmpty {
                FlowLayout {
                    ForEach(model.tags, id: \.self) { tag in
                        Button { model.removeTag(tag) } label: {
                            HStack(spacing: 4) {
                                Text(MemoryTag.display(tag))
                                Image(systemName: "xmark").font(.caption2.weight(.bold))
                            }
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(Theme.plumInk)
                            .background(Theme.plumTint, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove tag \(tag)")
                    }
                }
                .padding(.vertical, 4)
            }
            if model.canAddTag {
                HStack {
                    Text("#").foregroundStyle(Theme.inkSoft)
                    TextField("Add a tag", text: $model.newTag)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { model.addTag(model.newTag) }
                    Button("Add") { model.addTag(model.newTag) }
                        .disabled(MemoryTag.normalize(model.newTag) == nil)
                }
                let suggestions = model.suggestedTags
                if !model.tagFilter.isEmpty && suggestions.isEmpty {
                    Text("No matching tags. Tap Add to create \(MemoryTag.display(model.tagFilter)).")
                        .font(.caption).foregroundStyle(Theme.inkSoft)
                } else if !suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.tagFilter.isEmpty ? "Your tags" : "Matching tags").font(.caption).foregroundStyle(Theme.inkSoft)
                        FlowLayout {
                            ForEach(suggestions) { t in
                                Button { model.addTag(t.tag) } label: {
                                    Text(MemoryTag.display(t.tag))
                                        .font(.subheadline)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .foregroundStyle(Theme.plumInk)
                                        .background(Theme.card, in: Capsule())
                                        .overlay(Capsule().strokeBorder(Theme.plumTint, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Add tag \(t.tag)")
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Text("Tags")
        } footer: {
            Text(model.canAddTag
                 ? "Up to \(MemoryTag.maxPerMemory). Lowercase, spaces become hyphens."
                 : "That's the maximum of \(MemoryTag.maxPerMemory) tags. Remove one to add another.")
        }
    }
}
