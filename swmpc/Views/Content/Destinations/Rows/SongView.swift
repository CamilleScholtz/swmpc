//
//  SongView.swift
//  swmpc
//
//  Created by Camille Scholtz on 16/03/2025.
//

import MPDKit
import SwiftUI

struct SongView: View, Equatable {
    private let song: Song
    private let source: Source?

    init(for song: Song, source: Source? = nil) {
        self.song = song
        self.source = source
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.song == rhs.song && lhs.song.entryID == rhs.song.entryID && lhs.source == rhs.source
    }

    #if os(macOS)
        @State private var isHovering = false
        @State private var isHoveringHandle = false
        @State private var hoverHandler = HoverTaskHandler()
    #endif

    #if os(iOS)
        static let trackSize: CGFloat = 30
    #elseif os(macOS)
        static let trackSize: CGFloat = 20
    #endif

    @State private var feedback = ActionFeedback()

    var body: some View {
        let trackSize = Self.trackSize

        ZStack(alignment: .trailing) {
            Button {
                feedback.play(.impact(weight: .light))

                Task(priority: .userInitiated) {
                    try? await ConnectionManager.command {
                        try await $0.play(song)
                    }
                }
            } label: {
                HStack(spacing: Layout.Spacing.large) {
                    ZStack {
                        Text(String(song.track))
                            .font(.headline)
                            .fontDesign(.rounded)
                            .fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)

                        #if os(macOS)
                            Image(systemSymbol: .playFill)
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .background {
                                    Rectangle()
                                        .fill(.background)
                                        .frame(width: trackSize, height: trackSize)
                                }
                                .opacity(isHovering ? 1 : 0)
                                .accessibilityHidden(true)
                        #endif

                        SongPlayingOverlay(song: song, trackSize: trackSize)
                    }
                    .frame(width: trackSize, height: trackSize)

                    VStack(alignment: .leading) {
                        SongTitleText(song: song)

                        Text((song.artist) + " • " + song.duration.timeString)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .actionFeedback(feedback)
            #if os(iOS)
                .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 10, style: .continuous))
            #elseif os(macOS)
                .focusable()
                .focusEffectDisabled()
                .focusedValue(\.queueMedia, source == .queue ? nil : song)
                .onHoverWithDebounce(handler: hoverHandler) { hovering in
                    isHovering = hovering
                }
                .animation(.interactiveSpring, value: isHovering)
            #endif
                .contextMenu {
                    ContextMenuView(for: song, source: source)
                }

            #if os(macOS)
                if source?.isReorderable ?? false {
                    Image(systemSymbol: .line3HorizontalCircle)
                        .font(.title2)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                        .frame(maxHeight: .infinity)
                        .background {
                            LinearGradient(
                                gradient: Gradient(stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: Layout.Colors.systemBackground, location: 0.3),
                                ]),
                                startPoint: .leading,
                                endPoint: .trailing,
                            )
                            .frame(width: trackSize * 4)
                        }
                        .opacity(isHoveringHandle ? 1 : 0)
                        .onHover { value in
                            isHoveringHandle = value
                        }
                        .animation(.interactiveSpring, value: isHoveringHandle)
                }
            #endif
        }
    }
}

private struct SongPlayingOverlay: View {
    @Environment(MPD.self) private var mpd
    let song: Song
    let trackSize: CGFloat

    var body: some View {
        if song.matchesCurrentSong(mpd.status.song) {
            WaveView()
                .background {
                    Rectangle()
                        .fill(.background)
                        .frame(width: trackSize, height: trackSize)
                }
                .accessibilityElement()
                .accessibilityLabel(Text("Now Playing"))
        }
    }
}

private struct SongTitleText: View {
    @Environment(MPD.self) private var mpd
    let song: Song

    var body: some View {
        Text(song.title)
            .font(.headline)
            .foregroundStyle(song.matchesCurrentSong(mpd.status.song) ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .lineLimit(2)
    }
}

private struct WaveView: View {
    @Environment(MPD.self) private var mpd

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !mpd.status.isPlaying)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate

            HStack(spacing: 1.5) {
                bar(phase: time, speed: 1.5, low: 0.4)
                bar(phase: time, speed: 1.2, low: 0.3)
                bar(phase: time, speed: 1.0, low: 0.5)
                bar(phase: time, speed: 1.7, low: 0.3)
                bar(phase: time, speed: 1.0, low: 0.5)
            }
        }
    }

    private func bar(phase: Double, speed: Double, low: CGFloat, high: CGFloat = 1.0) -> some View {
        let normalized = (sin(phase * speed * .pi * 2) + 1) / 2
        let height = low + (high - low) * normalized

        return RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(.secondary)
            .frame(width: 2, height: height * 12)
    }
}
