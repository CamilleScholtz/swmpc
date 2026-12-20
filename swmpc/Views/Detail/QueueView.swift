//
//  QueueView.swift
//  swmpc
//
//  Created by Camille Scholtz on 06/02/2025.
//

import ButtonKit
import MPDKit
import SFSafeSymbols
import SwiftUI

struct QueueView: View {
    @Environment(MPD.self) private var mpd

    #if os(iOS)
        /// Whether the queue fills its own pane beside the player, rather than
        /// sitting below it in the same list. In its own pane the header has
        /// no separator above it, and the queue actions live in the toolbar
        /// instead.
        var isInOwnPane = false
    #endif

    var body: some View {
        #if os(iOS)
            Group {
                QueueHeaderView(showsActions: !isInOwnPane)
                    .listRowSeparator(.visible)
                    .listRowSeparator(isInOwnPane ? .hidden : .visible, edges: .top)
                    .listRowInsets(.horizontal, Layout.Padding.large)

                if mpd.queue.songs.isEmpty {
                    EmptyQueueView()
                        .mediaRowStyle()
                } else {
                    // The `List` hosting these rows is in `AppView`.
                    QueueRows()
                }
            }
        #elseif os(macOS)
            VStack(spacing: 0) {
                if mpd.queue.songs.isEmpty {
                    EmptyQueueView()
                } else {
                    QueueList()
                }
            }
            .background(.background)
        #endif
    }
}

#if os(iOS)
    private struct QueueHeaderView: View {
        let showsActions: Bool

        var body: some View {
            HStack(alignment: .center) {
                Text("Queue")
                    .font(.headline)

                Spacer()

                if showsActions {
                    GlassEffectContainer {
                        HStack(spacing: Layout.Spacing.medium) {
                            QueueActions()
                        }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                }
            }
        }
    }
#endif

#if os(macOS)
    private struct QueueList: View {
        @Environment(MPD.self) private var mpd
        @Environment(NavigationManager.self) private var navigator

        @FocusState private var isFocused: Bool
        @State private var scrollTarget: ScrollTarget?

        var body: some View {
            List {
                QueueRows()
            }
            .queueReorderContainer()
            .mediaListStyle()
            .focused($isFocused)
            .scrollToItem($scrollTarget)
            .onChange(of: navigator.jumpToCurrentSong, initial: true) { old, new in
                isFocused = true
                guard let song = mpd.status.song,
                      mpd.queue.songs.contains(where: { $0.entryID == song.entryID })
                else {
                    return
                }

                scrollTarget = ScrollTarget(id: song.entryID, animated: old != new)
            }
        }
    }
#endif

/// The songs in the queue, as rows of the `List` that hosts them.
///
/// Apply `queueReorderContainer()` to that list so the rows can be dragged
/// into a new order.
struct QueueRows: View {
    @Environment(MPD.self) private var mpd

    var body: some View {
        ForEach(mpd.queue.songs, id: \.entryID) { song in
            SongView(for: song, source: .queue)
                .equatable()
                .swipeActions {
                    RemoveSongButton(song: song, source: .queue)
                }
        }
        .reorderable()
        .mediaRowStyle()
    }
}

/// The actions on the queue: toggling consume mode, and clearing the queue or,
/// when it is empty, filling it with AI.
///
/// The buttons are not wrapped in a container, so they can go in a toolbar
/// item group or a stack.
struct QueueActions: View {
    @Environment(MPD.self) private var mpd
    @Environment(NavigationManager.self) private var navigator

    @State private var feedback = ActionFeedback()

    private var isConsume: Bool {
        mpd.status.isConsume ?? false
    }

    var body: some View {
        AsyncButton(isConsume ? "Disable Consume" : "Enable Consume", systemSymbol: isConsume ? .flameFill : .flame) {
            feedback.play(.selection(isConsume ? .off : .on))
            try await mpd.status.toggleConsume()
        }
        .contentTransition(.symbolEffect(.replace.magic(fallback: .offUp)))
        .animation(.snappy(duration: 0.25), value: isConsume)
        .actionFeedback(feedback)

        if !mpd.queue.songs.isEmpty {
            AsyncButton("Clear Queue", systemSymbol: .trash) {
                try await navigator.clearQueue()
            }
        } else if IntelligenceManager.isOffered {
            Button("Fill Queue with AI", systemSymbol: IntelligenceManager.symbol) {
                navigator.intelligenceTarget = .queue
            }
            .disabled(!IntelligenceManager.isEnabled)
        }
    }
}

extension NavigationManager {
    /// Asks the user to confirm clearing the queue. On macOS, holding Shift
    /// clears it right away.
    func clearQueue() async throws {
        #if os(macOS)
            if NSEvent.modifierFlags.contains(.shift) {
                try await ConnectionManager.command {
                    try await $0.clearQueue()
                }

                return
            }
        #endif

        showClearQueueAlert = true
    }
}

extension View {
    /// Lets the queue rows in this list be dragged into a new order, moving
    /// the songs in the queue on the server.
    func queueReorderContainer() -> some View {
        modifier(QueueReorderContainer())
    }

    /// Shows the confirmation for clearing the queue when
    /// `NavigationManager.clearQueue()` asks for it.
    func clearQueueConfirmation() -> some View {
        modifier(ClearQueueConfirmation())
    }
}

private struct QueueReorderContainer: ViewModifier {
    @Environment(MPD.self) private var mpd

    func body(content: Content) -> some View {
        content
            .reorderContainer(for: Song.self, itemID: \.entryID) { difference in
                Task {
                    await difference.perform(on: mpd.queue.songs, in: .queue)
                }
            }
    }
}

private struct ClearQueueConfirmation: ViewModifier {
    @Environment(NavigationManager.self) private var navigator

    func body(content: Content) -> some View {
        @Bindable var navigator = navigator

        content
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
}

/// A swipe action that removes a song from the queue or a playlist.
struct RemoveSongButton: View {
    let song: Song
    let source: Source

    /// Called after the song was removed, for views that hold their own copy
    /// of the songs.
    var onRemove: (() async -> Void)?

    var body: some View {
        Button(role: .destructive) {
            Task {
                try? await ConnectionManager.command { [song, source] in
                    try await $0.removeEntry(song, from: source)
                }

                if let onRemove {
                    await onRemove()
                } else if source.playlist != nil {
                    NotificationCenter.default.post(name: .playlistModifiedNotification, object: nil)
                }
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemSymbol: .trash)
            }
        }
    }

    private var title: LocalizedStringResource {
        source == .queue ? "Remove from Queue" : "Remove from Playlist"
    }
}

private struct EmptyQueueView: View {
    var body: some View {
        VStack {
            Text("Queue is empty")
                .font(.headline)

            Text("Add media from the library")
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
