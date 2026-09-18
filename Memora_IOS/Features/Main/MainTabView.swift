//
//  MainTabView.swift
//  Tabs: Today, Memories, Insights, You. Placeholders are replaced by sections B/D/F/G.
//

import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Today", systemImage: "sun.max") {
                NavigationStack { TodayView() }
            }
            Tab("Memories", systemImage: "book.closed") {
                NavigationStack { MemoriesView() }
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
