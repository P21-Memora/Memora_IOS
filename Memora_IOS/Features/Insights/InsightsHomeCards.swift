//
//  InsightsHomeCards.swift
//  Top of Insights: period chips, greeting with a writing prompt, dashboard (entries, streak,
//  words) and On this day. Uses InsightsCard for the shared look.
//

import SwiftUI

// MARK: - Period chips

struct ScopeChips: View {
    let model: InsightsViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(InsightsScope.allCases) { scope in
                    let selected = model.scope == scope
                    Button { model.select(scope) } label: {
                        Text(scope.chipTitle)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color(.secondarySystemBackground)),
                                        in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .scrollClipDisabled()
    }
}

// MARK: - Greeting

struct GreetingCard: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    let model: InsightsViewModel
    let launcher: ConversationLauncher

    @State private var prompt = WritingPrompts.random()

    private var hour: Int { Calendar.current.component(.hour, from: Date()) }

    private var greeting: (text: String, icon: String) {
        switch hour {
        case 5..<12: ("Good morning", "sunrise.fill")
        case 12..<18: ("Good afternoon", "sun.max.fill")
        default: ("Good evening", "moon.fill")
        }
    }

    var body: some View {
        InsightsCard(title: nil) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting.text).font(.title.bold())
                    Text(Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: greeting.icon)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 52, height: 52)
                    .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
            Label(todayLine, systemImage: session.reflectedToday || model.keptToday > 0 ? "checkmark.seal.fill" : "pencil.line")
                .font(.subheadline.weight(.semibold))
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "quote.opening").font(.caption).foregroundStyle(.tint).padding(.top, 3)
                Text(prompt).font(.body)
                Spacer(minLength: 4)
                Button { withAnimation { prompt = WritingPrompts.random(excluding: prompt) } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Another prompt")
            }
            .padding(14)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14))
            WriteButton(launcher: launcher)
        }
    }

    private var todayLine: String {
        let n = model.keptToday
        if n > 0 { return "You kept \(n) \(n == 1 ? "memory" : "memories") today" }
        if session.reflectedToday { return "You kept a memory today" }
        return "Nothing written today yet"
    }
}

/// Starts a conversation, or continues the one in progress (same as the Memories tab button).
struct WriteButton: View {
    @Environment(AppDependencies.self) private var deps
    let launcher: ConversationLauncher

    var body: some View {
        Button {
            if launcher.continuable != nil {
                launcher.continueLatest()
            } else {
                Task { await launcher.start(repo: deps.conversations) }
            }
        } label: {
            HStack(spacing: 8) {
                if launcher.isStarting { ProgressView() } else { Image(systemName: "square.and.pencil") }
                Text(launcher.continuable != nil ? "Continue" : "Write").font(.headline)
            }
            .padding(.horizontal, 22)
            .frame(height: 46)
            .background(Color.accentColor.opacity(0.18), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(launcher.isStarting)
        .accessibilityLabel(launcher.continuable != nil ? "Continue your conversation" : "Start a conversation")
        if let error = launcher.errorMessage {
            Text(error).font(.footnote).foregroundStyle(.red)
        }
    }
}

// MARK: - Dashboard

struct DashboardCard: View {
    @Environment(AppSession.self) private var session
    let model: InsightsViewModel

    var body: some View {
        InsightsCard(title: nil) {
            HStack {
                Label("Dashboard", systemImage: "gauge.with.dots.needle.33percent").font(.headline)
                Spacer()
                Text(model.scope == .all ? "All time" : model.periodTitle)
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            HStack(alignment: .top, spacing: 0) {
                Stat(icon: "book.closed", label: "Entries", value: "\(model.savedCount)")
                Divider().frame(height: 44)
                Stat(icon: "flame", label: "Current streak",
                     value: "\(session.effectiveStreak) \(session.effectiveStreak == 1 ? "day" : "days")")
                Divider().frame(height: 44)
                Stat(icon: "pencil.tip", label: "Words", value: model.wordCount.formatted())
            }
        }
    }

    private struct Stat: View {
        let icon: String
        let label: String
        let value: String

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                Label(label, systemImage: icon)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - On this day

struct OnThisDayCard: View {
    let model: InsightsViewModel
    let launcher: ConversationLauncher

    var body: some View {
        InsightsCard(title: nil) {
            Label("On this day", systemImage: "clock.arrow.circlepath").font(.headline)
            if !model.onThisDayLoaded {
                ProgressView().frame(maxWidth: .infinity)
            } else if model.onThisDay.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("No memories from this day in past years yet. What you keep today shows up here next year.")
                        .font(.subheadline)
                    WriteButton(launcher: launcher)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(model.onThisDay.prefix(5)) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(yearsAgo(item.value.experienceDate))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        NavigationLink(value: InsightsRoute.memory(item.id)) {
                            MemoryCard(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func yearsAgo(_ d: CalendarDate) -> String {
        let n = CalendarDate.today().year - d.year
        return n == 1 ? "1 year ago · \(d.year)" : "\(n) years ago · \(d.year)"
    }
}
