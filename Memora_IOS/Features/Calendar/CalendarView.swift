//
//  CalendarView.swift
//  Calendar tab: month grid of kept memories, month stats, and the selected day's memories.
//  Afterglow: sky background, the grid on a solid card, days with kept memories in the glow tint.
//

import SwiftUI

/// Root of the Calendar tab.
struct MemoriesHomeView: View {
    var body: some View {
        CalendarView()
            .navigationDestination(for: SheetTarget.self) { target in
                MemoryDetailView(memoryId: target.id)
            }
    }
}

struct CalendarView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @State private var model = CalendarViewModel()
    @State private var showFilter = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                monthHeader
                VStack(spacing: 12) {
                    grid
                    Divider()
                    stats
                }
                .padding(16)
                .memoraCard(radius: 26)

                if model.filter.isActive {
                    HStack {
                        Label(model.filter.summary, systemImage: "line.3.horizontal.decrease.circle.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.plumInk)
                        Spacer()
                        Button("Clear") { model.filter = CalendarFilter() }.font(.footnote.weight(.heavy))
                    }
                }
                daySection
            }
            .padding(.horizontal, Theme.screenMargin)
            .padding(.bottom, 24)
        }
        .background(SkyBackground())
        .navigationTitle("Calendar")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showFilter = true } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .symbolVariant(model.filter.isActive ? .circle.fill : .none)
                }
                .accessibilityLabel(model.filter.isActive ? "Filter, on: \(model.filter.summary)" : "Filter")
            }
        }
        .refreshable { await load() }
        .task(id: "\(session.uid ?? "")-\(model.month)-\(session.archiveVersion)") { await load() }
        .sheet(isPresented: $showFilter) {
            CalendarFilterSheet(filter: $model.filter, tags: model.monthTags)
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(item: $model.openChat) { target in
            if let uid = session.uid {
                ConversationView(uid: uid, conversationId: target.id, repo: deps.conversations, experienceDate: target.date)
                    .environment(deps)
                    .environment(session)
            }
        }
    }

    private func load() async {
        guard let uid = session.uid else { return }
        await model.load(uid: uid, repo: deps.memories)
    }

    // MARK: Header

    private var monthHeader: some View {
        HStack {
            Button { model.showPreviousMonth() } label: {
                Image(systemName: "chevron.left").font(.title3.weight(.bold)).foregroundStyle(Theme.plumInk)
            }
            .accessibilityLabel("Previous month")
            Spacer()
            Button { model.showToday() } label: {
                Text(model.monthTitle).font(.headline.weight(.heavy)).foregroundStyle(Theme.ink)
            }
            .accessibilityLabel("\(model.monthTitle)")
            .accessibilityHint("Goes to today")
            Spacer()
            Button { model.showNextMonth() } label: {
                Image(systemName: "chevron.right").font(.title3.weight(.bold)).foregroundStyle(Theme.plumInk)
            }
            .accessibilityLabel("Next month")
        }
        .padding(.horizontal, 8)
    }

    // MARK: Grid

    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        let counts = model.countsByDay
        return VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Array(model.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Theme.inkSoft)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(model.cells) { cell in
                    DayCellView(
                        cell: cell,
                        count: cell.isInMonth ? (counts[cell.date] ?? 0) : 0,
                        isToday: cell.date == model.today,
                        isSelected: cell.date == model.selected
                    ) { model.select(cell.date) }
                }
            }
            .opacity(model.isShowingStaleMonth && model.isLoading ? 0.5 : 1)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                withAnimation(.snappy) {
                    if value.translation.width < -50 { model.showNextMonth() }
                    if value.translation.width > 50 { model.showPreviousMonth() }
                }
            }
        )
    }

    // MARK: Stats

    private var stats: some View {
        HStack {
            StatItem(icon: "book.closed", value: "\(model.memoryCount)",
                     label: "\(model.memoryCount) kept \(model.memoryCount == 1 ? "memory" : "memories") this month")
            Spacer()
            StatItem(icon: "calendar.badge.checkmark",
                     value: model.daysSoFar.map { "\(model.daysWithMemories)/\($0)" } ?? "\(model.daysWithMemories)",
                     label: model.daysSoFar.map { "Memories on \(model.daysWithMemories) of \($0) days" }
                        ?? "Memories on \(model.daysWithMemories) days")
            Spacer()
            StatItem(icon: "pencil.line", value: model.wordCount.formatted(),
                     label: "\(model.wordCount) words written this month")
            Spacer()
            StatItem(icon: "flame", value: "\(session.effectiveStreak)",
                     label: "Reflection streak: \(session.effectiveStreak) days")
        }
        .padding(.horizontal, 8)
    }

    // MARK: Selected day

    @ViewBuilder
    private var daySection: some View {
        HStack(spacing: 8) {
            Text(model.selected.dateForDisplay().formatted(.dateTime.month(.abbreviated).day()))
                .font(.title3.weight(.heavy))
            Text(model.selected.dateForDisplay().formatted(.dateTime.weekday(.abbreviated)))
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
            if model.isSelectedToday {
                Text("Today")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Theme.plumInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.plumTint, in: Capsule())
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)

        if let error = model.loadError, model.memories.isEmpty {
            VStack(spacing: 10) {
                Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.inkSoft)
                Button("Try Again") { Task { await load() } }.buttonStyle(.memoraSoft)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        } else if model.isLoading && model.isShowingStaleMonth {
            ProgressView().frame(maxWidth: .infinity).padding(24)
        } else if model.selectedMemories.isEmpty {
            emptyDay
        } else {
            VStack(spacing: 10) {
                ForEach(model.selectedMemories) { item in
                    NavigationLink(value: SheetTarget(id: item.id)) {
                        MemoryCard(item: item)
                    }
                    .buttonStyle(.plain)
                }
                if model.canWriteForSelected {
                    writeButton(title: "Write another for this day", prominent: false)
                }
            }
        }
        if let error = model.startError {
            Label(error, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.red)
        }
    }

    private var emptyDay: some View {
        VStack(spacing: 16) {
            Text(model.canWriteForSelected
                 ? (model.filter.isActive ? "No memories on this day match the filter." : "This day is quiet, no memories yet.")
                 : "This day hasn't happened yet.")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
            if model.canWriteForSelected {
                writeButton(title: "Write for this day", prominent: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .memoraCard()
    }

    @ViewBuilder
    private func writeButton(title: String, prominent: Bool) -> some View {
        let button = Button {
            Task { await model.startWriting(repo: deps.conversations) }
        } label: {
            ZStack {
                Text(title).opacity(model.isStarting ? 0 : 1)
                if model.isStarting { ProgressView().tint(prominent ? Theme.onAccent : Theme.plumInk) }
            }
        }
        .disabled(model.isStarting)
        .accessibilityHint("Starts a conversation. The memory will be dated \(model.selected.dateForDisplay().formatted(date: .long, time: .omitted)).")

        if prominent {
            button.buttonStyle(.memoraPrimary)
        } else {
            button.buttonStyle(.memoraSoft)
        }
    }
}

// MARK: - Pieces

private struct DayCellView: View {
    let cell: CalendarDayCell
    let count: Int
    let isToday: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("\(cell.date.day)")
                .font(.body.weight(isToday || count > 0 ? .heavy : .medium))
                .foregroundStyle(textColor)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    // Glow marks days with kept memories (Afterglow).
                    if count > 0 {
                        RoundedRectangle(cornerRadius: 12).fill(Theme.glowTint)
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var textColor: Color {
        if !cell.isInMonth { return Theme.inkSoft.opacity(0.5) }
        if count > 0 { return Theme.glowInk }
        if isToday { return Theme.plumInk }
        return Theme.ink
    }

    private var accessibilityText: String {
        var parts = [cell.date.dateForDisplay().formatted(date: .complete, time: .omitted)]
        if count > 0 { parts.append("\(count) \(count == 1 ? "memory" : "memories")") }
        if isToday { parts.append("today") }
        return parts.joined(separator: ", ")
    }
}

private struct StatItem: View {
    let icon: String
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(icon == "flame" ? Theme.glowInk : Theme.plumInk)
            Text(value).font(.subheadline.weight(.heavy).monospacedDigit())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

struct CalendarFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: CalendarFilter
    /// Tags to offer (this month's).
    let tags: [String]

    var body: some View {
        NavigationStack {
            Form {
                Toggle(isOn: $filter.favoritesOnly) { Label("Favorites only", systemImage: "heart") }
                Picker("Emotion", selection: $filter.emotion) {
                    Text("Any").tag(Emotion?.none)
                    ForEach(Emotion.allCases, id: \.self) { Text($0.displayName).tag(Emotion?.some($0)) }
                }
                Picker("Tag", selection: $filter.tag) {
                    Text("Any").tag(String?.none)
                    ForEach(tags, id: \.self) { Text(MemoryTag.display($0)).tag(String?.some($0)) }
                }
                .disabled(tags.isEmpty)
                if filter.isActive {
                    Button("Clear Filters", role: .destructive) { filter = CalendarFilter() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.mist)
            .navigationTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
