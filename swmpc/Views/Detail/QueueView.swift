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

#if os(iOS)
    import SFSafeSymbols
#endif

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
                    MediaList()
                }
            }
        #elseif os(macOS)
            VStack(spacing: 0) {
                if mpd.queue.songs.isEmpty {
                    EmptyQueueView()
                } else {
                    MediaList()
                }
            }
            .background(.background)
        #endif
    }
}

#if os(iOS)
    private struct QueueHeaderView: View {
        @Environment(MPD.self) private var mpd
        @Environment(NavigationManager.self) private var navigator

        let showsActions: Bool

        @State private var feedback = ActionFeedback()

        private var isConsume: Bool {
            mpd.status.isConsume ?? false
        }

        var body: some View {
            HStack(alignment: .center) {
                Text("Queue")
                    .font(.headline)

                Spacer()

                if showsActions {
                    actions
                }
            }
        }

        private var actions: some View {
            GlassEffectContainer {
                HStack(spacing: Layout.Spacing.medium) {
                    AsyncButton {
                        let value = !isConsume
                        feedback.play(.selection(value ? .on : .off))

                        try await ConnectionManager.command {
                            try await $0.consume(value)
                        }
                    } label: {
                        Image(systemSymbol: isConsume ? .flameFill : .flame)
                            .contentTransition(.symbolEffect(.replace.magic(fallback: .offUp)))
                            .animation(.snappy(duration: 0.25), value: mpd.status.isConsume)
                    }
                    .accessibilityLabel(Text("Consume"))
                    .accessibilityValue(isConsume ? Text("On") : Text("Off"))
                    .accessibilityAddTraits(isConsume ? .isSelected : [])

                    if !mpd.queue.songs.isEmpty {
                        Button {
                            navigator.showClearQueueAlert = true
                        } label: {
                            Image(systemSymbol: .trash)
                        }
                        .accessibilityLabel(Text("Clear Queue"))
                    } else if IntelligenceManager.isOffered {
                        Button {
                            navigator.intelligenceTarget = .queue
                        } label: {
                            Image(systemSymbol: IntelligenceManager.symbol)
                        }
                        .disabled(!IntelligenceManager.isEnabled)
                        .accessibilityLabel(Text("Fill Queue with AI"))
                    }
                }
            }
            .buttonStyle(.glass)
            .actionFeedback(feedback)
        }
    }
#endif

private struct MediaList: View {
    @Environment(MPD.self) private var mpd

    #if os(macOS)
        @Environment(NavigationManager.self) private var navigator
        @FocusState private var isFocused: Bool
        @State private var scrollTarget: ScrollTarget?
    #endif

    var body: some View {
        #if os(iOS)
            // The matching `.reorderContainer` lives on the `List` in
            // `AppView` that hosts this `ForEach`.
            ForEach(mpd.queue.songs, id: \.entryID) { song in
                SongView(for: song, source: .queue)
                    .equatable()
                    .swipeActions {
                        RemoveSongButton(song: song, source: .queue)
                    }
            }
            .reorderable()
            .mediaRowStyle()
        #elseif os(macOS)
            List {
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
            .reorderContainer(for: Song.self, itemID: \.entryID) { difference in
                Task {
                    await difference.perform(on: mpd.queue.songs, in: .queue)
                }
            }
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
        #endif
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
