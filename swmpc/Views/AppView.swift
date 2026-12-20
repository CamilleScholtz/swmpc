//
//  AppView.swift
//  swmpc
//
//  Created by Camille Scholtz on 08/11/2024.
//

import ButtonKit
import MPDKit
import SwiftUI
import WidgetKit

enum ViewError: Error {
    case missingData
}

struct AppView: View {
    @Environment(MPD.self) private var mpd
    @Environment(ServerManager.self) private var serverManager
    @Environment(NavigationManager.self) private var navigator
    @Environment(\.colorScheme) private var colorScheme

    #if os(iOS)
        @Namespace var namespace
    #endif

    #if os(macOS)
        @State private var columnVisibility: NavigationSplitViewVisibility = .all
    #endif

    var body: some View {
        @Bindable var navigator = navigator
        let connected = mpd.state.isConnectionReady
        let failed = !connected && (serverManager.selectedServer == nil || mpd.state.failureDescription != nil)

        Group {
            #if os(iOS)
                TabView(selection: $navigator.category) {
                    ForEach(CategoryDestination.categories) { category in
                        Tab(value: category) {
                            LibraryStack(category: category, failed: failed)
                        } label: {
                            Label {
                                category.label
                            } icon: {
                                Image(systemSymbol: category.symbol)
                            }
                        }
                    }

                    Tab(value: CategoryDestination.search, role: .search) {
                        LibraryStack(category: .search, failed: failed)
                    }
                }
                .tabViewStyle(.sidebarAdaptable)
                .tabViewSearchActivation(.searchTabSelection)
                .background {
                    SearchShortcut()
                }
                .tabViewBottomAccessory {
                    if !connected || mpd.state.isLoadingPlayback {
                        if !connected && !failed {
                            ConnectingLabel()
                        } else {
                            LoadingMiniView()
                        }
                    } else {
                        Button {
                            navigator.showNowPlaying.toggle()
                        } label: {
                            DetailMiniView()
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text("Opens Now Playing"))
                        .matchedTransitionSource(id: 1, in: namespace)
                    }
                }
                .fullScreenCover(isPresented: $navigator.showNowPlaying) {
                    NowPlayingView()
                        .navigationTransition(.zoom(sourceID: 1, in: namespace))
                        .sheet(item: $navigator.intelligenceTarget) { target in
                            IntelligenceView(target: target)
                        }
                        .confirmationDialog("Clear Queue", isPresented: $navigator.showClearQueueAlert, titleVisibility: .visible) {
                            AsyncButton("Clear", role: .destructive) {
                                try await ConnectionManager.command {
                                    try await $0.clearQueue()
                                }
                            }

                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Are you sure you want to clear the queue?")
                        }
                }
                .onChange(of: connected) {
                    if !connected { navigator.showNowPlaying = false }
                }
            #elseif os(macOS)
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    SidebarView()
                        .disabled(!connected)
                        .navigationSplitViewColumnWidth(Layout.Size.sidebarWidth)
                } content: {
                    LibraryStack(category: navigator.category, failed: failed)
                        .navigationSplitViewColumnWidth(Layout.Size.contentWidth)
                } detail: {
                    if failed {
                        ErrorView()
                    } else if !connected || mpd.state.isLoadingPlayback {
                        LoadingPlayerView(connecting: !connected)
                    } else {
                        // XXX: The scrollview is a hack to hide apply the scroll edge effect.
                        ZStack {
                            ScrollView {}
                                .scrollContentBackground(.visible)

                            DetailView()
                        }
                        .scrollEdgeEffectStyle(.soft, for: .vertical)
                    }
                }
                .onChange(of: columnVisibility) { _, value in
                    // XXX: Little hacky, is there not some setting?
                    if value != .all {
                        columnVisibility = .all
                    }
                }
                .simultaneousGesture(
                    TapGesture()
                        .onEnded {
                            guard navigator.showQueuePanel else {
                                return
                            }

                            withAnimation(.spring) {
                                navigator.showQueuePanel = false
                            }
                        },
                )
                .overlay(alignment: .trailing) {
                    if connected, navigator.showQueuePanel {
                        QueueView()
                            .frame(width: Layout.Size.contentWidth)
                            .overlay(alignment: .leading) {
                                Rectangle()
                                    .ignoresSafeArea(.container, edges: .top)
                                    .frame(width: 1)
                                    .foregroundStyle(colorScheme == .dark ? .black : Color(.secondarySystemFill))
                            }
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            #endif
        }
        .task(priority: .medium) {
            WidgetCenter.shared.reloadAllTimelines()
            try? await mpd.status.startTrackingElapsed()
        }
        .onChange(of: navigator.category) { _, category in
            if category.type == .playlist {
                mpd.database.deselect()
            }
        }
        .onDisappear {
            mpd.status.stopTrackingElapsed()
        }
        #if os(macOS)
        .confirmationDialog("Clear Queue", isPresented: $navigator.showClearQueueAlert, titleVisibility: .visible) {
            AsyncButton("Clear", role: .destructive) {
                try await ConnectionManager.command {
                    try await $0.clearQueue()
                }
            }

            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to clear the queue?")
        }
        #endif
        .sheet(item: $navigator.intelligenceTarget) { target in
            IntelligenceView(target: target)
        }
        #if os(iOS)
        .sheet(isPresented: $navigator.showSettingsSheet) {
            SettingsView()
        }
        .modifier(ForegroundResyncModifier())
        #elseif os(macOS)
        .frame(minWidth: Layout.Size.sidebarWidth + Layout.Size.contentWidth + Layout.Size.detailWidth, minHeight: Layout.Size.detailWidth)
        #endif
    }
}

/// Keep the navigation chrome in place without starting any media tasks
/// or restoring a pushed destination until the server is ready.
private struct LibraryStack: View {
    @Environment(MPD.self) private var mpd
    @Environment(NavigationManager.self) private var navigator

    let category: CategoryDestination
    let failed: Bool

    var body: some View {
        @Bindable var navigator = navigator

        if mpd.state.isConnectionReady {
            NavigationStack(path: $navigator[path: category]) {
                Group {
                    #if os(iOS)
                        if category == .search {
                            SearchView()
                        } else {
                            CategoryDestinationView()
                        }
                    #elseif os(macOS)
                        CategoryDestinationView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    #endif
                }
                .navigationDestination(for: ContentDestination.self) { destination in
                    ContentDestinationView(destination: destination)
                    #if os(macOS)
                        .navigationTitle(category.label)
                    #endif
                }
            }
        } else {
            NavigationStack {
                LoadingView(type: category.type, animated: !failed)
                    .navigationTitle(category.label)
                #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    .overlay {
                        if failed {
                            ErrorView()
                                .background(.regularMaterial)
                        }
                    }
                #endif
            }
        }
    }
}

#if os(iOS)
    /// The full-screen player and queue.
    ///
    /// In a compact width environment (iPhone, or the outer display of iPhone
    /// Duo) the player and queue share a single scrolling list. In a regular
    /// width environment (iPad, or the inner display of iPhone Duo) they sit
    /// in a split `ArrangementView`, which lays them out side by side or
    /// stacked depending on orientation, and keeps each on its own side of the
    /// fold when the device is partially open.
    private struct NowPlayingView: View {
        @Environment(MPD.self) private var mpd
        @Environment(NavigationManager.self) private var navigator
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass
        @Environment(\.dismiss) private var dismiss

        private var isConsume: Bool {
            mpd.status.isConsume ?? false
        }

        var body: some View {
            NavigationStack {
                Group {
                    if horizontalSizeClass == .regular {
                        ArrangementView {
                            // Not in a scroll view where it fits, so the
                            // artwork glow isn't clipped to a hard edge and the
                            // player sits centered in its pane.
                            ViewThatFits(in: .vertical) {
                                DetailView()
                                    .frame(height: Layout.Size.nowPlayingHeight)
                                    .frame(maxHeight: .infinity)

                                ScrollView {
                                    DetailView()
                                        .frame(height: Layout.Size.nowPlayingHeight)
                                }
                            }
                            // The pane's edges meet the queue, so the artwork
                            // glow fades out within them rather than being cut.
                            .artworkGlowBounds()
                            // When stacked, give the player the height it
                            // needs and leave the rest to the queue.
                            .splitArrangementFixedLayoutSize(horizontal: false, vertical: true)
                        } secondary: {
                            NowPlayingQueueList(showsPlayer: false)
                        }
                        .arrangementViewStyle(.split)
                    } else {
                        NowPlayingQueueList(showsPlayer: true)
                    }
                }
                .toolbar {
                    // In a regular width environment the queue has its own
                    // pane, so its actions move to the toolbar, which iPhone
                    // Duo places on the vertical axis beside it. Close sits at
                    // the top. In a compact width environment the cover is
                    // dismissed by swiping down, and the actions stay in the
                    // queue header.
                    if horizontalSizeClass == .regular {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) {
                                dismiss()
                            }
                        }

                        ToolbarItemGroup {
                            AsyncButton(isConsume ? "Disable Consume" : "Enable Consume", systemSymbol: isConsume ? .flameFill : .flame) {
                                try await ConnectionManager.command {
                                    try await $0.consume(!isConsume)
                                }
                            }
                            .contentTransition(.symbolEffect(.replace.magic(fallback: .offUp)))

                            if mpd.queue.songs.isEmpty {
                                if IntelligenceManager.isOffered {
                                    Button("Fill Queue with AI", systemSymbol: IntelligenceManager.symbol) {
                                        navigator.intelligenceTarget = .queue
                                    }
                                    .disabled(!IntelligenceManager.isEnabled)
                                }
                            } else {
                                Button("Clear Queue", systemSymbol: .trash) {
                                    navigator.showClearQueueAlert = true
                                }
                            }
                        }
                    }
                }
                .toolbar(horizontalSizeClass == .regular ? .automatic : .hidden, for: .navigationBar)
            }
        }
    }

    private struct NowPlayingQueueList: View {
        @Environment(MPD.self) private var mpd

        let showsPlayer: Bool

        var body: some View {
            List {
                if showsPlayer {
                    Capsule()
                        .fill(.tertiary)
                        .frame(width: 64, height: 5)
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
                        .listRowInsets(.init())
                        .listRowBackground(Color.clear)

                    DetailView()
                        .frame(height: Layout.Size.nowPlayingHeight)
                        .listRowSeparator(.hidden)
                        .listRowInsets(.horizontal, Layout.Padding.large)
                }

                QueueView(isInOwnPane: !showsPlayer)
            }
            .reorderContainer(for: Song.self, itemID: \.entryID) { difference in
                Task {
                    await difference.perform(on: mpd.queue.songs, in: .queue)
                }
            }
            .mediaListStyle()
        }
    }

    /// An invisible button that maps command-F to the search tab, so that a
    /// hardware keyboard can start a search the way the menu bar command does
    /// on macOS.
    private struct SearchShortcut: View {
        @Environment(NavigationManager.self) private var navigator

        var body: some View {
            Button("Search") {
                navigator.category = .search
            }
            .keyboardShortcut("f", modifiers: .command)
            .opacity(0)
            .accessibilityHidden(true)
        }
    }

    /// Re-syncs MPD state when the app returns to the foreground after having
    /// been backgrounded, since the idle connection may have died while the
    /// app was suspended.
    ///
    /// This lives in its own modifier so that `AppView` itself takes no
    /// `scenePhase` dependency: only this modifier's lightweight body
    /// re-evaluates on scene phase changes.
    private struct ForegroundResyncModifier: ViewModifier {
        @Environment(MPD.self) private var mpd
        @Environment(\.scenePhase) private var scenePhase

        @State private var wasBackgrounded = false

        func body(content: Content) -> some View {
            content
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background:
                        wasBackgrounded = true
                    case .active:
                        guard wasBackgrounded else {
                            return
                        }
                        wasBackgrounded = false

                        Task {
                            await mpd.resync()
                        }
                    default:
                        break
                    }
                }
        }
    }
#endif
