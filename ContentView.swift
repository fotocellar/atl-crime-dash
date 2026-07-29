//
//  ContentView.swift
//  atl-crime-dash
//
//  Created by Jonathan Beru on 7/27/26.
//

import SwiftUI

struct ContentView: View {
    @State private var model = DashboardModel()

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    var body: some View {
        layout
            .task { await model.start() }
    }

    @ViewBuilder
    private var layout: some View {
        #if os(iOS)
        // A two-column NavigationSplitView collapses to just the sidebar on iPhone,
        // which strands the user on the filter list. Compact width gets a stack with
        // the filters in a sheet instead.
        if horizontalSizeClass == .compact {
            CompactDashboard(model: model)
        } else {
            splitView
        }
        #else
        splitView
        #endif
    }

    private var splitView: some View {
        NavigationSplitView {
            SidebarView(model: model)
                .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 380)
        } detail: {
            DashboardView(model: model)
        }
    }
}

#if os(iOS)
private struct CompactDashboard: View {
    let model: DashboardModel
    @State private var showingFilters = false

    var body: some View {
        NavigationStack {
            DashboardView(model: model)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Filters", systemImage: "line.3.horizontal.decrease.circle") {
                            showingFilters = true
                        }
                        .badge(model.activeFilterCount)
                    }
                }
        }
        .sheet(isPresented: $showingFilters) {
            NavigationStack {
                SidebarView(model: model) { showingFilters = false }
            }
            .presentationDetents([.large])
        }
    }
}
#endif

#Preview {
    ContentView()
}
