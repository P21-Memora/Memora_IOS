//
//  MemoriesTabView.swift
//  Memories tab (replaces Today): every kept memory, newest first, grouped by month,
//  with search, All / Favorites, and a floating Start / Continue conversation button.
//

import SwiftUI

struct MemoriesTabView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @State private var model = MemoriesViewModel()
    @State private var launcher = ConversationLauncher()

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SkyBackground())
            .navigationTitle("Memories")
            .searchable(text: $model.searchText, prompt: "Search words, dates or #tags")
            .refreshable { await reload() }
            .task { if !model.hasLoaded { await reload() } }
            .task(id: session.uid) {
                if let uid = session.uid { await launcher.listen(uid: uid, repo: deps.conversations) }
            }
            .onChange(of: session.archiveVersion) { Task { await reload() } }
            .onChange(of: model.favoritesOnly) { Task { await reload() } }
            // Searching covers every memory: load the remaining pages in the background.
            .task(id: "\(model.isSearching)-\(model.hasMore)") {
                if model.isSearching, model.hasMore, let uid = session.uid {
                    await model.loadAll(uid: uid, repo: deps.memories)
                }
            }
            .safeAreaInset(edge: .bottom) { ConversationLauncherBar(launcher: launcher) }
            .navigationDestination(for: SheetTarget.self) { target in
                MemoryDetailView(memoryId: target.id)
            }
            .fullScreenCover(item: $launcher.openChat) { target in
                if let uid = session.uid {
                    ConversationView(uid: uid, conversationId: target.id, repo: deps.conversations)
                        .environment(deps)
                        .environment(session)
                }
            }
    }

    private func reload() async {
        guard let uid = session.uid else { return }
        await model.reload(uid: uid, repo: deps.memories)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if !model.hasLoaded && model.isLoading {
            ProgressView("Loading memories…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.loadError, model.items.isEmpty {
            ContentUnavailableView {
                Label("Couldn't load", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Try Again") { Task { await reload() } }.buttonStyle(.borderedProminent)
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12, pinnedViews: []) {
                    filterChips
                    if model.isSearching {
                        searchHint
                    }
                    if model.items.isEmpty {
                        emptyState
                    } else if model.visibleItems.isEmpty {
                        ContentUnavailableView.search(text: model.searchText)
                    } else {
                        ForEach(sections, id: \.month) { section in
                            HStack(alignment: .firstTextBaseline) {
                                Text(section.title)
                                    .font(.subheadline.weight(.heavy))
                                    .foregroundStyle(Theme.ink)
                                    .accessibilityAddTraits(.isHeader)
                                Spacer()
                                Text("\(section.items.count) \(section.items.count == 1 ? "memory" : "memories")")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.inkSoft)
                            }
                            .padding(.horizontal, 4)
                            .padding(.top, 12)
                            ForEach(section.items) { item in
                                NavigationLink(value: SheetTarget(id: item.id)) {
                                    MemoryCard(item: item)
                                }
                                .buttonStyle(.plain)
                                .onAppear {
                                    if item.id == model.items.last?.id {
                                        Task { if let uid = session.uid { await model.loadMore(uid: uid, repo: deps.memories) } }
                                    }
                                }
                            }
                        }
                        if model.hasMore {
                            HStack {
                                Spacer()
                                if model.isLoadingMore {
                                    ProgressView()
                                } else {
                                    Button("Load more") {
                                        Task { if let uid = session.uid { await model.loadMore(uid: uid, repo: deps.memories) } }
                                    }
                                }
                                Spacer()
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                .padding(.horizontal, Theme.screenMargin)
                .padding(.bottom, 16)
            }
        }
    }

    private var filterChips: some View {
        HStack(spacing: 10) {
            chip("All", selected: !model.favoritesOnly) { model.favoritesOnly = false }
            chip("Favorites", selected: model.favoritesOnly) { model.favoritesOnly = true }
            Spacer()
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.heavy))
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .foregroundStyle(selected ? Theme.onAccent : Theme.plumInk)
                .background(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.card.opacity(0.7)), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var searchHint: some View {
        let searchingAll = model.hasMore || model.isLoadingMore
        HStack(spacing: 6) {
            if searchingAll {
                ProgressView().controlSize(.small)
                Text("Searching all memories…")
            } else if let tag = model.tagQuery {
                Image(systemName: "number")
                Text(tag.isEmpty ? "Type a tag" : "\(model.visibleItems.count) tagged #\(tag)…")
            } else if let date = model.dateQuery {
                Image(systemName: "calendar")
                Text("Dated \(date.description()), plus text matches")
            } else {
                Text("\(model.visibleItems.count) \(model.visibleItems.count == 1 ? "match" : "matches")")
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Theme.inkSoft)
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(model.favoritesOnly ? "No favorites yet" : "No memories yet",
                  systemImage: model.favoritesOnly ? "heart" : "book.closed")
        } description: {
            Text(model.favoritesOnly
                 ? "Tap ••• on a memory and choose Favorite."
                 : "Start a conversation below, then keep the memory Memora drafts.")
        }
        .padding(.top, 40)
    }

    // MARK: Sections

    private struct MonthSection {
        let month: MonthKey
        let title: String
        let items: [Identified<Memory>]
    }

    /// Items arrive newest first, so grouping in order keeps both months and memories sorted.
    private var sections: [MonthSection] {
        var result: [MonthSection] = []
        for item in model.visibleItems {
            let m = item.value.experienceMonth
            if let last = result.last, last.month == m {
                result[result.count - 1] = MonthSection(month: m, title: last.title, items: last.items + [item])
            } else {
                let date = CalendarDate(year: m.year, month: m.month, day: 1)?.dateForDisplay() ?? Date()
                result.append(MonthSection(month: m, title: date.formatted(.dateTime.month(.wide).year()), items: [item]))
            }
        }
        return result
    }
}
