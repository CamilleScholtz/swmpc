//
//  DetailView.swift
//  swmpc
//
//  Created by Camille Scholtz on 14/11/2024.
//

import ButtonKit
import MPDKit
import SFSafeSymbols
import SwiftUI

private extension Layout.Size {
    static let detailControlsHeight: CGFloat = 80
}

#if os(macOS)
    struct LoadingPlayerView: View {
        let connecting: Bool

        var body: some View {
            ZStack {
                ArtworkView(image: nil)
                    .frame(width: Layout.Size.artworkWidth, height: Layout.Size.artworkWidth)
                    .clipShape(.rect(cornerRadius: Layout.CornerRadius.large))
                    .overlay(alignment: .bottom) {
                        if connecting {
                            ConnectingLabel()
                                .offset(y: Layout.Padding.large * 2)
                        }
                    }
                    .offset(y: -Layout.Size.detailControlsHeight)

                VStack(spacing: Layout.Spacing.large) {
                    LoadingText()
                    Capsule().frame(height: 4)
                    HStack(spacing: 40) {
                        Image(systemSymbol: .repeat)
                        Image(systemSymbol: .backwardFill)
                        Image(systemSymbol: .playFill).font(.largeTitle)
                        Image(systemSymbol: .forwardFill)
                        Image(systemSymbol: .shuffle)
                    }
                    .font(.title2)
                }
                .foregroundStyle(Color(.secondarySystemFill))
                .frame(height: Layout.Size.detailControlsHeight)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(Layout.Padding.large * 4)
                .accessibilityHidden(true)
            }
            .ignoresSafeArea(edges: .vertical)
        }
    }
#endif

struct DetailView: View {
    @Environment(MPD.self) private var mpd
    @Environment(NavigationManager.self) private var navigator

    @State private var artwork: Artwork?

    #if os(iOS)
        private var progress: Float {
            guard let elapsed = mpd.status.elapsed,
                  let duration = mpd.status.song?.duration,
                  duration > 0
            else {
                return 0
            }

            return Float(elapsed / duration)
        }

    #elseif os(macOS)
        private var queueTextWidth: CGFloat {
            String(localized: "Queue").width(withFont: NSFont.systemFont(ofSize: 15, weight: .semibold))
        }
    #endif

    var body: some View {
        ZStack {
            DetailArtworkView(artwork: artwork)
                .equatable()
            #if os(iOS)
                .offset(y: -Layout.Size.detailControlsHeight * 1.25 - Layout.Padding.large)
            #elseif os(macOS)
                .offset(y: -Layout.Size.detailControlsHeight)
            #endif

            VStack {
                Spacer()

                DetailFooterView()
                    .frame(height: Layout.Size.detailControlsHeight)
            }
            #if os(iOS)
            .padding(Layout.Padding.large)
            #elseif os(macOS)
            .padding(Layout.Padding.large * 4)
            #endif
        }
        .task(id: mpd.status.song) {
            guard let song = mpd.status.song else {
                artwork = nil
                return
            }

            artwork = try? await song.artwork(fitting: Layout.Size.artworkWidth)
        }
        #if os(macOS)
        .ignoresSafeArea(edges: .vertical)
        .toolbar {
            ToolbarSpacer(.flexible)

            if navigator.showQueuePanel {
                ToolbarItem {
                    Text("Queue")
                        .font(.title3)
                        .fontWeight(.semibold)
                        .offset(x: queueTextWidth - 148)
                }
                .sharedBackgroundVisibility(.hidden)

                ToolbarItem {
                    AsyncButton(mpd.status.isConsume ?? false ? "Disable Consume" : "Enable Consume", systemSymbol: mpd.status.isConsume ?? false ? SFSymbol.flameFill : SFSymbol.flame) {
                        try await ConnectionManager.command {
                            try await $0.consume(!(mpd.status.isConsume ?? false))
                        }
                    }
                    .contentTransition(.symbolEffect(.replace.magic(fallback: .offUp)))
                    .animation(.snappy(duration: 0.25), value: mpd.status.isConsume)
                }

                if !mpd.queue.songs.isEmpty {
                    ToolbarItem {
                        AsyncButton("Clear Queue", systemSymbol: .trash, role: .destructive) {
                            if NSEvent.modifierFlags.contains(.shift) {
                                try await ConnectionManager.command {
                                    try await $0.clearQueue()
                                }
                            } else {
                                navigator.showClearQueueAlert = true
                            }
                        }
                    }

                } else if IntelligenceManager.isOffered {
                    ToolbarItem {
                        Button("Fill Queue with AI", systemSymbol: IntelligenceManager.symbol) {
                            navigator.intelligenceTarget = .queue
                        }
                        .disabled(!IntelligenceManager.isEnabled)
                    }
                }

                ToolbarSpacer(.fixed)
            }

            ToolbarItem {
                Button(navigator.showQueuePanel ? "Hide Queue" : "Show Queue", systemSymbol: navigator.showQueuePanel ? .chevronRight : .musicNoteList) {
                    withAnimation(.spring) {
                        navigator.showQueuePanel.toggle()
                    }
                }
                .contentTransition(.symbolEffect(.replace.magic(fallback: .offUp)))
                .animation(.snappy(duration: 0.25), value: navigator.showQueuePanel)
            }
        }
        #endif
    }
}
