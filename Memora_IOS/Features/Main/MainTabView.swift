//
//  MainTabView.swift
//  Tabs: Today, Calendar (calendar + list of kept memories), Insights, You.
//

import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Today", systemImage: "sun.max") {
                NavigationStack { TodayView() }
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
