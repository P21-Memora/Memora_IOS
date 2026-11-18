//
//  MainTabView.swift
//  Tabs: Memories (list + start/continue conversation), Calendar, Insights, You.
//

import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Memories", systemImage: "book.closed") {
                NavigationStack { MemoriesTabView() }
            }
            Tab("Calendar", systemImage: "calendar") {
                NavigationStack { MemoriesHomeView() }
            }
            Tab("Insights", systemImage: "chart.bar") {
                NavigationStack { InsightsView() }
            }
            Tab("You", systemImage: "person.crop.circle") {
                NavigationStack { YouView() }
            }
        }
    }
}
